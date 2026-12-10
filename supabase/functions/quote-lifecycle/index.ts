// CivilConnect Edge Function: quote-lifecycle
// Handles server-calculated itemized quotes, customer approval, and dispute loop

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
    if (accErr || !account?.is_active || !["worker", "customer"].includes(account.role)) {
      return new Response(JSON.stringify({ error: "Forbidden" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    if (account.role === "worker" && (await supabase.rpc("worker_eligible", { p_id: user.id })).data !== true) {
      return new Response(JSON.stringify({ error: "Worker restricted" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const body = await req.json();
    const { action, booking_id } = body;

    if (typeof booking_id !== "string" || !UUID_RE.test(booking_id)) {
      return new Response(JSON.stringify({ error: "Valid booking_id required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: booking, error: bErr } = await supabase
      .from("bookings")
      .select("*, service:services(*)")
      .eq("id", booking_id)
      .single();

    if (bErr || !booking) {
      return new Response(JSON.stringify({ error: "Booking not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "submit_quote") {
      if (account.role !== "worker" || booking.labor_id !== user.id) {
        return new Response(JSON.stringify({ error: "Forbidden" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (booking.status !== "WORK_DONE" && booking.status !== "DISPUTED") {
        return new Response(JSON.stringify({ error: "Work must be finished before submitting quote" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const {
        labor_charge_paise,
        material_charge_paise = 0,
        visiting_charge_paise = 0,
        explanation_note,
        before_photos = [],
        after_photos = [],
        material_receipt_photos = [],
      } = body;

      const MAX_CHARGE = 100000000;
      if (
        ![labor_charge_paise, material_charge_paise, visiting_charge_paise].every(
          (v) => Number.isSafeInteger(v) && v >= 0 && v <= MAX_CHARGE,
        ) ||
        labor_charge_paise <= 0
      ) {
        return new Response(JSON.stringify({ error: "Valid non-negative charge values required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const commPct = Number(booking.service.commission_percentage);
      const fixedFee = Number(booking.service.fixed_platform_fee_paise);
      const commissionBasis = labor_charge_paise + visiting_charge_paise;
      const commissionPaise = Math.round((commissionBasis * commPct) / 100);
      const taxPaise = 0;
      const totalCustomerPaise = labor_charge_paise + material_charge_paise + visiting_charge_paise + fixedFee + taxPaise;
      const netLaborPaise = labor_charge_paise + material_charge_paise + visiting_charge_paise - commissionPaise;

      const { data: latest } = await supabase
        .from("booking_quotes")
        .select("version")
        .eq("booking_id", booking_id)
        .order("version", { ascending: false })
        .limit(1)
        .maybeSingle();

      const version = Number(latest?.version || 0) + 1;

      const { data: quote, error: qErr } = await supabase
        .from("booking_quotes")
        .insert({
          booking_id,
          labor_id: user.id,
          version,
          labor_charge_paise,
          material_charge_paise,
          visiting_charge_paise,
          fixed_platform_fee_paise: fixedFee,
          commission_paise: commissionPaise,
          tax_paise: taxPaise,
          total_customer_paise: totalCustomerPaise,
          net_labor_paise: netLaborPaise,
          explanation_note: typeof explanation_note === "string" ? explanation_note.trim().slice(0, 2000) : null,
          before_photos: sanitizeMediaUrls(before_photos),
          after_photos: sanitizeMediaUrls(after_photos),
          material_receipt_photos: sanitizeMediaUrls(material_receipt_photos),
          status: "pending",
        })
        .select()
        .single();
      if (qErr) throw qErr;

      const { error: updErr } = await supabase
        .from("bookings")
        .update({ status: "AMOUNT_PENDING_APPROVAL" })
        .eq("id", booking_id)
        .in("status", ["WORK_DONE", "DISPUTED"]);
      if (updErr) throw updErr;

      return new Response(JSON.stringify({ success: true, quote }), {
        status: 201,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "approve_quote") {
      if (account.role !== "customer" || booking.customer_id !== user.id) {
        return new Response(JSON.stringify({ error: "Forbidden" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (booking.status !== "AMOUNT_PENDING_APPROVAL") {
        return new Response(JSON.stringify({ error: "Booking quote is not pending approval" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { quote_id } = body;
      if (typeof quote_id !== "string" || !UUID_RE.test(quote_id)) {
        return new Response(JSON.stringify({ error: "Valid quote_id required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { error: qUpdErr } = await supabase
        .from("booking_quotes")
        .update({ status: "approved", responded_at: new Date().toISOString() })
        .eq("id", quote_id)
        .eq("booking_id", booking_id)
        .eq("status", "pending")
        .select("id")
        .single();
      if (qUpdErr) {
        return new Response(JSON.stringify({ error: "Quote not pending or not found" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { error: bUpdErr } = await supabase
        .from("bookings")
        .update({ status: "PAYMENT_PENDING" })
        .eq("id", booking_id)
        .eq("status", "AMOUNT_PENDING_APPROVAL")
        .select("id")
        .single();
      if (bUpdErr) throw bUpdErr;

      return new Response(JSON.stringify({ success: true, status: "PAYMENT_PENDING" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "dispute_quote") {
      if (account.role !== "customer" || booking.customer_id !== user.id) {
        return new Response(JSON.stringify({ error: "Forbidden" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (booking.status !== "AMOUNT_PENDING_APPROVAL") {
        return new Response(JSON.stringify({ error: "Booking quote is not pending approval" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { quote_id, reason, counter_amount_paise = null } = body;
      if (
        typeof quote_id !== "string" ||
        !UUID_RE.test(quote_id) ||
        typeof reason !== "string" ||
        reason.trim().length === 0 ||
        reason.trim().length > 1000
      ) {
        return new Response(JSON.stringify({ error: "Valid quote_id and dispute reason are required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      if (
        counter_amount_paise !== null &&
        (!Number.isSafeInteger(counter_amount_paise) || counter_amount_paise < 0 || counter_amount_paise > 100000000)
      ) {
        return new Response(JSON.stringify({ error: "Invalid proposed counter amount" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { error: disputeError } = await supabase
        .from("booking_quotes")
        .update({ status: "disputed", customer_response_note: reason.trim(), responded_at: new Date().toISOString() })
        .eq("id", quote_id)
        .eq("booking_id", booking_id)
        .eq("status", "pending")
        .select("id")
        .single();
      if (disputeError) {
        return new Response(JSON.stringify({ error: "Quote not pending or not found" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { error: dInsErr } = await supabase.from("disputes").insert({
        booking_id,
        quote_id,
        raised_by: user.id,
        reason: reason.trim(),
        proposed_counter_amount_paise: counter_amount_paise,
        status: "open",
      });
      if (dInsErr) throw dInsErr;

      const { error: bUpdErr } = await supabase
        .from("bookings")
        .update({ status: "DISPUTED" })
        .eq("id", booking_id)
        .eq("status", "AMOUNT_PENDING_APPROVAL")
        .select("id")
        .single();
      if (bUpdErr) throw bUpdErr;

      return new Response(JSON.stringify({ success: true, status: "DISPUTED" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ error: "Invalid action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    console.error("quote-lifecycle failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Quote operation failed" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
