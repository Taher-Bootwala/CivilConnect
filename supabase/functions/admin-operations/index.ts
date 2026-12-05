// CivilConnect Edge Function: admin-operations
// Executes MFA-verified, permission-checked, audited administrative actions:
// - broadcast_notification (notifications.manage)
// - issue_refund (financials.refund)
// - reassign_booking (bookings.manage)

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
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authHeader = req.headers.get("Authorization") || "";
    if (!authHeader) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: corsHeaders });

    const caller = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: authHeader } } });
    const service = createClient(supabaseUrl, serviceKey);

    const { data: { user }, error: uErr } = await service.auth.getUser(authHeader.replace("Bearer ", ""));
    if (uErr || !user) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: corsHeaders });

    const body = await req.json();
    const { action } = body;

    if (action === "broadcast_notification") {
      const { data: allowed } = await caller.rpc("can_admin", { p_permission: "notifications.manage" });
      if (allowed !== true) return new Response(JSON.stringify({ error: "Forbidden" }), { status: 403, headers: corsHeaders });

      const { target_role = "all", target_user_id = null, title, message, notification_type = "announcement" } = body;
      if (!title?.trim() || !message?.trim()) {
        return new Response(JSON.stringify({ error: "title and message are required" }), { status: 400, headers: corsHeaders });
      }

      let userIds: string[] = [];
      if (target_user_id) {
        userIds = [target_user_id];
      } else {
        let q = service.from("profiles").select("id").eq("is_active", true);
        if (target_role === "customer" || target_role === "worker") {
          q = q.eq("role", target_role);
        } else {
          q = q.in("role", ["customer", "worker"]);
        }
        const { data: targets, error: tErr } = await q.limit(1000);
        if (tErr) throw tErr;
        userIds = (targets || []).map((r: any) => r.id);
      }

      if (userIds.length > 0) {
        const rows = userIds.map((uid) => ({
          user_id: uid,
          title: title.trim(),
          body: message.trim(),
          notification_type,
          data: { source: "admin_broadcast" },
          is_read: false,
        }));
        const { error: insErr } = await service.from("notifications").insert(rows);
        if (insErr) throw insErr;
      }

      await service.from("audit_logs").insert({
        actor_id: user.id,
        action: "broadcast_notification",
        entity_type: "notification",
        entity_id: target_user_id || target_role,
        new_data: { title: title.trim(), recipients: userIds.length, target_role },
      });

      return new Response(JSON.stringify({ success: true, recipients: userIds.length }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "issue_refund") {
      const { data: allowed } = await caller.rpc("can_admin", { p_permission: "financials.refund" });
      if (allowed !== true) return new Response(JSON.stringify({ error: "Forbidden" }), { status: 403, headers: corsHeaders });

      const { payment_id, amount_paise, reason } = body;
      if (!payment_id || !Number.isSafeInteger(amount_paise) || amount_paise <= 0 || !reason?.trim()) {
        return new Response(JSON.stringify({ error: "payment_id, positive amount_paise and reason are required" }), { status: 400, headers: corsHeaders });
      }

      const { data: payment, error: pErr } = await service
        .from("payments")
        .select("*")
        .eq("id", payment_id)
        .single();
      if (pErr || !payment || payment.payment_status !== "captured") {
        return new Response(JSON.stringify({ error: "Captured payment not found" }), { status: 404, headers: corsHeaders });
      }
      if (amount_paise > payment.amount_paise) {
        return new Response(JSON.stringify({ error: "Refund exceeds captured amount" }), { status: 400, headers: corsHeaders });
      }

      let gatewayRefundId: string | null = null;
      let status = "pending";
      const rzpKeyId = Deno.env.get("RAZORPAY_KEY_ID");
      const rzpKeySecret = Deno.env.get("RAZORPAY_KEY_SECRET");
      if (payment.payment_method === "online_razorpay" && payment.razorpay_payment_id && rzpKeyId && rzpKeySecret) {
        const res = await fetch(`https://api.razorpay.com/v1/payments/${payment.razorpay_payment_id}/refund`, {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: "Basic " + btoa(`${rzpKeyId}:${rzpKeySecret}`),
          },
          body: JSON.stringify({ amount: amount_paise, notes: { reason: reason.trim(), admin_id: user.id } }),
        });
        if (!res.ok) {
          const errTxt = await res.text();
          return new Response(JSON.stringify({ error: `Gateway refund failed: ${errTxt}` }), { status: 502, headers: corsHeaders });
        }
        const refundJson = await res.json();
        gatewayRefundId = refundJson.id;
        status = "processed";
      }

      const { data: refundRow, error: rErr } = await service
        .from("refunds")
        .insert({
          payment_id,
          booking_id: payment.booking_id,
          amount_paise,
          reason: reason.trim(),
          status,
          razorpay_refund_id: gatewayRefundId,
          processed_by: user.id,
          processed_at: status === "processed" ? new Date().toISOString() : null,
        })
        .select()
        .single();
      if (rErr) throw rErr;

      await service.from("audit_logs").insert({
        actor_id: user.id,
        action: "issue_refund",
        entity_type: "refund",
        entity_id: refundRow.id,
        new_data: { payment_id, amount_paise, status, reason: reason.trim() },
      });

      return new Response(JSON.stringify({ success: true, refund: refundRow }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "reassign_booking") {
      const { data: allowed } = await caller.rpc("can_admin", { p_permission: "bookings.manage" });
      if (allowed !== true) return new Response(JSON.stringify({ error: "Forbidden" }), { status: 403, headers: corsHeaders });

      const { booking_id, labor_id, reason } = body;
      if (!booking_id || !labor_id || !reason?.trim()) {
        return new Response(JSON.stringify({ error: "booking_id, labor_id and reason are required" }), { status: 400, headers: corsHeaders });
      }

      const { data: eligible } = await service.rpc("worker_eligible", { p_id: labor_id });
      if (eligible !== true) {
        return new Response(JSON.stringify({ error: "Selected professional is not eligible for assignment" }), { status: 409, headers: corsHeaders });
      }

      const { data: prev } = await service.from("bookings").select("labor_id, status, booking_code, customer_id").eq("id", booking_id).single();
      if (!prev) return new Response(JSON.stringify({ error: "Booking not found" }), { status: 404, headers: corsHeaders });

      const { error: updErr } = await service
        .from("bookings")
        .update({ labor_id, status: "REQUESTED", dispatched_at: new Date().toISOString() })
        .eq("id", booking_id);
      if (updErr) throw updErr;

      if (prev.labor_id && prev.labor_id !== labor_id) {
        await service.from("labor_profiles").update({ is_occupied: false }).eq("id", prev.labor_id);
      }

      await service.from("notifications").insert([
        {
          user_id: labor_id,
          title: "Job Assigned by Operations",
          body: `Booking ${prev.booking_code} has been assigned to you.`,
          notification_type: "booking_assigned",
          data: { booking_id },
        },
        {
          user_id: prev.customer_id,
          title: "Professional Updated",
          body: `Your booking ${prev.booking_code} has been reassigned to a verified professional.`,
          notification_type: "booking_reassigned",
          data: { booking_id },
        },
      ]);

      await service.from("audit_logs").insert({
        actor_id: user.id,
        action: "reassign_booking",
        entity_type: "booking",
        entity_id: booking_id,
        old_data: { labor_id: prev.labor_id, status: prev.status },
        new_data: { labor_id, reason: reason.trim() },
      });

      return new Response(JSON.stringify({ success: true }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ error: "Unknown action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err?.message || "Internal error" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
