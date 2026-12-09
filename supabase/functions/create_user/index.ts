// Supabase Edge Function: create_user
// Admin-only: creates a new auth user + profile row using service role key
// The service role key NEVER lives in the Flutter client

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

interface CreateUserRequest {
  email: string;
  password: string;
  full_name: string;
  phone?: string;
  role:
    | "super_admin"
    | "admin"
    | "sales"
    | "factory"
    | "purchase"
    | "sales_head"
    | "manager"
    | "service_head"
    | "complaints"
    | "installation"
    | "boq"
    | "crm_staff"
    | "accounts"
    | "technician";
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
    );

    // Verify calling user is admin
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: { user: callingUser }, error: userError } =
      await supabase.auth.getUser(authHeader.replace("Bearer ", ""));

    if (userError || !callingUser) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: callerProfile } = await supabase
      .from("profiles")
      .select("role, roles, is_active")
      .eq("id", callingUser.id)
      .single();

    const callerRoles = Array.isArray(callerProfile?.roles) ? callerProfile.roles : [];
    const isCallerSuperAdmin =
      callerProfile?.role === "super_admin" || callerRoles.includes("super_admin");
    const isCallerAdmin =
      isCallerSuperAdmin ||
      callerProfile?.role === "admin" ||
      callerRoles.includes("admin");

    if (!isCallerAdmin || !callerProfile?.is_active) {
      return new Response(JSON.stringify({ error: "Admin access required" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const body: CreateUserRequest = await req.json();
    const { email, password, full_name, phone, role } = body;

    // Validate inputs
    if (!email || !password || !full_name || !role) {
      return new Response(
        JSON.stringify({ error: "email, password, full_name, and role are required" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (password.length < 8) {
      return new Response(
        JSON.stringify({ error: "Password must be at least 8 characters" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const validRoles = [
      "super_admin",
      "admin",
      "sales",
      "factory",
      "purchase",
      "sales_head",
      "manager",
      "service_head",
      "complaints",
      "installation",
      "boq",
      "crm_staff",
      "accounts",
      "technician",
    ];
    if (!validRoles.includes(role)) {
      return new Response(
        JSON.stringify({ error: "Invalid role" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (role === "super_admin" && !isCallerSuperAdmin) {
      return new Response(
        JSON.stringify({ error: "Only Super Admin can create a Super Admin" }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Create auth user
    const { data: newUser, error: createError } =
      await supabase.auth.admin.createUser({
        email,
        password,
        email_confirm: true, // skip email confirmation for internal users
        user_metadata: { full_name, role },
      });

    if (createError) {
      return new Response(JSON.stringify({ error: createError.message }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // Update profile (trigger may have already created it, just ensure correct role)
    await supabase
      .from("profiles")
      .upsert({
        id: newUser.user!.id,
        full_name,
        email,
        phone: phone || null,
        role,
        roles: [role],
        is_active: true,
      });

    return new Response(
      JSON.stringify({ success: true, user_id: newUser.user!.id }),
      {
        status: 201,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  } catch (error) {
    console.error("create_user error:", error);
    return new Response(
      JSON.stringify({ error: "Internal server error" }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  }
});
