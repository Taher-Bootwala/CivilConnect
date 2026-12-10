// CivilConnect Edge Function: respond-booking
// Handles worker acceptance or rejection with concurrency locking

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

    const { booking_id, action } = await req.json();
    if (typeof booking_id !== "string" || !UUID_RE.test(booking_id) || !["accept", "reject"].includes(action)) {
      return new Response(JSON.stringify({ error: "Valid booking_id and action required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: worker, error: workerErr } = await supabase
      .from("labor_profiles")
      .select("is_occupied, is_cash_locked, kyc_status")
      .eq("id", user.id)
      .single();

    if (workerErr || !worker || worker.kyc_status !== "verified") {
      return new Response(JSON.stringify({ error: "Worker KYC is not verified" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    if (worker.is_cash_locked && action === "accept") {
      return new Response(JSON.stringify({ error: "Cash limit exceeded; settle platform dues to accept jobs" }), {
        status: 409,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    if (worker.is_occupied && action === "accept") {
      return new Response(JSON.stringify({ error: "Worker already has an active in-progress job" }), {
        status: 409,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: booking, error: bErr } = await supabase
      .from("bookings")
      .select("id, status, labor_id")
      .eq("id", booking_id)
      .single();

    if (bErr || !booking) {
      return new Response(JSON.stringify({ error: "Booking not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (booking.labor_id !== user.id || booking.status !== "REQUESTED") {
      return new Response(JSON.stringify({ error: "Booking is no longer available" }), {
        status: 409,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "accept") {
      const { error: updateErr } = await supabase
        .from("bookings")
        .update({
          labor_id: user.id,
          status: "ACCEPTED",
          accepted_at: new Date().toISOString(),
        })
        .eq("id", booking_id)
        .eq("labor_id", user.id)
        .eq("status", "REQUESTED")
        .select("id")
        .single();

      if (updateErr) throw updateErr;

      return new Response(JSON.stringify({ success: true, status: "ACCEPTED" }), {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { error: rejected } = await supabase
      .from("bookings")
      .update({
        labor_id: null,
        dispatched_at: null,
      })
      .eq("id", booking_id)
      .eq("labor_id", user.id)
      .eq("status", "REQUESTED")
      .select("id")
      .single();
    if (rejected) throw rejected;

    return new Response(JSON.stringify({ success: true, status: "REJECTED_AND_REQUEUED" }), {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    console.error("respond-booking failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Could not process booking response" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
