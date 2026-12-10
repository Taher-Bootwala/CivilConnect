// CivilConnect Edge Function: verify-job
// Handles On-the-way, Arrival, Salted + Brute-Force-Protected Start OTP, and Work Completion

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.38.4";

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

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

function timingSafeEqualHex(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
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
    const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const supabase = createClient(supabaseUrl, supabaseKey);

    const authHeader = req.headers.get("Authorization");
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const { data: { user }, error: authErr } = await supabase.auth.getUser(authHeader.replace("Bearer ", ""));
    if (authErr || !user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: account, error: accErr } = await supabase
      .from("profiles")
      .select("role, is_active")
      .eq("id", user.id)
      .single();
    if (accErr || !account?.is_active || account.role !== "worker") {
      return new Response(JSON.stringify({ error: "Forbidden" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    if ((await supabase.rpc("worker_eligible", { p_id: user.id })).data !== true) {
      return new Response(JSON.stringify({ error: "Worker restricted" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const body = await req.json();
    const { booking_id, action, latitude, longitude, otp } = body;

    if (typeof booking_id !== "string" || !UUID_RE.test(booking_id)) {
      return new Response(JSON.stringify({ error: "Valid booking_id is required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (latitude !== undefined && (typeof latitude !== "number" || !Number.isFinite(latitude) || latitude < -90 || latitude > 90)) {
      return new Response(JSON.stringify({ error: "Invalid latitude" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    if (longitude !== undefined && (typeof longitude !== "number" || !Number.isFinite(longitude) || longitude < -180 || longitude > 180)) {
      return new Response(JSON.stringify({ error: "Invalid longitude" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: booking, error: bErr } = await supabase
      .from("bookings")
      .select("id, status, labor_id, start_otp_hash, start_otp_salt, start_otp_attempts, start_otp_locked_until")
      .eq("id", booking_id)
      .single();

    if (bErr || !booking) {
      return new Response(JSON.stringify({ error: "Booking not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    if (booking.labor_id !== user.id) {
      return new Response(JSON.stringify({ error: "Forbidden" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const now = new Date().toISOString();

    if (action === "on_the_way") {
      if (booking.status !== "ACCEPTED") {
        return new Response(JSON.stringify({ error: "Booking must be ACCEPTED" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const { error: transitionError } = await supabase
        .from("bookings")
        .update({ status: "ON_THE_WAY", on_the_way_at: now })
        .eq("id", booking_id)
        .eq("status", booking.status)
        .eq("labor_id", user.id)
        .select("id")
        .single();
      if (transitionError) throw transitionError;

      return new Response(JSON.stringify({ success: true, status: "ON_THE_WAY" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "arrive") {
      if (booking.status !== "ON_THE_WAY" && booking.status !== "ACCEPTED") {
        return new Response(JSON.stringify({ error: "Invalid state transition for arrival" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { error: transitionError } = await supabase
        .from("bookings")
        .update({ status: "ARRIVED", arrived_at: now })
        .eq("id", booking_id)
        .eq("status", booking.status)
        .eq("labor_id", user.id)
        .select("id")
        .single();
      if (transitionError) throw transitionError;

      return new Response(JSON.stringify({ success: true, status: "ARRIVED" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "start_work") {
      if (booking.status !== "ARRIVED") {
        return new Response(JSON.stringify({ error: "Worker must arrive before starting work" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (typeof otp !== "string" || !/^\d{4}$/.test(otp.trim())) {
        return new Response(JSON.stringify({ error: "Customer 4-digit start OTP is required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      if (booking.start_otp_locked_until && new Date(booking.start_otp_locked_until) > new Date()) {
        return new Response(JSON.stringify({ error: "Too many failed OTP attempts. Please try again later." }), {
          status: 429,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const cleanOtp = otp.trim();
      const digestInput = booking.start_otp_salt ? `${booking.start_otp_salt}:${cleanOtp}` : cleanOtp;
      const hashBuffer = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(digestInput));
      const submittedHash = Array.from(new Uint8Array(hashBuffer))
        .map((b) => b.toString(16).padStart(2, "0"))
        .join("");

      if (!timingSafeEqualHex(submittedHash, String(booking.start_otp_hash || "").toLowerCase())) {
        const nextAttempts = Number(booking.start_otp_attempts || 0) + 1;
        const lockedUntil = nextAttempts >= 5 ? new Date(Date.now() + 15 * 60 * 1000).toISOString() : null;
        await supabase
          .from("bookings")
          .update({
            start_otp_attempts: nextAttempts,
            ...(lockedUntil ? { start_otp_locked_until: lockedUntil } : {}),
          })
          .eq("id", booking_id)
          .eq("labor_id", user.id);

        return new Response(JSON.stringify({ error: "Invalid start OTP. Please verify with customer." }), {
          status: nextAttempts >= 5 ? 429 : 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { error: transitionError } = await supabase
        .from("bookings")
        .update({
          status: "IN_PROGRESS",
          work_started_at: now,
          start_otp_attempts: 0,
          start_otp_locked_until: null,
        })
        .eq("id", booking_id)
        .eq("status", booking.status)
        .eq("labor_id", user.id)
        .select("id")
        .single();
      if (transitionError) throw transitionError;

      return new Response(JSON.stringify({ success: true, status: "IN_PROGRESS" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "complete_work") {
      if (booking.status !== "IN_PROGRESS") {
        return new Response(JSON.stringify({ error: "Work must be IN_PROGRESS to complete" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const { error: transitionError } = await supabase
        .from("bookings")
        .update({ status: "WORK_DONE", work_completed_at: now })
        .eq("id", booking_id)
        .eq("status", booking.status)
        .eq("labor_id", user.id)
        .select("id")
        .single();
      if (transitionError) throw transitionError;

      return new Response(JSON.stringify({ success: true, status: "WORK_DONE" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ error: "Unknown action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    console.error("verify-job failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Could not update job verification state" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
