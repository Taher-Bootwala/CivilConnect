// CivilConnect Edge Function: dispatch-booking
// Handles validated customer booking creation, salted start-OTP generation, and nearby worker matching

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

function sanitizeMediaUrls(input: unknown): string[] {
  if (!Array.isArray(input)) return [];
  return input
    .filter((u): u is string => typeof u === "string" && u.length <= 512)
    .filter((u) => u.startsWith("https://") || u.startsWith("booking-media/"))
    .slice(0, 10);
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
    if (accErr || !account?.is_active || account.role !== "customer") {
      return new Response(JSON.stringify({ error: "Forbidden" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: rateOk } = await supabase.rpc("consume_rate_limit", {
      p_bucket_key: `dispatch:${user.id}`,
      p_max_requests: 15,
      p_window_seconds: 3600,
      p_lockout_seconds: 600,
    });
    if (rateOk?.allowed === false) {
      return new Response(JSON.stringify({ error: "Too many booking requests. Please try again shortly." }), {
        status: 429,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const body = await req.json();
    const {
      service_id,
      latitude,
      longitude,
      address_snapshot,
      address_landmark,
      problem_description,
      problem_photos = [],
      scheduled_at,
      is_asap = true,
      dispatch_mode = "auto",
      selected_labor_id = null,
    } = body;

    if (
      typeof service_id !== "string" ||
      !UUID_RE.test(service_id) ||
      typeof latitude !== "number" ||
      !Number.isFinite(latitude) ||
      latitude < -90 ||
      latitude > 90 ||
      typeof longitude !== "number" ||
      !Number.isFinite(longitude) ||
      longitude < -180 ||
      longitude > 180 ||
      typeof problem_description !== "string" ||
      problem_description.trim().length === 0 ||
      problem_description.trim().length > 2000 ||
      typeof address_snapshot !== "string" ||
      address_snapshot.trim().length === 0 ||
      address_snapshot.trim().length > 500
    ) {
      return new Response(JSON.stringify({ error: "Invalid or missing booking details" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (!["auto", "manual"].includes(dispatch_mode)) {
      return new Response(JSON.stringify({ error: "Invalid dispatch_mode" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    if (selected_labor_id !== null && (typeof selected_labor_id !== "string" || !UUID_RE.test(selected_labor_id))) {
      return new Response(JSON.stringify({ error: "Invalid selected_labor_id" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: cfgRows } = await supabase
      .from("app_config")
      .select("key, value")
      .in("key", ["min_advance_booking_minutes", "maintenance_mode"]);
    const cfg = Object.fromEntries((cfgRows || []).map((r: any) => [r.key, r.value]));
    if (cfg.maintenance_mode?.enabled === true) {
      return new Response(
        JSON.stringify({ error: "Platform under scheduled maintenance" }),
        { status: 503, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    let resolvedScheduledAt = new Date().toISOString();
    if (!is_asap) {
      if (!scheduled_at) {
        return new Response(JSON.stringify({ error: "scheduled_at is required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const requestedTime = new Date(scheduled_at).getTime();
      const minMinutes = Number(cfg.min_advance_booking_minutes?.value ?? 30);
      const minAllowedTime = Date.now() + minMinutes * 60 * 1000;
      if (!Number.isFinite(requestedTime) || requestedTime < minAllowedTime) {
        return new Response(
          JSON.stringify({ error: `Scheduled bookings must be at least ${minMinutes} minutes in advance.` }),
          { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } },
        );
      }
      resolvedScheduledAt = new Date(requestedTime).toISOString();
    }

    const { data: item } = await supabase
      .from("services")
      .select("id, service_categories!inner(is_active)")
      .eq("id", service_id)
      .eq("is_active", true)
      .eq("service_categories.is_active", true)
      .single();
    if (!item) {
      return new Response(JSON.stringify({ error: "Service unavailable" }), {
        status: 409,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (selected_labor_id) {
      const { data: nearby, error } = await supabase.rpc("find_nearby_eligible_pros", {
        p_latitude: latitude,
        p_longitude: longitude,
        p_service_id: service_id,
        p_max_distance_meters: 20000,
        p_limit: 15,
      });
      if (error || !nearby?.some((pro: any) => pro.labor_id === selected_labor_id)) {
        return new Response(JSON.stringify({ error: "Worker unavailable" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
    }

    // Generate cryptographically random 4-digit start OTP + per-booking 128-bit salt
    const rawOtp = (1000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 9000)).toString();
    const saltBytes = crypto.getRandomValues(new Uint8Array(16));
    const otpSalt = Array.from(saltBytes).map((b) => b.toString(16).padStart(2, "0")).join("");
    const hashBuffer = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`${otpSalt}:${rawOtp}`));
    const otpHash = Array.from(new Uint8Array(hashBuffer))
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("");

    const randomCode = (crypto.getRandomValues(new Uint32Array(1))[0] % 900 + 100).toString();
    const bookingCode = `CH-${Date.now().toString(36).toUpperCase()}-${randomCode}`;
    const pointWkt = `POINT(${longitude} ${latitude})`;

    const { data: booking, error: bookErr } = await supabase
      .from("bookings")
      .insert({
        booking_code: bookingCode,
        customer_id: user.id,
        service_id,
        service_location: pointWkt,
        address_snapshot: address_snapshot.trim(),
        address_landmark: typeof address_landmark === "string" ? address_landmark.trim().slice(0, 250) : null,
        problem_description: problem_description.trim(),
        problem_photos: sanitizeMediaUrls(problem_photos),
        start_otp_hash: otpHash,
        start_otp_salt: otpSalt,
        dispatch_mode,
        is_asap: Boolean(is_asap),
        status: "REQUESTED",
        scheduled_at: resolvedScheduledAt,
        labor_id: selected_labor_id,
      })
      .select()
      .single();

    if (bookErr) throw bookErr;

    let eligiblePros: any[] = [];
    if (dispatch_mode === "auto" && !selected_labor_id) {
      const { data: pros, error: proErr } = await supabase.rpc("find_nearby_eligible_pros", {
        p_latitude: latitude,
        p_longitude: longitude,
        p_service_id: service_id,
        p_max_distance_meters: 15000,
        p_limit: 10,
      });

      if (!proErr && pros && pros.length > 0) {
        eligiblePros = pros;
        const topPro = pros[0];
        const { error: assignErr } = await supabase
          .from("bookings")
          .update({
            labor_id: topPro.labor_id,
            dispatched_at: new Date().toISOString(),
          })
          .eq("id", booking.id);
        if (assignErr) throw assignErr;
      }
    }

    return new Response(
      JSON.stringify({
        success: true,
        booking_id: booking.id,
        booking_code: bookingCode,
        start_otp: rawOtp,
        assigned_pro: selected_labor_id || (eligiblePros[0]?.labor_id ?? null),
        nearby_pros_count: eligiblePros.length,
      }),
      { status: 201, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  } catch (err) {
    console.error("dispatch-booking failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Could not dispatch booking" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
