// CivilConnect Edge Function: msg91-otp
// Handles rate-limited Phone OTP delivery & verification via MSG91 v5 API

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.38.4";

const EMAIL_RE = /^[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}$/i;

function getCorsHeaders(req: Request): Record<string, string> {
  const origin = req.headers.get("origin") || "";
  const allowed = (Deno.env.get("ALLOWED_ORIGINS") || Deno.env.get("ADMIN_REDIRECT_URL") || "")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean)
    .map((s) => {
      try {
        return new URL(s).origin;
      } catch {
        return s;
      }
    });
  const headers: Record<string, string> = {
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
  if (origin && allowed.includes(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
  }
  return headers;
}

serve(async (req) => {
  const corsHeaders = getCorsHeaders(req);
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const msg91AuthKey = Deno.env.get("MSG91_AUTH_KEY") || "";
    const msg91TemplateId = Deno.env.get("MSG91_OTP_TEMPLATE_ID") || "";

    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    const body = await req.json();
    const { action, phone, otp, full_name, email: signup_email, role = "customer" } = body;

    if (!["customer", "professional", "worker"].includes(role)) {
      return new Response(JSON.stringify({ error: "Invalid account type" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (typeof phone !== "string" || !/^(?:\+?91)?[6-9]\d{9}$/.test(phone.trim())) {
      return new Response(JSON.stringify({ error: "Valid Indian mobile number is required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const cleanPhone = phone.replace(/\D/g, "");
    const formattedWithPlus =
      cleanPhone.length === 12 && cleanPhone.startsWith("91") ? `+${cleanPhone}` : `+91${cleanPhone}`;
    const formattedMsg91 =
      cleanPhone.length === 12 && cleanPhone.startsWith("91") ? cleanPhone : `91${cleanPhone}`;

    const clientIp =
      (req.headers.get("x-forwarded-for") || "").split(",")[0]?.trim() ||
      req.headers.get("x-real-ip") ||
      "unknown";

    if (action === "send_otp") {
      if (!msg91AuthKey || !msg91TemplateId) {
        return new Response(JSON.stringify({ error: "OTP service unavailable" }), {
          status: 503,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { data: phoneLimit } = await supabase.rpc("consume_rate_limit", {
        p_bucket_key: `otp_send:${formattedWithPlus}`,
        p_max_requests: 5,
        p_window_seconds: 600,
        p_lockout_seconds: 300,
      });
      const { data: ipLimit } = await supabase.rpc("consume_rate_limit", {
        p_bucket_key: `otp_send_ip:${clientIp}`,
        p_max_requests: 15,
        p_window_seconds: 600,
        p_lockout_seconds: 300,
      });
      if (phoneLimit?.allowed === false || ipLimit?.allowed === false) {
        return new Response(JSON.stringify({ error: "Too many OTP requests. Please try again later." }), {
          status: 429,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const msg91Url = new URL("https://control.msg91.com/api/v5/otp");
      msg91Url.searchParams.set("template_id", msg91TemplateId);
      msg91Url.searchParams.set("mobile", formattedMsg91);
      msg91Url.searchParams.set("authkey", msg91AuthKey);
      msg91Url.searchParams.set("otp_length", "6");

      const response = await fetch(msg91Url.toString(), {
        method: "POST",
        signal: AbortSignal.timeout(8000),
        headers: { "Content-Type": "application/json" },
      });
      const data = await response.json();
      if (!response.ok || data.type === "error") {
        return new Response(JSON.stringify({ error: "Unable to dispatch OTP" }), {
          status: 502,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      return new Response(JSON.stringify({ success: true, message: "OTP sent via WhatsApp" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "verify_otp") {
      if (typeof otp !== "string" || !/^\d{6}$/.test(otp.trim())) {
        return new Response(JSON.stringify({ error: "Valid 6-digit OTP code is required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (!msg91AuthKey) {
        return new Response(JSON.stringify({ error: "OTP verification unavailable" }), {
          status: 503,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { data: verifyLimit } = await supabase.rpc("consume_rate_limit", {
        p_bucket_key: `otp_verify:${formattedWithPlus}`,
        p_max_requests: 5,
        p_window_seconds: 600,
        p_lockout_seconds: 900,
      });
      if (verifyLimit?.allowed === false) {
        return new Response(JSON.stringify({ error: "Too many failed OTP attempts. Please try again later." }), {
          status: 429,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const verifyUrl = new URL("https://control.msg91.com/api/v5/otp/verify");
      verifyUrl.searchParams.set("otp", otp.trim());
      verifyUrl.searchParams.set("mobile", formattedMsg91);
      verifyUrl.searchParams.set("authkey", msg91AuthKey);

      const verifyRes = await fetch(verifyUrl.toString(), {
        method: "POST",
        signal: AbortSignal.timeout(8000),
        headers: { "Content-Type": "application/json" },
      });
      const verifyData = await verifyRes.json();
      if (!verifyRes.ok || verifyData.type !== "success") {
        return new Response(JSON.stringify({ error: "Invalid or expired OTP code" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { data: identity, error: lookupError } = await supabase.rpc("verified_phone_identity", {
        mobile: formattedWithPlus,
      });
      if (lookupError) throw lookupError;

      const expected = role === "professional" ? "worker" : role;
      if (identity && (identity.role !== expected || !identity.active)) {
        return new Response(JSON.stringify({ error: "Account type conflict or restricted account" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      let email = identity?.email;
      let id = identity?.id;

      if (!identity) {
        const cleanSignupEmail =
          typeof signup_email === "string" && EMAIL_RE.test(signup_email.trim())
            ? signup_email.trim().toLowerCase()
            : "";

        if (cleanSignupEmail) {
          const { data: existingProfile } = await supabase
            .from("profiles")
            .select("id")
            .ilike("email", cleanSignupEmail)
            .maybeSingle();
          if (existingProfile) {
            return new Response(JSON.stringify({ error: "Unable to complete verification with this account details" }), {
              status: 409,
              headers: { ...corsHeaders, "Content-Type": "application/json" },
            });
          }
        }

        // Never mark an unverified user-supplied email as email_confirm:true;
        // anchor phone identity on a synthetic internal domain until user verifies their email.
        email = `${crypto.randomUUID()}@phone.civilconnect.invalid`;
        const cleanFullName =
          typeof full_name === "string" ? full_name.trim().slice(0, 100) : "";

        const { data, error } = await supabase.auth.admin.createUser({
          email,
          phone: formattedWithPlus,
          email_confirm: true,
          phone_confirm: true,
          user_metadata: {
            role: expected,
            full_name: cleanFullName,
            ...(cleanSignupEmail ? { pending_contact_email: cleanSignupEmail } : {}),
          },
        });
        if (error) throw error;
        id = data.user.id;
      }

      if (!email) {
        return new Response(JSON.stringify({ error: "Use the existing phone sign-in provider" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { data: linkData, error: linkErr } = await supabase.auth.admin.generateLink({
        type: "magiclink",
        email,
      });
      if (linkErr || linkData.user.id !== id) {
        return new Response(JSON.stringify({ error: "Identity verification failed" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      return new Response(
        JSON.stringify({
          success: true,
          user_id: id,
          token_hash: linkData?.properties?.hashed_token,
          verification_type: "msg91_whatsapp",
        }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    return new Response(JSON.stringify({ error: "Invalid action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    console.error("msg91-otp failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Authentication service error" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
