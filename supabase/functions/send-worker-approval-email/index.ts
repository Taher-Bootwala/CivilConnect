// CivilConnect Edge Function: send-worker-approval-email
// Service-role-only HTML-escaped worker approval notification emailer

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.38.4";

const EMAIL_RE = /^[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}$/i;

function timingSafeEqualStr(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const ab = enc.encode(a);
  const bb = enc.encode(b);
  if (ab.length !== bb.length) return false;
  let diff = 0;
  for (let i = 0; i < ab.length; i++) {
    diff |= ab[i] ^ bb[i];
  }
  return diff === 0;
}

function escapeHtml(raw: string): string {
  return raw
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

serve(async (req) => {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405,
      headers: { "Content-Type": "application/json" },
    });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
    const brevoApiKey = Deno.env.get("BREVO_API_KEY");
    const resendApiKey = Deno.env.get("RESEND_API_KEY");
    const senderEmail = Deno.env.get("SENDER_EMAIL") || "no-reply@civilhand.in";
    const senderName = "CivilConnect Pro Network";

    const authHeader = req.headers.get("Authorization") || "";
    if (!supabaseKey || !timingSafeEqualStr(authHeader, `Bearer ${supabaseKey}`)) {
      return new Response(JSON.stringify({ error: "Forbidden" }), {
        status: 403,
        headers: { "Content-Type": "application/json" },
      });
    }

    const supabase = createClient(supabaseUrl, supabaseKey);
    const body = await req.json();
    const { labor_id, worker_email, worker_name, skills = [] } = body;

    let targetEmail = typeof worker_email === "string" ? worker_email.trim() : "";
    let targetName = typeof worker_name === "string" && worker_name.trim() ? worker_name.trim() : "Professional";

    if (typeof labor_id === "string" && (!targetEmail || targetName === "Professional")) {
      const { data: profile } = await supabase
        .from("profiles")
        .select("full_name, email")
        .eq("id", labor_id)
        .single();

      if (profile) {
        targetEmail = targetEmail || profile.email || "";
        if (targetName === "Professional" && profile.full_name) {
          targetName = profile.full_name;
        }
      }
    }

    if (!targetEmail || !EMAIL_RE.test(targetEmail)) {
      return new Response(JSON.stringify({ error: "Valid worker email is required" }), {
        status: 400,
        headers: { "Content-Type": "application/json" },
      });
    }

    const safeName = escapeHtml(targetName.slice(0, 100));
    const safeSkills = Array.isArray(skills)
      ? skills.filter((s): s is string => typeof s === "string").slice(0, 20).map((s) => escapeHtml(s.trim().slice(0, 80)))
      : [];

    const skillsHtml = safeSkills.length > 0
      ? `<ul>${safeSkills.map((s) => `<li style="margin-bottom: 4px;"><strong>${s}</strong></li>`).join("")}</ul>`
      : "<p>Your registered trade skills have been approved.</p>";

    const emailHtml = `
      <!DOCTYPE html>
      <html>
      <head>
        <meta charset="utf-8">
        <style>
          body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; background-color: #f8fafc; margin: 0; padding: 24px; color: #171717; }
          .container { max-width: 580px; margin: 0 auto; background: #ffffff; border-radius: 16px; overflow: hidden; border: 1px solid #e0e0e0; }
          .header { background: #171717; padding: 32px 24px; text-align: center; color: #ffd426; }
          .header h1 { margin: 0; font-size: 24px; font-weight: 800; }
          .content { padding: 32px 24px; }
          .badge { display: inline-block; background: #ecfdf5; color: #218653; font-weight: 700; padding: 6px 14px; border-radius: 9999px; font-size: 13px; margin-bottom: 20px; }
          .footer { padding: 20px 24px; font-size: 12px; color: #737373; text-align: center; border-top: 1px solid #f5f5f5; background: #fafafa; }
        </style>
      </head>
      <body>
        <div class="container">
          <div class="header">
            <h1>CivilConnect Partner</h1>
          </div>
          <div class="content">
            <span class="badge">ACCOUNT APPROVED</span>
            <h2>Welcome to the Network, ${safeName}!</h2>
            <p>Your CivilConnect professional application and KYC verification have been approved.</p>
            <p><strong>Approved Trade Skills:</strong></p>
            ${skillsHtml}
            <p>You can now go Online in the CivilConnect mobile app to receive service dispatches.</p>
          </div>
          <div class="footer">
            &copy; ${new Date().getFullYear()} CivilConnect Services. All rights reserved.
          </div>
        </div>
      </body>
      </html>
    `;

    let providerUsed = "none";
    if (brevoApiKey) {
      providerUsed = "brevo";
      const brevoRes = await fetch("https://api.brevo.com/v3/smtp/email", {
        method: "POST",
        signal: AbortSignal.timeout(8000),
        headers: {
          "api-key": brevoApiKey,
          "Content-Type": "application/json",
          Accept: "application/json",
        },
        body: JSON.stringify({
          sender: { name: senderName, email: senderEmail },
          to: [{ email: targetEmail, name: targetName.slice(0, 100) }],
          subject: "Your CivilConnect Professional Account is Approved",
          htmlContent: emailHtml,
        }),
      });
      if (!brevoRes.ok) throw new Error("Provider declined email");
    } else if (resendApiKey) {
      providerUsed = "resend";
      const resendRes = await fetch("https://api.resend.com/emails", {
        method: "POST",
        signal: AbortSignal.timeout(8000),
        headers: {
          Authorization: `Bearer ${resendApiKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          from: `${senderName} <${senderEmail}>`,
          to: [targetEmail],
          subject: "Your CivilConnect Professional Account is Approved",
          htmlContent: emailHtml,
        }),
      });
      if (!resendRes.ok) throw new Error("Provider declined email");
    } else {
      return new Response(JSON.stringify({ error: "Email provider unavailable" }), {
        status: 503,
        headers: { "Content-Type": "application/json" },
      });
    }

    return new Response(
      JSON.stringify({ success: true, provider: providerUsed }),
      { headers: { "Content-Type": "application/json" } },
    );
  } catch (err) {
    console.error("send-worker-approval-email failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Failed to send approval email" }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});
