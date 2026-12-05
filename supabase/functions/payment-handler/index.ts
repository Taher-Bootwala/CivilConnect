// CivilHand Edge Function: payment-handler
// Handles Razorpay Orders, Webhooks, Cash Collection & Double-Entry Ledger Posting

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.38.4";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-razorpay-signature",
};

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const rzpKeyId = Deno.env.get("RAZORPAY_KEY_ID");
    const rzpKeySecret = Deno.env.get("RAZORPAY_KEY_SECRET");
    const supabase = createClient(supabaseUrl, supabaseKey);

    // 1. Check for incoming Razorpay Webhook
    const rzpSignature = req.headers.get("x-razorpay-signature");
    if (rzpSignature) {
      const webhookKey=Deno.env.get("RAZORPAY_WEBHOOK_SECRET");
      if(!webhookKey) throw Error("Webhook unavailable");
      const rawBody = await req.text();
      // Verify HMAC-SHA256 signature using native Web Crypto API
      const enc = new TextEncoder();
      const key = await crypto.subtle.importKey(
        "raw",
        enc.encode(webhookKey),
        { name: "HMAC", hash: "SHA-256" },
        false,
        ["sign"]
      );
      const signatureBuffer = await crypto.subtle.sign("HMAC", key, enc.encode(rawBody));
      const expectedSignature = Array.from(new Uint8Array(signatureBuffer))
        .map((b) => b.toString(16).padStart(2, "0"))
        .join("");

      if (expectedSignature !== rzpSignature) {
        return new Response(JSON.stringify({ error: "Invalid webhook signature" }), { status: 400 });
      }

      const event = JSON.parse(rawBody);
      if(event.event==="payment_link.paid"){
        const link=event.payload.payment_link.entity;
        const payment=event.payload.payment.entity;
        if(link.reference_id?.startsWith("CC-")){
          if(link.currency!=="INR" || payment.currency!=="INR" || payment.status!=="captured" || link.amount_paid!==payment.amount)throw Error("Invalid settlement");
          const {error}=await supabase.rpc("capture_dues_payment",{ref:link.reference_id,link_id:link.id,payment:payment.id,amount:payment.amount});
          if(error)throw error;
        }
      }
      if (event.event === "payment.captured" || event.event === "order.paid") {
        const orderId = event.payload.payment.entity.order_id;
        const paymentId = event.payload.payment.entity.id;
        const amountPaise = event.payload.payment.entity.amount;

        if(event.payload.payment.entity.currency!=="INR")throw Error("Unexpected currency");
        const {data:known,error:lookup}=await supabase.from("payments").select("id").eq("razorpay_order_id",orderId).maybeSingle();
        if(lookup)throw lookup;
        if(!known)return new Response("Unrelated order",{status:200});
        const {error}=await supabase.rpc("capture_booking_payment",{booking:null,worker:null,gateway_order:orderId,gateway_payment:paymentId,amount:amountPaise});
        if(error)throw error;
      }
      return new Response(JSON.stringify({ status: "processed" }), { status: 200 });
    }

    // 2. Client API Actions
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) throw new Error("Missing authorization header");
    const { data: { user }, error: authErr } = await supabase.auth.getUser(authHeader.replace("Bearer ", ""));
    if (authErr || !user) throw new Error("Unauthorized");
    const {data:account}=await supabase.from("profiles").select("role,is_active").eq("id",user.id).single();
    if (!account?.is_active || !["worker","customer"].includes(account.role)) return new Response("Forbidden",{status:403});
    if (account.role==="worker" && (await supabase.rpc("worker_eligible",{p_id:user.id})).data!==true) return new Response("Worker restricted",{status:403});


    const body = await req.json();
    const { action, booking_id } = body;

    if(action==="settle_dues"){
      if(account.role!=="worker" || !rzpKeyId || !rzpKeySecret)throw Error("Settlement unavailable");
      const {data:s,error}=await supabase.rpc("begin_dues_payment",{worker:user.id});
      if(error)throw error;
      if(s.checkout_url)return new Response(JSON.stringify({url:s.checkout_url}),{headers:{...corsHeaders,"Content-Type":"application/json"}});
      const endpoint="https://api.razorpay.com/v1/payment_links";
      const headers={Authorization:"Basic "+btoa(rzpKeyId+":"+rzpKeySecret),"Content-Type":"application/json"};
      const response=await fetch(endpoint,{method:"POST",headers,body:JSON.stringify({reference_id:s.settlement_ref,amount:s.amount_paise,currency:"INR",accept_partial:false,description:"CivilConnect platform dues"})});
      let link;
      if(response.ok){link=await response.json();}else{
        const previous=await fetch(endpoint+"?reference_id="+encodeURIComponent(s.settlement_ref),{headers});
        if(!previous.ok)throw Error("Gateway unavailable");
        link=(await previous.json()).payment_links?.find((l:any)=>l.reference_id===s.settlement_ref);
      }
      if(!link?.id || !link.short_url || link.amount!==s.amount_paise || link.currency!=="INR")throw Error("Gateway link unavailable");
      const saved=await supabase.from("cash_settlements").update({provider_link_id:link.id,checkout_url:link.short_url}).eq("id",s.id).select("id").single();
      if(saved.error)throw saved.error;
      return new Response(JSON.stringify({url:link.short_url}),{headers:{...corsHeaders,"Content-Type":"application/json"}});
    }
    // A. Create Razorpay Online Order
    if (action === "create_razorpay_order") {
      const { data: booking } = await supabase
        .from("bookings")
        .select("*, quotes:booking_quotes(*)")
        .eq("id", booking_id)
        .single();

      if (!booking || booking.customer_id!==user.id || booking.status!=="PAYMENT_PENDING") throw new Error("Booking not found");
      const approvedQuote = booking.quotes?.find((q: any) => q.status === "approved");
      if (!approvedQuote) throw new Error("No approved quote found for this booking");

      const amountPaise = approvedQuote.total_customer_paise;

      if (!rzpKeyId || !rzpKeySecret) throw Error("Gateway unavailable");
      const order=await fetch("https://api.razorpay.com/v1/orders",{method:"POST",headers:{"Content-Type":"application/json",Authorization:"Basic "+btoa(rzpKeyId+":"+rzpKeySecret)},body:JSON.stringify({amount:amountPaise,currency:"INR",receipt:booking.booking_code})});
      if(!order.ok) throw Error("Gateway declined order");
      const {id:orderId}=await order.json();
      const { data: payment, error: pErr } = await supabase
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
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // A2. Verify client Razorpay signature after online checkout (idempotent with webhook)
    if (action === "verify_online_payment") {
      if (account.role !== "customer") return new Response("Forbidden", { status: 403, headers: corsHeaders });
      const { razorpay_order_id, razorpay_payment_id, razorpay_signature } = body;
      if (!razorpay_order_id || !razorpay_payment_id || !razorpay_signature || !rzpKeySecret) {
        return new Response(JSON.stringify({ error: "Missing payment verification fields" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const enc = new TextEncoder();
      const key = await crypto.subtle.importKey(
        "raw",
        enc.encode(rzpKeySecret),
        { name: "HMAC", hash: "SHA-256" },
        false,
        ["sign"]
      );
      const mac = await crypto.subtle.sign("HMAC", key, enc.encode(`${razorpay_order_id}|${razorpay_payment_id}`));
      const expectedSig = Array.from(new Uint8Array(mac)).map((b) => b.toString(16).padStart(2, "0")).join("");
      if (expectedSig !== razorpay_signature) {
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
      if (payErr || !paymentRow || (paymentRow as any).booking.customer_id !== user.id) {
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

    // A3. Hosted Razorpay Payment Link for online booking settlement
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
        throw new Error("Booking is not awaiting payment");
      }
      const approvedQuote = booking.quotes?.find((q: any) => q.status === "approved");
      if (!approvedQuote) throw new Error("No approved quote found");

      const ref = `BK-${booking.id.slice(0, 8)}-${approvedQuote.version}`;
      const rzpRes = await fetch("https://api.razorpay.com/v1/payment_links", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: "Basic " + btoa(rzpKeyId + ":" + rzpKeySecret),
        },
        body: JSON.stringify({
          reference_id: ref,
          amount: approvedQuote.total_customer_paise,
          currency: "INR",
          accept_partial: false,
          description: `CivilConnect Booking ${booking.booking_code}`,
        }),
      });
      if (!rzpRes.ok) throw new Error("Gateway declined payment link");
      const link = await rzpRes.json();
      await supabase.from("payments").insert({
        booking_id,
        quote_id: approvedQuote.id,
        amount_paise: approvedQuote.total_customer_paise,
        payment_method: "online_razorpay",
        razorpay_order_id: link.id,
        payment_status: "pending",
        metadata: { reference_id: ref, short_url: link.short_url },
      });
      return new Response(JSON.stringify({ success: true, url: link.short_url, link_id: link.id }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // B. Confirm Cash Payment
    if (action === "confirm_cash_payment") {
      const {error}=await supabase.rpc("capture_booking_payment",{booking:booking_id,worker:user.id,gateway_order:null,gateway_payment:null,amount:null});
      if(error)throw error;
      return new Response(JSON.stringify({success:true,status:"CLOSED"}),{
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ error: "Invalid action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
