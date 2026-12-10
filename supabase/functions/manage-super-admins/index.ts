// CivilConnect Edge Function: manage-super-admins
// Super Admin-only lifecycle endpoint requiring AAL2 + TOTP MFA + active super_admin role:
// - create_super_admin: creates an email/password Super Admin account and flags first-login passkey setup
// - update_super_admin: toggles active status or passkey-setup requirement on another Super Admin
// - confirm_passkey_setup: verifies registered WebAuthn passkey in Supabase Auth before clearing first-login flag

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.38.4";

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const EMAIL_RE = /^[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}$/i;

function isStrongAdminPassword(pw: string): boolean {
  return (
    pw.length >= 12 &&
    pw.length <= 128 &&
    /[A-Z]/.test(pw) &&
    /[a-z]/.test(pw) &&
    /\d/.test(pw) &&
    /[^A-Za-z0-9]/.test(pw)
  );
}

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
    "Content-Type": "application/json",
    "Vary": "Origin",
  };
  if (origin && allowed.includes(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
  }
  return headers;
}

function jsonResponse(payload: unknown, status: number, headers: Record<string, string>) {
  return new Response(JSON.stringify(payload), { status, headers });
}

serve(async (req) => {
  const headers = getCorsHeaders(req);
  if (req.method === "OPTIONS") return new Response("ok", { headers });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, headers);

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authHeader = req.headers.get("Authorization") || "";
    if (!authHeader.startsWith("Bearer ")) {
      return jsonResponse({ error: "Unauthorized" }, 401, headers);
    }

    const token = authHeader.replace("Bearer ", "");
    const caller = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: authHeader } } });
    const service = createClient(supabaseUrl, serviceKey);

    const { data: { user }, error: uErr } = await service.auth.getUser(token);
    if (uErr || !user) {
      return jsonResponse({ error: "Unauthorized" }, 401, headers);
    }

    // Enforce both AAL2 + password + totp via DB can_admin() AND authoritative super_admin role
    const [{ data: allowed }, { data: callerProfile }] = await Promise.all([
      caller.rpc("can_admin", { p_permission: "admins.manage" }),
      service.from("profiles").select("role, is_active").eq("id", user.id).maybeSingle(),
    ]);

    if (
      allowed !== true ||
      !callerProfile ||
      callerProfile.role !== "super_admin" ||
      callerProfile.is_active !== true
    ) {
      return jsonResponse({ error: "Forbidden: active AAL2 Super Admin required" }, 403, headers);
    }

    const body = await req.json();
    const action = typeof body?.action === "string" ? body.action : "";

    if (action === "create_super_admin") {
      const cleanEmail = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
      const password = typeof body.password === "string" ? body.password : "";
      const cleanName = typeof body.full_name === "string" ? body.full_name.trim() : "";
      const requirePasskey = body.require_passkey_setup !== false;

      if (!cleanEmail || cleanEmail.length > 254 || !EMAIL_RE.test(cleanEmail)) {
        return jsonResponse({ error: "A valid work email address is required" }, 400, headers);
      }
      if (!isStrongAdminPassword(password)) {
        return jsonResponse(
          { error: "Password must be 12-128 chars with uppercase, lowercase, number, and symbol" },
          400,
          headers,
        );
      }
      if (cleanName.length > 120) {
        return jsonResponse({ error: "Full name must be 120 characters or fewer" }, 400, headers);
      }

      // Guard against silently hijacking or converting any existing customer/worker/admin profile
      const { data: existingLookup } = await service.rpc("lookup_login_email", {
        p_email: cleanEmail,
      });
      if (existingLookup?.exists === true) {
        return jsonResponse({ error: "An account with this email already exists" }, 409, headers);
      }

      const displayName = cleanName || cleanEmail.split("@")[0] || "Super Admin";
      const created = await service.auth.admin.createUser({
        email: cleanEmail,
        password,
        email_confirm: true,
        user_metadata: { full_name: displayName },
      });

      if (created.error || !created.data?.user?.id) {
        const msg = created.error?.message || "Could not create user account";
        const status = /already|exists|registered/i.test(msg) ? 409 : 400;
        return jsonResponse({ error: msg }, status, headers);
      }

      const newUserId = created.data.user.id;
      const { error: updErr } = await service
        .from("profiles")
        .update({
          role: "super_admin",
          is_active: true,
          full_name: displayName,
          require_passkey_setup: requirePasskey,
          updated_at: new Date().toISOString(),
        })
        .eq("id", newUserId);

      if (updErr) {
        await service.auth.admin.deleteUser(newUserId);
        return jsonResponse({ error: "Failed to assign Super Admin role" }, 500, headers);
      }

      await service.from("customer_profiles").delete().eq("id", newUserId);

      await service.from("audit_logs").insert({
        actor_id: user.id,
        action: "create_super_admin",
        entity_type: "administrator",
        entity_id: newUserId,
        new_data: {
          email: cleanEmail,
          role: "super_admin",
          require_passkey_setup: requirePasskey,
        },
      });

      return jsonResponse(
        {
          success: true,
          id: newUserId,
          email: cleanEmail,
          require_passkey_setup: requirePasskey,
        },
        200,
        headers,
      );
    }

    if (action === "update_super_admin") {
      const targetId = typeof body.target_id === "string" ? body.target_id.trim() : "";
      if (!UUID_RE.test(targetId)) {
        return jsonResponse({ error: "Valid target_id is required" }, 400, headers);
      }
      if (targetId === user.id) {
        return jsonResponse({ error: "Cannot alter your own Super Admin state here" }, 400, headers);
      }

      const { data: targetProfile, error: tErr } = await service
        .from("profiles")
        .select("id, role, is_active, require_passkey_setup")
        .eq("id", targetId)
        .maybeSingle();
      if (tErr || !targetProfile || targetProfile.role !== "super_admin") {
        return jsonResponse({ error: "Target Super Admin not found" }, 404, headers);
      }

      const updates: Record<string, unknown> = { updated_at: new Date().toISOString() };
      if (typeof body.is_active === "boolean") {
        if (!body.is_active) {
          const { count } = await service
            .from("profiles")
            .select("id", { count: "exact", head: true })
            .eq("role", "super_admin")
            .eq("is_active", true)
            .neq("id", targetId);
          if (!count || count < 1) {
            return jsonResponse({ error: "Cannot suspend the final active Super Admin" }, 409, headers);
          }
        }
        updates.is_active = body.is_active;
      }
      if (typeof body.require_passkey_setup === "boolean") {
        updates.require_passkey_setup = body.require_passkey_setup;
      }

      if (Object.keys(updates).length <= 1) {
        return jsonResponse({ error: "No supported update fields supplied" }, 400, headers);
      }

      const { error: uProfileErr } = await service.from("profiles").update(updates).eq("id", targetId);
      if (uProfileErr) {
        return jsonResponse({ error: uProfileErr.message || "Update rejected" }, 400, headers);
      }

      await service.from("audit_logs").insert({
        actor_id: user.id,
        action: "update_super_admin",
        entity_type: "administrator",
        entity_id: targetId,
        old_data: {
          is_active: targetProfile.is_active,
          require_passkey_setup: targetProfile.require_passkey_setup,
        },
        new_data: updates,
      });

      return jsonResponse({ success: true }, 200, headers);
    }

    if (action === "confirm_passkey_setup") {
      const passkeyId = typeof body.passkey_id === "string" ? body.passkey_id.trim() : "";
      const pkRes = await fetch(`${supabaseUrl}/auth/v1/passkeys`, {
        method: "GET",
        signal: AbortSignal.timeout(8000),
        headers: {
          apikey: anonKey,
          Authorization: authHeader,
        },
      });
      if (!pkRes.ok) {
        return jsonResponse({ error: "Could not verify passkeys with authentication server" }, 502, headers);
      }
      const passkeys = await pkRes.json();
      const verified = Array.isArray(passkeys) &&
        passkeys.length > 0 &&
        (!passkeyId || passkeys.some((p: any) => String(p?.id || "") === passkeyId));

      if (!verified) {
        return jsonResponse({ error: "No registered WebAuthn passkey found for this account" }, 409, headers);
      }

      const nowIso = new Date().toISOString();
      const { error: updErr } = await service
        .from("profiles")
        .update({
          require_passkey_setup: false,
          passkey_enrolled_at: nowIso,
          updated_at: nowIso,
        })
        .eq("id", user.id);
      if (updErr) {
        return jsonResponse({ error: "Failed to finalize passkey enrollment state" }, 500, headers);
      }

      await service.from("audit_logs").insert({
        actor_id: user.id,
        action: "passkey_enrolled",
        entity_type: "administrator",
        entity_id: user.id,
        new_data: { passkey_id: passkeyId || null, enrolled_at: nowIso },
      });

      return jsonResponse({ success: true }, 200, headers);
    }

    return jsonResponse({ error: "Unknown action" }, 400, headers);
  } catch (err) {
    console.error("manage-super-admins failure", err instanceof Error ? err.name : "unknown");
    return jsonResponse({ error: "Super Admin operation failed" }, 500, headers);
  }
});
