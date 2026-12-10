// CivilConnect Edge Function: invite-admin
// Enforces Super Admin AAL2 authorization, email validation, 48h invitation, and rollback on email delivery failure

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
    "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Content-Type": "application/json",
    "Vary": "Origin",
  };
  if (origin && allowed.includes(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
  }
  return headers;
}

serve(async (req) => {
  const headers = getCorsHeaders(req);
  if (req.method === "OPTIONS") return new Response("ok", { headers });
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), { status: 405, headers });
  }

  let createdInvitationId: string | null = null;
  let server: ReturnType<typeof createClient> | null = null;

  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const redirectTo = Deno.env.get("ADMIN_REDIRECT_URL");
    if (!redirectTo) {
      return new Response(JSON.stringify({ error: "Invitation delivery unavailable" }), { status: 503, headers });
    }

    const authHeader = req.headers.get("Authorization") || "";
    if (!authHeader.startsWith("Bearer ")) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers });
    }

    const caller = createClient(url, anonKey, { global: { headers: { Authorization: authHeader } } });
    server = createClient(url, serviceKey);

    const { email } = await req.json();
    const cleanEmail = typeof email === "string" ? email.trim().toLowerCase() : "";
    if (!cleanEmail || cleanEmail.length > 254 || !EMAIL_RE.test(cleanEmail)) {
      return new Response(JSON.stringify({ error: "Valid work email is required" }), { status: 400, headers });
    }

    // RPC enforces super_admin + AAL2 + TOTP MFA + uniqueness + audit logging
    const { data: id, error } = await caller.rpc("create_admin_invitation", { address: cleanEmail });
    if (error || !id) {
      return new Response(JSON.stringify({ error: "Invitation denied" }), { status: 403, headers });
    }
    createdInvitationId = String(id);

    const invited = await server.auth.admin.inviteUserByEmail(cleanEmail, { redirectTo });
    if (invited.error || !invited.data?.user?.id) throw invited.error || new Error("Invite dispatch failed");

    const saved = await server
      .from("admin_invitations")
      .update({ recipient: invited.data.user.id })
      .eq("id", id)
      .select("id")
      .single();
    if (saved.error) throw saved.error;

    return new Response(JSON.stringify({ id }), { headers });
  } catch (err) {
    // Revoke dangling invitation row if Supabase auth invite dispatch failed
    if (createdInvitationId && server) {
      await server
        .from("admin_invitations")
        .update({ revoked_at: new Date().toISOString() })
        .eq("id", createdInvitationId)
        .is("accepted_at", null);
    }
    console.error("invite-admin failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Invitation delivery failed" }), { status: 400, headers });
  }
});
