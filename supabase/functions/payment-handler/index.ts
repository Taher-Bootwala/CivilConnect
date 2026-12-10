// CivilConnect Edge Function: payment-handler
// Handles Razorpay Orders, Payment Links, Webhooks & Cash Collection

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
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-razorpay-signature",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
  if (origin && allowed.includes(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
  }
  return headers;
}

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

async function hmacSha256Hex(secret: string, payload: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(payload));
  return Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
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
    const rzpKeyId = Deno.env.get("RAZORPAY_KEY_ID");
    const rzpKeySecret = Deno.env.get("RAZORPAY_KEY_SECRET");
    const supabase = createClient(supabaseUrl, supabaseKey);

    // 1. Incoming Razorpay Webhook (authenticated strictly via HMAC-SHA256 over raw body)
    const rzpSignature = req.headers.get("x-razorpay-signature");
    if (rzpSignature) {
      const webhookKey = Deno.env.get("RAZORPAY_WEBHOOK_SECRET");
      if (!webhookKey) {
        return new Response(JSON.stringify({ error: "Webhook unavailable" }), {
          status: 503,
          headers: { "Content-Type": "application/json" },
        });
      }

      const rawBody = await req.text();
      if (!rawBody || rawBody.length > 262144) {
        return new Response(JSON.stringify({ error: "Invalid webhook payload" }), {
          status: 400,
          headers: { "Content-Type": "application/json" },
        });
      }

      const expectedSignature = await hmacSha256Hex(webhookKey, rawBody);
      if (!timingSafeEqualStr(expectedSignature, rzpSignature.trim().toLowerCase())) {
        return new Response(JSON.stringify({ error: "Invalid webhook signature" }), {
          status: 400,
          headers: { "Content-Type": "application/json" },
        });
      }

      let event: any;
      try {
        event = JSON.parse(rawBody);
      } catch {
        return new Response(JSON.stringify({ error: "Malformed webhook JSON" }), {
          status: 400,
          headers: { "Content-Type": "application/json" },
        });
      }

      if (event.event === "payment_link.paid") {
        const link = event.payload?.payment_link?.entity;
        const payment = event.payload?.payment?.entity;
        if (
          !link ||
          !payment ||
          link.currency !== "INR" ||
          payment.currency !== "INR" ||
          payment.status !== "captured" ||
          !Number.isSafeInteger(payment.amount) ||
          link.amount_paid !== payment.amount
        ) {
          return new Response(JSON.stringify({ error: "Invalid payment link event" }), {
            status: 400,
            headers: { "Content-Type": "application/json" },
          });
        }

        if (typeof link.reference_id === "string" && link.reference_id.startsWith("CC-")) {
          const { error } = await supabase.rpc("capture_dues_payment", {
            ref: link.reference_id,
            link_id: link.id,
            payment: payment.id,
            amount: payment.amount,
          });
          if (error) {
            return new Response(JSON.stringify({ error: "Settlement validation failed" }), {
              status: 400,
              headers: { "Content-Type": "application/json" },
            });
          }
        } else if (typeof link.reference_id === "string" && link.reference_id.startsWith("BK-")) {
          const { data: existingByPay } = await supabase
            .from("payments")
            .select("id")
            .eq("razorpay_payment_id", payment.id)
            .maybeSingle();
          if (existingByPay) {
            return new Response(JSON.stringify({ status: "already_processed" }), { status: 200 });
          }

          const { error } = await supabase.rpc("capture_booking_payment", {
            booking: null,
            worker: null,
            gateway_order: link.id,
            gateway_payment: payment.id,
            amount: payment.amount,
          });
          if (error) {
            return new Response(JSON.stringify({ error: "Booking payment validation failed" }), {
              status: 400,
              headers: { "Content-Type": "application/json" },
            });
          }
        }
      }

      if (event.event === "payment.captured" || event.event === "order.paid") {
        const payment = event.payload?.payment?.entity;
        const orderId = payment?.order_id;
        const paymentId = payment?.id;
        const amountPaise = payment?.amount;

        if (
          !payment ||
          payment.currency !== "INR" ||
          payment.status !== "captured" ||
          !orderId ||
          !paymentId ||
          !Number.isSafeInteger(amountPaise)
        ) {
          return new Response(JSON.stringify({ error: "Invalid capture event" }), {
            status: 400,
            headers: { "Content-Type": "application/json" },
          });
        }

        // Idempotency across payment.captured / order.paid / payment_link.paid
        const { data: existingPayment } = await supabase
          .from("payments")
          .select("id")
          .eq("razorpay_payment_id", paymentId)
          .maybeSingle();
        if (existingPayment) {
          return new Response(JSON.stringify({ status: "already_processed" }), { status: 200 });
        }

        const refHint = typeof payment.notes?.reference_id === "string" ? payment.notes.reference_id : null;
        const { data: known, error: lookup } = await supabase
          .from("payments")
          .select("id, razorpay_order_id")
          .or(refHint ? `razorpay_order_id.eq.${orderId},metadata->>reference_id.eq.${refHint}` : `razorpay_order_id.eq.${orderId}`)
          .maybeSingle();
        if (lookup) throw lookup;
        if (!known) return new Response(JSON.stringify({ status: "ignored" }), { status: 200 });

        const { error } = await supabase.rpc("capture_booking_payment", {
          booking: null,
          worker: null,
          gateway_order: known.razorpay_order_id || orderId,
          gateway_payment: paymentId,
          amount: amountPaise,
        });
        if (error) {
          return new Response(JSON.stringify({ error: "Payment validation failed" }), {
            status: 400,
            headers: { "Content-Type": "application/json" },
          });
        }
      }

      return new Response(JSON.stringify({ status: "processed" }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    // 2. Client API Actions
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

    if (action === "settle_dues") {
      if (account.role !== "worker" || !rzpKeyId || !rzpKeySecret) {
        return new Response(JSON.stringify({ error: "Settlement unavailable" }), {
          status: 503,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const { data: s, error } = await supabase.rpc("begin_dues_payment", { worker: user.id });
      if (error || !s) {
        return new Response(JSON.stringify({ error: "No settleable dues found" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (s.checkout_url) {
        return new Response(JSON.stringify({ url: s.checkout_url }), {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const endpoint = "https://api.razorpay.com/v1/payment_links";
      const headers = {
        Authorization: "Basic " + btoa(`${rzpKeyId}:${rzpKeySecret}`),
        "Content-Type": "application/json",
      };
      const response = await fetch(endpoint, {
        method: "POST",
        headers,
        signal: AbortSignal.timeout(10000),
        body: JSON.stringify({
          reference_id: s.settlement_ref,
          amount: s.amount_paise,
          currency: "INR",
          accept_partial: false,
          description: "CivilConnect platform dues",
        }),
      });
      let link: any;
      if (response.ok) {
        link = await response.json();
      } else {
        const previous = await fetch(`${endpoint}?reference_id=${encodeURIComponent(s.settlement_ref)}`, {
          headers,
          signal: AbortSignal.timeout(10000),
        });
        if (!previous.ok) throw Error("Gateway unavailable");
        link = (await previous.json()).payment_links?.find((l: any) => l.reference_id === s.settlement_ref);
      }
      if (!link?.id || !link.short_url || link.amount !== s.amount_paise || link.currency !== "INR") {
        throw Error("Gateway link unavailable");
      }
      const saved = await supabase
        .from("cash_settlements")
        .update({ provider_link_id: link.id, checkout_url: link.short_url })
        .eq("id", s.id)
        .select("id")
        .single();
      if (saved.error) throw saved.error;
      return new Response(JSON.stringify({ url: link.short_url }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (typeof booking_id !== "string" || !UUID_RE.test(booking_id)) {
      return new Response(JSON.stringify({ error: "Valid booking_id required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "create_razorpay_order") {
      if (account.role !== "customer" || !rzpKeyId || !rzpKeySecret) {
        return new Response(JSON.stringify({ error: "Gateway unavailable" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const { data: booking } = await supabase
        .from("bookings")
        .select("*, quotes:booking_quotes(*)")
        .eq("id", booking_id)
        .single();

      if (!booking || booking.customer_id !== user.id || booking.status !== "PAYMENT_PENDING") {
        return new Response(JSON.stringify({ error: "Booking not awaiting payment" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const approvedQuote = booking.quotes?.find((q: any) => q.status === "approved");
      if (!approvedQuote) {
        return new Response(JSON.stringify({ error: "No approved quote found" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const amountPaise = approvedQuote.total_customer_paise;
      const orderRes = await fetch("https://api.razorpay.com/v1/orders", {
        method: "POST",
        signal: AbortSignal.timeout(10000),
        headers: {
          "Content-Type": "application/json",
          Authorization: "Basic " + btoa(`${rzpKeyId}:${rzpKeySecret}`),
        },
        body: JSON.stringify({
          amount: amountPaise,
          currency: "INR",
          receipt: booking.booking_code,
        }),
      });
      if (!orderRes.ok) throw Error("Gateway declined order");
      const { id: orderId } = await orderRes.json();
      const { error: pErr } = await supabase
        .from("payments")
        .insert({
          booking_id,
          quote_id: approvedQuote.id,
          amount_paise: amountPaise,
          payment_method: "online_razorpay",
          razorpay_order_id: orderId,
          payment_status: "pending",
        })
        .select()
        .single();
      if (pErr) throw pErr;

      return new Response(
        JSON.stringify({
          success: true,
          order_id: orderId,
          amount_paise: amountPaise,
          key_id: rzpKeyId,
          booking_code: booking.booking_code,
        }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    if (action === "verify_online_payment") {
      if (account.role !== "customer") {
        return new Response(JSON.stringify({ error: "Forbidden" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const { razorpay_order_id, razorpay_payment_id, razorpay_signature } = body;
      if (
        typeof razorpay_order_id !== "string" ||
        typeof razorpay_payment_id !== "string" ||
        typeof razorpay_signature !== "string" ||
        !razorpay_order_id ||
        !razorpay_payment_id ||
        !razorpay_signature ||
        !rzpKeySecret
      ) {
        return new Response(JSON.stringify({ error: "Missing payment verification fields" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const expectedSig = await hmacSha256Hex(rzpKeySecret, `${razorpay_order_id}|${razorpay_payment_id}`);
      if (!timingSafeEqualStr(expectedSig, razorpay_signature.trim().toLowerCase())) {
        return new Response(JSON.stringify({ error: "Invalid payment signature" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { data: paymentRow, error: payErr } = await supabase
        .from("payments")
        .select("id, booking_id, amount_paise, booking:bookings!inner(customer_id)")
        .eq("razorpay_order_id", razorpay_order_id)
        .single();
      if (payErr || !paymentRow || (paymentRow as any).booking.customer_id !== user.id || paymentRow.booking_id !== booking_id) {
        return new Response(JSON.stringify({ error: "Payment order not found" }), {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { error } = await supabase.rpc("capture_booking_payment", {
        booking: paymentRow.booking_id,
        worker: null,
        gateway_order: razorpay_order_id,
        gateway_payment: razorpay_payment_id,
        amount: paymentRow.amount_paise,
      });
      if (error) throw error;
      return new Response(JSON.stringify({ success: true, status: "PAID" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "create_online_payment_link") {
      if (account.role !== "customer" || !rzpKeyId || !rzpKeySecret) {
        return new Response(JSON.stringify({ error: "Online gateway unavailable" }), {
          status: 503,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const { data: booking } = await supabase
        .from("bookings")
        .select("*, quotes:booking_quotes(*)")
        .eq("id", booking_id)
        .single();
      if (!booking || booking.customer_id !== user.id || booking.status !== "PAYMENT_PENDING") {
        return new Response(JSON.stringify({ error: "Booking is not awaiting payment" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const approvedQuote = booking.quotes?.find((q: any) => q.status === "approved");
      if (!approvedQuote) {
        return new Response(JSON.stringify({ error: "No approved quote found" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      // Reuse active pending payment link if already created for this quote amount
      const { data: existingPending } = await supabase
        .from("payments")
        .select("razorpay_order_id, metadata")
        .eq("booking_id", booking_id)
        .eq("quote_id", approvedQuote.id)
        .eq("payment_status", "pending")
        .eq("amount_paise", approvedQuote.total_customer_paise)
        .maybeSingle();

      if (existingPending?.metadata?.short_url) {
        return new Response(
          JSON.stringify({
            success: true,
            url: existingPending.metadata.short_url,
            link_id: existingPending.razorpay_order_id,
          }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } },
        );
      }

      const ref = `BK-${booking.id.slice(0, 8)}-${approvedQuote.version}`;
      const rzpRes = await fetch("https://api.razorpay.com/v1/payment_links", {
        method: "POST",
        signal: AbortSignal.timeout(10000),
        headers: {
          "Content-Type": "application/json",
          Authorization: "Basic " + btoa(`${rzpKeyId}:${rzpKeySecret}`),
        },
        body: JSON.stringify({
          reference_id: ref,
          amount: approvedQuote.total_customer_paise,
          currency: "INR",
          accept_partial: false,
          notes: { reference_id: ref, booking_id },
          description: `CivilConnect Booking ${booking.booking_code}`,
        }),
      });
      if (!rzpRes.ok) throw Error("Gateway declined payment link");
      const link = await rzpRes.json();
      if (!link?.id || !link.short_url) throw Error("Gateway returned invalid payment link");

      const { error: insErr } = await supabase.from("payments").insert({
        booking_id,
        quote_id: approvedQuote.id,
        amount_paise: approvedQuote.total_customer_paise,
        payment_method: "online_razorpay",
        razorpay_order_id: link.id,
        payment_status: "pending",
        metadata: { reference_id: ref, short_url: link.short_url },
      });
      if (insErr) throw insErr;

      return new Response(JSON.stringify({ success: true, url: link.short_url, link_id: link.id }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "confirm_cash_payment") {
      if (account.role !== "worker") {
        return new Response(JSON.stringify({ error: "Forbidden" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const { error } = await supabase.rpc("capture_booking_payment", {
        booking: booking_id,
        worker: user.id,
        gateway_order: null,
        gateway_payment: null,
        amount: null,
      });
      if (error) {
        return new Response(JSON.stringify({ error: "Could not confirm cash payment" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      return new Response(JSON.stringify({ success: true, status: "CLOSED" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ error: "Invalid action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    console.error("payment-handler failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Payment operation could not be completed" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
