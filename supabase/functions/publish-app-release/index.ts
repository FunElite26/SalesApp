// supabase/functions/publish-app-release/index.ts
// Admin / Release-CLI Edge Function to publish, withdraw, or emergency-adjust
// app_releases and app_version_policy, clean up old APKs so only the latest APK
// is stored in Supabase Storage, record release_audit_logs, and send FCM topic
// notifications via FCM HTTP v1.

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-release-secret",
};

interface ServiceAccount {
  project_id: string;
  private_key: string;
  client_email: string;
}

function base64UrlEncode(str: string): string {
  const bytes = new TextEncoder().encode(str);
  let binary = "";
  for (let i = 0; i < bytes.byteLength; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function bufferToBase64Url(buffer: ArrayBuffer): string {
  const bytes = new Uint8Array(buffer);
  let binary = "";
  for (let i = 0; i < bytes.byteLength; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToBinary(pem: string): ArrayBuffer {
  const clean = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const binaryStr = atob(clean);
  const bytes = new Uint8Array(binaryStr.length);
  for (let i = 0; i < binaryStr.length; i++) {
    bytes[i] = binaryStr.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getGoogleAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "RS256", typ: "JWT" };
  const claimSet = {
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    exp: now + 3600,
    iat: now,
  };
  const unsignedToken = `${base64UrlEncode(JSON.stringify(header))}.${base64UrlEncode(JSON.stringify(claimSet))}`;
  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    pemToBinary(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cryptoKey,
    new TextEncoder().encode(unsignedToken)
  );
  const signedJwt = `${unsignedToken}.${bufferToBase64Url(signature)}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=${signedJwt}`,
  });
  if (!res.ok) {
    throw new Error(`Google OAuth error: ${await res.text()}`);
  }
  const data = await res.json();
  return data.access_token;
}

async function sendTopicUpdateNotification(
  serviceAccountJson: string | undefined,
  topic: string,
  release: any
): Promise<{ sent: boolean; error?: string }> {
  if (!serviceAccountJson) {
    return { sent: false, error: "FIREBASE_SERVICE_ACCOUNT_JSON not configured" };
  }
  try {
    const sa: ServiceAccount = JSON.parse(serviceAccountJson);
    const accessToken = await getGoogleAccessToken(sa);
    const endpoint = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;

    const payload = {
      message: {
        topic,
        notification: {
          title: "New SalesApp Update Available",
          body: `Version ${release.version_name} is available. ${release.is_mandatory ? "Please update to continue." : "Tap to update."}`,
        },
        data: {
          type: "app_update",
          version: String(release.version_name),
          build_number: String(release.build_number),
          mandatory: String(Boolean(release.is_mandatory)),
          release_id: String(release.id),
        },
        android: {
          priority: "high",
          notification: {
            channel_id: "izyheat_sales_updates",
            icon: "ic_launcher",
            default_sound: true,
            default_vibrate_timings: true,
          },
        },
      },
    };

    const res = await fetch(endpoint, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(payload),
    });

    if (!res.ok) {
      return { sent: false, error: await res.text() };
    }
    return { sent: true };
  } catch (err: any) {
    return { sent: false, error: err?.message || "FCM send failed" };
  }
}

async function cleanupOldApks(
  supabase: any,
  platform: string,
  channel: string,
  keepPaths: string[]
): Promise<number> {
  // Keep only the latest APK(s) (per-ABI or universal) in Supabase Storage per platform/channel
  const prefix = `${platform}/${channel}`;
  const { data: files, error } = await supabase.storage
    .from("app-releases")
    .list(prefix, { limit: 100 });

  if (error || !files) return 0;

  const keepSet = new Set(keepPaths.filter(Boolean));
  const toRemove: string[] = [];
  for (const item of files) {
    if (!item.name) continue;
    const fullPath = `${prefix}/${item.name}`;
    if (!keepSet.has(fullPath) && item.id) {
      toRemove.push(fullPath);
    }
  }

  if (toRemove.length > 0) {
    await supabase.storage.from("app-releases").remove(toRemove);
  }
  return toRemove.length;
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const releaseCliSecret = Deno.env.get("RELEASE_CLI_SECRET");
    const serviceAccountJson = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");

    if (!supabaseUrl || !supabaseServiceKey) {
      return new Response(
        JSON.stringify({ error: "Missing Supabase configuration" }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    // Authorize either via RELEASE_CLI_SECRET or authenticated Admin JWT
    const secretHeader = req.headers.get("x-release-secret");
    const authHeader = req.headers.get("Authorization");
    let actorId: string | null = null;

    if (releaseCliSecret && secretHeader === releaseCliSecret) {
      actorId = null; // CLI automation
    } else if (authHeader?.startsWith("Bearer ")) {
      const jwt = authHeader.replace("Bearer ", "").trim();
      const { data: userData, error: userErr } = await supabase.auth.getUser(jwt);
      if (userErr || !userData?.user) {
        return new Response(
          JSON.stringify({ error: "Invalid authentication token" }),
          { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
      actorId = userData.user.id;
      const { data: profile } = await supabase
        .from("profiles")
        .select("role, roles, is_active")
        .eq("id", actorId)
        .maybeSingle();

      const isSuperAdmin =
        profile?.is_active !== false &&
        (profile?.role === "super_admin" ||
          (Array.isArray(profile?.roles) && profile.roles.includes("super_admin")));

      if (!isSuperAdmin) {
        return new Response(
          JSON.stringify({ error: "Forbidden: Super Admin role required" }),
          { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
    } else {
      return new Response(
        JSON.stringify({ error: "Unauthorized" }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const body = await req.json();
    const action = body.action || "publish";

    if (action === "publish") {
      let release: any = null;

      if (body.release_id) {
        const { data, error } = await supabase
          .from("app_releases")
          .select("*")
          .eq("id", body.release_id)
          .single();
        if (error || !data) {
          return new Response(
            JSON.stringify({ error: "Release not found" }),
            { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } }
          );
        }
        release = data;
      } else {
        // Create & publish directly (used by release CLI)
        const {
          platform = "android",
          release_channel = "production",
          version_name,
          build_number,
          min_supported_build,
          release_title,
          release_notes = "",
          apk_storage_path,
          apk_size_bytes,
          sha256,
          abi_variants = {},
          is_mandatory = true,
          send_push_notification = true,
        } = body;

        if (!version_name || !build_number || !apk_storage_path || !apk_size_bytes || !sha256) {
          return new Response(
            JSON.stringify({ error: "Missing required release fields" }),
            { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
          );
        }

        const effectiveMinBuild = is_mandatory
          ? (min_supported_build || build_number)
          : (min_supported_build || 1);

        const { data: inserted, error: insertErr } = await supabase
          .from("app_releases")
          .upsert(
            {
              platform,
              release_channel,
              version_name,
              build_number,
              min_supported_build: effectiveMinBuild,
              release_title: release_title || `SalesApp ${version_name}`,
              release_notes,
              apk_storage_path,
              apk_size_bytes,
              sha256,
              abi_variants,
              is_mandatory,
              send_push_notification,
              status: "draft",
              created_by: actorId,
            },
            { onConflict: "platform,release_channel,build_number" }
          )
          .select("*")
          .single();

        if (insertErr || !inserted) {
          return new Response(
            JSON.stringify({ error: insertErr?.message || "Failed to create release" }),
            { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
          );
        }
        release = inserted;
      }

      // Collect all APK paths (default + any per-ABI variants)
      const keepPaths: string[] = [release.apk_storage_path];
      if (release.abi_variants && typeof release.abi_variants === "object") {
        for (const variant of Object.values(release.abi_variants as Record<string, any>)) {
          if (variant?.apk_storage_path && !keepPaths.includes(variant.apk_storage_path)) {
            keepPaths.push(String(variant.apk_storage_path));
          }
        }
      }

      // Verify all APKs exist in private app-releases bucket before publishing
      for (const path of keepPaths) {
        const folder = path.split("/").slice(0, -1).join("/");
        const fileName = path.split("/").pop();
        const { data: listed, error: listErr } = await supabase.storage
          .from("app-releases")
          .list(folder, { search: fileName });

        if (listErr || !listed || !listed.some((f: any) => f.name === fileName)) {
          return new Response(
            JSON.stringify({ error: `APK not found in storage at ${path}` }),
            { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
          );
        }
      }

      const nowIso = new Date().toISOString();

      // Mark release published
      const { error: pubErr } = await supabase
        .from("app_releases")
        .update({
          status: "published",
          published_by: actorId,
          published_at: nowIso,
        })
        .eq("id", release.id);

      if (pubErr) {
        return new Response(
          JSON.stringify({ error: pubErr.message }),
          { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      // Atomically activate version policy
      const { error: policyErr } = await supabase
        .from("app_version_policy")
        .upsert(
          {
            platform: release.platform,
            release_channel: release.release_channel,
            latest_release_id: release.id,
            latest_version_name: release.version_name,
            latest_build_number: release.build_number,
            min_supported_build: release.min_supported_build,
            apk_storage_path: release.apk_storage_path,
            apk_size_bytes: release.apk_size_bytes,
            sha256: release.sha256,
            abi_variants: release.abi_variants || {},
            release_title: release.release_title,
            release_notes: release.release_notes,
            updated_by: actorId,
            updated_at: nowIso,
          },
          { onConflict: "platform,release_channel" }
        );

      if (policyErr) {
        return new Response(
          JSON.stringify({ error: policyErr.message }),
          { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      // Clean up any older APKs in this channel so Supabase only stores the latest APK(s)
      const removedCount = await cleanupOldApks(
        supabase,
        release.platform,
        release.release_channel,
        keepPaths
      );

      await supabase.from("release_audit_logs").insert({
        release_id: release.id,
        action: "published",
        actor_id: actorId,
        details: {
          version_name: release.version_name,
          build_number: release.build_number,
          min_supported_build: release.min_supported_build,
          channel: release.release_channel,
          cleaned_old_apks: removedCount,
        },
      });

      // Best-effort FCM topic notification (must not fail release publishing)
      let fcmResult: { sent: boolean; error?: string } = { sent: false };
      if (release.send_push_notification) {
        const topic =
          release.release_channel === "testing"
            ? "salesapp_android_testing_updates"
            : "salesapp_android_production_updates";
        fcmResult = await sendTopicUpdateNotification(serviceAccountJson, topic, release);
        await supabase.from("release_audit_logs").insert({
          release_id: release.id,
          action: "notification_sent",
          actor_id: actorId,
          details: { topic, ...fcmResult },
        });
      }

      return new Response(
        JSON.stringify({
          success: true,
          release_id: release.id,
          status: "published",
          cleaned_old_apks: removedCount,
          fcm: fcmResult,
        }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (action === "update_policy") {
      // Emergency minimum-supported-build adjustment
      const {
        platform = "android",
        release_channel = "production",
        min_supported_build,
        reason = "Manual policy adjustment",
      } = body;

      if (!min_supported_build || Number(min_supported_build) < 1) {
        return new Response(
          JSON.stringify({ error: "Valid min_supported_build is required" }),
          { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      const { data: updated, error: updErr } = await supabase
        .from("app_version_policy")
        .update({
          min_supported_build: Number(min_supported_build),
          updated_by: actorId,
          updated_at: new Date().toISOString(),
        })
        .eq("platform", platform)
        .eq("release_channel", release_channel)
        .select("*")
        .single();

      if (updErr) {
        return new Response(
          JSON.stringify({ error: updErr.message }),
          { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      await supabase.from("release_audit_logs").insert({
        release_id: updated.latest_release_id,
        action: "policy_updated",
        actor_id: actorId,
        details: {
          channel: release_channel,
          min_supported_build: Number(min_supported_build),
          reason,
        },
      });

      return new Response(
        JSON.stringify({ success: true, policy: updated }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (action === "withdraw") {
      const { release_id, reason = "Withdrawn by admin" } = body;
      if (!release_id) {
        return new Response(
          JSON.stringify({ error: "release_id is required" }),
          { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      const { error: wErr } = await supabase
        .from("app_releases")
        .update({ status: "withdrawn" })
        .eq("id", release_id);

      if (wErr) {
        return new Response(
          JSON.stringify({ error: wErr.message }),
          { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      await supabase.from("release_audit_logs").insert({
        release_id,
        action: "withdrawn",
        actor_id: actorId,
        details: { reason },
      });

      return new Response(
        JSON.stringify({ success: true, release_id, status: "withdrawn" }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    return new Response(
      JSON.stringify({ error: `Unknown action: ${action}` }),
      { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err: any) {
    console.error("publish-app-release error:", err);
    return new Response(
      JSON.stringify({ error: err?.message || "Internal server error" }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
