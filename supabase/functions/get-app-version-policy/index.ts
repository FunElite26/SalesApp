// supabase/functions/get-app-version-policy/index.ts
// Returns the authoritative app_version_policy for a platform + release_channel,
// and optionally generates a short-lived signed URL for the latest APK in the
// private `app-releases` bucket (allowing pre-login mandatory updates).

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

    if (!supabaseUrl || !supabaseServiceKey) {
      return new Response(
        JSON.stringify({ error: "Missing Supabase configuration" }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    let platform = "android";
    let channel = "production";
    let includeDownloadUrl = false;

    if (req.method === "GET") {
      const url = new URL(req.url);
      platform = url.searchParams.get("platform") || "android";
      channel = url.searchParams.get("channel") || "production";
      includeDownloadUrl = url.searchParams.get("include_download_url") === "true";
    } else {
      const body = await req.json().catch(() => ({}));
      platform = body.platform || "android";
      channel = body.channel || "production";
      includeDownloadUrl = Boolean(body.include_download_url);
    }

    if (!["production", "testing"].includes(channel)) {
      return new Response(
        JSON.stringify({ error: "Invalid release channel" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const { data: policy, error } = await supabase
      .from("app_version_policy")
      .select("*")
      .eq("platform", platform)
      .eq("release_channel", channel)
      .maybeSingle();

    if (error) {
      return new Response(
        JSON.stringify({ error: error.message }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (!policy) {
      return new Response(
        JSON.stringify({
          policy: null,
          download_url: null,
          server_time: new Date().toISOString(),
        }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    let downloadUrl: string | null = null;
    if (includeDownloadUrl && policy.apk_storage_path) {
      const { data: signedData, error: signedError } = await supabase.storage
        .from("app-releases")
        .createSignedUrl(policy.apk_storage_path, 600); // 10 minutes

      if (signedError) {
        console.error("Failed to create signed URL:", signedError);
        return new Response(
          JSON.stringify({ error: "APK download URL could not be generated" }),
          { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
      downloadUrl = signedData?.signedUrl ?? null;
    }

    return new Response(
      JSON.stringify({
        policy,
        download_url: downloadUrl,
        server_time: new Date().toISOString(),
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err: any) {
    console.error("get-app-version-policy error:", err);
    return new Response(
      JSON.stringify({ error: err?.message || "Internal server error" }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
