// CivilConnect Edge Function: notification-dispatcher
// Service-role-only dispatcher for persistent inbox & FCM notifications

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.38.4";

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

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
    const fcmServerKey = Deno.env.get("FCM_SERVER_KEY") || "";
    const authHeader = req.headers.get("Authorization") || "";
    if (!supabaseKey || !timingSafeEqualStr(authHeader, `Bearer ${supabaseKey}`)) {
      return new Response(JSON.stringify({ error: "Forbidden" }), {
        status: 403,
        headers: { "Content-Type": "application/json" },
      });
    }

    const supabase = createClient(supabaseUrl, supabaseKey);
    const { user_id, title, body, notification_type, data = {} } = await req.json();

    if (
      typeof user_id !== "string" ||
      !UUID_RE.test(user_id) ||
      typeof title !== "string" ||
      !title.trim() ||
      typeof body !== "string" ||
      !body.trim()
    ) {
      return new Response(JSON.stringify({ error: "user_id, title, and body are required" }), {
        status: 400,
        headers: { "Content-Type": "application/json" },
      });
    }

    const { data: dbNotification, error: dbErr } = await supabase
      .from("notifications")
      .insert({
        user_id,
        title: title.trim(),
        body: body.trim(),
        notification_type: typeof notification_type === "string" ? notification_type : "general",
        data: data && typeof data === "object" ? data : {},
        is_read: false,
      })
      .select()
      .single();
    if (dbErr) throw dbErr;

    const { data: tokens } = await supabase
      .from("device_tokens")
      .select("fcm_token")
      .eq("user_id", user_id)
      .eq("is_active", true);

    let dispatched = 0;
    if (tokens && tokens.length > 0 && fcmServerKey) {
      for (const t of tokens) {
        try {
          const res = await fetch("https://fcm.googleapis.com/fcm/send", {
            method: "POST",
            signal: AbortSignal.timeout(5000),
            headers: {
              Authorization: `key=${fcmServerKey}`,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              to: t.fcm_token,
              notification: { title: title.trim(), body: body.trim(), sound: "default" },
              data: {
                ...(data && typeof data === "object" ? data : {}),
                notification_id: dbNotification.id,
                notification_type,
              },
            }),
          });
          if (res.ok) dispatched += 1;
        } catch {
          // Non-fatal push dispatch error; notification remains in inbox
        }
      }
    }

    return new Response(
      JSON.stringify({
        success: true,
        notification_id: dbNotification.id,
        dispatched_tokens_count: dispatched,
      }),
      { headers: { "Content-Type": "application/json" } },
    );
  } catch (err) {
    console.error("notification-dispatcher failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Notification dispatch failed" }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});
