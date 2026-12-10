// CivilConnect Edge Function: admin-dispute-resolution
// Handles Authorized AAL2 Admin Quote Dispute Arbitration & Financial Adjustments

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

    const caller = createClient(supabaseUrl, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: allowed } = await caller.rpc("can_admin", { p_permission: "disputes.resolve" });
    if (allowed !== true) {
      return new Response(JSON.stringify({ error: "Forbidden" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const body = await req.json();
    const {
      dispute_id,
      final_labor_paise,
      final_material_paise,
      admin_resolution_note,
    } = body;

    if (
      typeof dispute_id !== "string" ||
      !UUID_RE.test(dispute_id) ||
      typeof admin_resolution_note !== "string" ||
      !admin_resolution_note.trim() ||
      admin_resolution_note.trim().length > 1000 ||
      !Number.isSafeInteger(final_labor_paise) ||
      final_labor_paise < 0 ||
      final_labor_paise > 100000000
    ) {
      return new Response(
        JSON.stringify({ error: "Valid dispute_id, non-negative integer final_labor_paise, and note are mandatory" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    if (
      final_material_paise !== undefined &&
      (!Number.isSafeInteger(final_material_paise) || final_material_paise < 0 || final_material_paise > 100000000)
    ) {
      return new Response(
        JSON.stringify({ error: "final_material_paise must be a non-negative integer" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    const { data: dispute, error: dErr } = await supabase
      .from("disputes")
      .select("*, booking:bookings(*, service:services(*)), quote:booking_quotes(*)")
      .eq("id", dispute_id)
      .single();

    if (dErr || !dispute) {
      return new Response(JSON.stringify({ error: "Dispute not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (dispute.status !== "open" || dispute.booking?.status !== "DISPUTED") {
      return new Response(JSON.stringify({ error: "Dispute is already resolved or booking is not disputed" }), {
        status: 409,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const booking = dispute.booking;
    const oldQuote = dispute.quote;
    const commPct = Number(booking.service.commission_percentage);
    const fixedFee = Number(booking.service.fixed_platform_fee_paise);
    const visiting = Number(oldQuote.visiting_charge_paise);
    const labor = Number(final_labor_paise);
    const material = final_material_paise !== undefined ? Number(final_material_paise) : Number(oldQuote.material_charge_paise);

    const commissionPaise = Math.round(((labor + visiting) * commPct) / 100);
    const totalCustomerPaise = labor + material + visiting + fixedFee;
    const netLaborPaise = labor + material + visiting - commissionPaise;

    const { error: qUpdErr } = await supabase
      .from("booking_quotes")
      .update({
        labor_charge_paise: labor,
        material_charge_paise: material,
        commission_paise: commissionPaise,
        total_customer_paise: totalCustomerPaise,
        net_labor_paise: netLaborPaise,
        status: "approved",
        customer_response_note: `Resolved by admin: ${admin_resolution_note.trim()}`,
        responded_at: new Date().toISOString(),
      })
      .eq("id", oldQuote.id)
      .select("id")
      .single();
    if (qUpdErr) throw qUpdErr;

    const { error: dUpdErr } = await supabase
      .from("disputes")
      .update({
        status: "resolved_by_admin",
        admin_resolution_note: admin_resolution_note.trim(),
        resolved_by: user.id,
        resolved_at: new Date().toISOString(),
      })
      .eq("id", dispute_id)
      .eq("status", "open")
      .select("id")
      .single();
    if (dUpdErr) throw dUpdErr;

    const { error: bUpdErr } = await supabase
      .from("bookings")
      .update({ status: "PAYMENT_PENDING" })
      .eq("id", booking.id)
      .eq("status", "DISPUTED")
      .select("id")
      .single();
    if (bUpdErr) throw bUpdErr;

    await supabase.from("audit_logs").insert({
      actor_id: user.id,
      action: "RESOLVE_DISPUTE",
      entity_type: "disputes",
      entity_id: dispute_id,
      old_data: { quote_total: oldQuote.total_customer_paise },
      new_data: {
        new_total: totalCustomerPaise,
        labor,
        material,
        note: admin_resolution_note.trim(),
      },
    });

    return new Response(
      JSON.stringify({
        success: true,
        dispute_id,
        booking_id: booking.id,
        total_customer_paise: totalCustomerPaise,
        status: "resolved_by_admin",
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  } catch (err) {
    console.error("admin-dispute-resolution failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Dispute resolution failed" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
