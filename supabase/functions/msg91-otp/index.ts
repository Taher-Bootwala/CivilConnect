// CivilHand Edge Function: msg91-otp
// Handles sending and verifying Phone OTPs via WhatsApp using MSG91 v5 API,
// then creates or signs in the user in Supabase Auth.

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.38.4";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const msg91AuthKey = Deno.env.get("MSG91_AUTH_KEY") || "";
    const msg91TemplateId = Deno.env.get("MSG91_OTP_TEMPLATE_ID") || "";

    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    const body = await req.json();
    const { action, phone, otp, full_name, email: signup_email, role = "customer" } = body;

    if (!["customer","professional","worker"].includes(role)) throw new Error("Invalid account type");
    if (typeof phone !== "string" || !/^(?:\+?91)?[6-9]\d{9}$/.test(phone)) {
      return new Response(JSON.stringify({ error: "Mobile number is required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // Clean phone number: MSG91 expects country code without '+' (e.g. 919876543210)
    const cleanPhone = phone.replace(/\D/g, "");
    const formattedWithPlus = cleanPhone.length === 12 && cleanPhone.startsWith("91") ? `+${cleanPhone}` : `+91${cleanPhone}`;
    const formattedMsg91 = cleanPhone.length === 12 && cleanPhone.startsWith("91") ? cleanPhone : `91${cleanPhone}`;

    // 1. ACTION: SEND OTP VIA WHATSAPP
    if (action === "send_otp") {
      if (!msg91AuthKey || !msg91TemplateId) {
        return new Response(
          JSON.stringify({
            error: "MSG91_AUTH_KEY or MSG91_OTP_TEMPLATE_ID not configured in Supabase environment secrets.",
          }),
          { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      // Call MSG91 v5 OTP API with WhatsApp delivery
      const msg91Url = new URL("https://control.msg91.com/api/v5/otp");
      msg91Url.searchParams.set("template_id", msg91TemplateId);
      msg91Url.searchParams.set("mobile", formattedMsg91);
      msg91Url.searchParams.set("authkey", msg91AuthKey);
      msg91Url.searchParams.set("otp_length", "6");

      const response = await fetch(msg91Url.toString(), {
        method: "POST",
        headers: { "Content-Type": "application/json" },
      });

      const data = await response.json();

      if (data.type === "error") {
        throw new Error(data.message || "Failed to send OTP via MSG91");
      }

      return new Response(
        JSON.stringify({ success: true, message: "OTP sent via WhatsApp" }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // 2. ACTION: VERIFY OTP & CREATE / SIGN-IN SUPABASE SESSION
    if (action === "verify_otp") {
      if (!otp) throw new Error("OTP code is required");

      let isVerified = false;

      // Check MSG91 keys
      if (!msg91AuthKey) {
        return new Response(
          JSON.stringify({ error: "MSG91_AUTH_KEY not configured in Supabase environment secrets." }),
          { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      const verifyUrl = new URL("https://control.msg91.com/api/v5/otp/verify");
      verifyUrl.searchParams.set("otp", otp.trim());
      verifyUrl.searchParams.set("mobile", formattedMsg91);
      verifyUrl.searchParams.set("authkey", msg91AuthKey);

      const verifyRes = await fetch(verifyUrl.toString(), {
        method: "POST",
        headers: { "Content-Type": "application/json" },
      });

      const verifyData = await verifyRes.json();
      if (verifyData.type === "success") {
        isVerified = true;
      } else {
        return new Response(
          JSON.stringify({ error: verifyData.message || "Invalid OTP code" }),
          { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      if (isVerified) {
        // Bind verified phone to Auth identity; editable profile contact data cannot establish identity.
        const { data: identity, error: lookupError } = await supabase.rpc("verified_phone_identity", { mobile: formattedWithPlus });
        if (lookupError) throw lookupError;
        const expected = role === "professional" ? "worker" : role;
        if (identity && (identity.role !== expected || !identity.active)) throw new Error("Account type conflict or restricted account");
        let email = identity?.email;
        let id = identity?.id;
        if (!identity) {
          const cleanSignupEmail = typeof signup_email === "string" && signup_email.includes("@")
            ? signup_email.trim().toLowerCase()
            : "";
          email = cleanSignupEmail || (crypto.randomUUID() + "@phone.civilhand.invalid");
          const { data, error } = await supabase.auth.admin.createUser({ email, phone: formattedWithPlus, email_confirm:true, phone_confirm:true, user_metadata:{ role:expected, full_name:full_name || "" } });
          if (error) throw error;
          id = data.user.id;
        }
        if (!email) throw new Error("Use the existing phone sign-in provider for this identity");
        const { data:linkData, error:linkErr } = await supabase.auth.admin.generateLink({type:"magiclink", email});
        if (linkErr || linkData.user.id !== id) throw new Error("Identity verification failed");
        const userId = id;
        return new Response(
          JSON.stringify({
            success: true,
            user_id: userId,
            token_hash: linkData?.properties?.hashed_token,
            verification_type: "msg91_whatsapp",
          }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
    }

    return new Response(JSON.stringify({ error: "Invalid action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
