// CivilHand Edge Function: dispatch-booking
// Handles customer booking creation, start-OTP generation, and nearby tradesperson matching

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
    const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const supabase = createClient(supabaseUrl, supabaseKey);

    // Verify authenticated caller
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) throw new Error("Missing authorization header");
    const { data: { user }, error: authErr } = await supabase.auth.getUser(authHeader.replace("Bearer ", ""));
    if (authErr || !user) throw new Error("Unauthorized");
    const {data:account}=await supabase.from("profiles").select("role,is_active").eq("id",user.id).single();
    if (!account?.is_active || !["customer"].includes(account.role)) return new Response("Forbidden",{status:403});
    if (account.role==="worker" && (await supabase.rpc("worker_eligible",{p_id:user.id})).data!==true) return new Response("Worker restricted",{status:403});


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
      dispatch_mode = "auto", // 'auto' or 'manual'
      selected_labor_id = null,
    } = body;

    if (!service_id || !latitude || !longitude || !problem_description) {
      return new Response(JSON.stringify({ error: "Missing required fields" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // Server-authoritative maintenance & minimum advance booking validation
    const { data: cfgRows } = await supabase
      .from("app_config")
      .select("key, value")
      .in("key", ["min_advance_booking_minutes", "maintenance_mode"]);
    const cfg = Object.fromEntries((cfgRows || []).map((r: any) => [r.key, r.value]));
    if (cfg.maintenance_mode?.enabled === true) {
      return new Response(
        JSON.stringify({ error: cfg.maintenance_mode?.message || "Platform under scheduled maintenance" }),
        { status: 503, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    let resolvedScheduledAt = new Date().toISOString();
    if (!is_asap && scheduled_at) {
      const requestedTime = new Date(scheduled_at).getTime();
      const minMinutes = Number(cfg.min_advance_booking_minutes?.value ?? 30);
      const minAllowedTime = Date.now() + minMinutes * 60 * 1000;
      if (!Number.isFinite(requestedTime) || requestedTime < minAllowedTime) {
        return new Response(
          JSON.stringify({ error: `Scheduled bookings must be at least ${minMinutes} minutes in advance.` }),
          { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
      resolvedScheduledAt = new Date(requestedTime).toISOString();
    }

    const {data:item}=await supabase.from("services").select("id,service_categories!inner(is_active)").eq("id",service_id).eq("is_active",true).eq("service_categories.is_active",true).single();
    if(!item) return new Response("Service unavailable",{status:409});
    if(selected_labor_id){
      const {data:nearby,error}=await supabase.rpc("find_nearby_eligible_pros",{p_latitude:latitude,p_longitude:longitude,p_service_id:service_id,p_max_distance_meters:20000,p_limit:15});
      if(error || !nearby?.some((pro:any)=>pro.labor_id===selected_labor_id))return new Response("Worker unavailable",{status:409});
    }

    // 1. Generate secure 4-digit start OTP
    const rawOtp = (1000 + crypto.getRandomValues(new Uint32Array(1))[0] % 9000).toString();
    // Compute SHA-256 hash using Web Crypto API (native standard library)
    const msgBuffer = new TextEncoder().encode(rawOtp);
    const hashBuffer = await crypto.subtle.digest("SHA-256", msgBuffer);
    const hashArray = Array.from(new Uint8Array(hashBuffer));
    const otpHash = hashArray.map((b) => b.toString(16).padStart(2, "0")).join("");

    // Unique human-readable booking code: e.g. CH-2026-XXXXX
    const bookingCode = `CH-${Date.now().toString(36).toUpperCase()}-${Math.floor(100 + Math.random() * 900)}`;

    // 2. Insert booking in requested state
    const pointWkt = `POINT(${longitude} ${latitude})`;
    const { data: booking, error: bookErr } = await supabase
      .from("bookings")
      .insert({
        booking_code: bookingCode,
        customer_id: user.id,
        service_id,
        service_location: pointWkt,
        address_snapshot,
        address_landmark,
        problem_description,
        problem_photos,
        start_otp_hash: otpHash,
        dispatch_mode,
        is_asap: Boolean(is_asap),
        status: "REQUESTED",
        scheduled_at: resolvedScheduledAt,
        labor_id: selected_labor_id,
      })
      .select()
      .single();

    if (bookErr) throw bookErr;

    // 3. Match nearby professionals if auto dispatch
    let eligiblePros = [];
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
        // Assign to top Bayesian-ranked pro
        const topPro = pros[0];
        await supabase
          .from("bookings")
          .update({
            labor_id: topPro.labor_id,
            dispatched_at: new Date().toISOString(),
          })
          .eq("id", booking.id);
      }
    }

    return new Response(
      JSON.stringify({
        success: true,
        booking_id: booking.id,
        booking_code: bookingCode,
        start_otp: rawOtp, // Returned to customer to display securely
        assigned_pro: selected_labor_id || (eligiblePros[0]?.labor_id ?? null),
        nearby_pros_count: eligiblePros.length,
      }),
      { status: 201, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
