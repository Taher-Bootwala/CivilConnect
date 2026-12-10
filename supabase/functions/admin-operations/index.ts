// CivilConnect Edge Function: admin-operations
// Executes MFA-verified, permission-checked, audited administrative actions:
// - broadcast_notification (notifications.manage)
// - issue_refund (financials.refund)
// - reassign_booking (bookings.manage)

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
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authHeader = req.headers.get("Authorization") || "";
    if (!authHeader.startsWith("Bearer ")) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const caller = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: authHeader } } });
    const service = createClient(supabaseUrl, serviceKey);

    const { data: { user }, error: uErr } = await service.auth.getUser(authHeader.replace("Bearer ", ""));
    if (uErr || !user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const body = await req.json();
    const { action } = body;

    if (action === "broadcast_notification") {
      const { data: allowed } = await caller.rpc("can_admin", { p_permission: "notifications.manage" });
      if (allowed !== true) {
        return new Response(JSON.stringify({ error: "Forbidden" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { target_role = "all", target_user_id = null, title, message, notification_type = "announcement" } = body;
      if (
        typeof title !== "string" ||
        typeof message !== "string" ||
        !title.trim() ||
        title.trim().length > 160 ||
        !message.trim() ||
        message.trim().length > 1000
      ) {
        return new Response(JSON.stringify({ error: "Valid title and message are required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (!["all", "customer", "worker"].includes(target_role)) {
        return new Response(JSON.stringify({ error: "Invalid target_role" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (target_user_id !== null && (typeof target_user_id !== "string" || !UUID_RE.test(target_user_id))) {
        return new Response(JSON.stringify({ error: "Invalid target_user_id" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      let userIds: string[] = [];
      if (target_user_id) {
        const { data: targetRow } = await service
          .from("profiles")
          .select("id")
          .eq("id", target_user_id)
          .eq("is_active", true)
          .in("role", ["customer", "worker"])
          .maybeSingle();
        if (!targetRow) {
          return new Response(JSON.stringify({ error: "Target user not found" }), {
            status: 404,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          });
        }
        userIds = [targetRow.id];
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
        const cleanType = typeof notification_type === "string" ? notification_type.slice(0, 64) : "announcement";
        const rows = userIds.map((uid) => ({
          user_id: uid,
          title: title.trim(),
          body: message.trim(),
          notification_type: cleanType,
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
      if (allowed !== true) {
        return new Response(JSON.stringify({ error: "Forbidden" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { payment_id, amount_paise, reason } = body;
      if (
        typeof payment_id !== "string" ||
        !UUID_RE.test(payment_id) ||
        !Number.isSafeInteger(amount_paise) ||
        amount_paise <= 0 ||
        typeof reason !== "string" ||
        !reason.trim() ||
        reason.trim().length > 500
      ) {
        return new Response(JSON.stringify({ error: "Valid payment_id, positive amount_paise and reason are required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { data: payment, error: pErr } = await service
        .from("payments")
        .select("*")
        .eq("id", payment_id)
        .single();
      if (pErr || !payment || payment.payment_status !== "captured") {
        return new Response(JSON.stringify({ error: "Captured payment not found" }), {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      // Check cumulative refunds to block multi-call over-refunds (also enforced by DB trigger)
      const { data: priorRefunds } = await service
        .from("refunds")
        .select("amount_paise")
        .eq("payment_id", payment_id)
        .in("status", ["pending", "processed"]);
      const refundedSoFar = (priorRefunds || []).reduce((sum: number, r: any) => sum + Number(r.amount_paise || 0), 0);
      if (refundedSoFar + amount_paise > payment.amount_paise) {
        return new Response(JSON.stringify({ error: "Cumulative refunds exceed captured amount" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      let gatewayRefundId: string | null = null;
      let status = "pending";
      const rzpKeyId = Deno.env.get("RAZORPAY_KEY_ID");
      const rzpKeySecret = Deno.env.get("RAZORPAY_KEY_SECRET");
      if (payment.payment_method === "online_razorpay" && payment.razorpay_payment_id && rzpKeyId && rzpKeySecret) {
        const payIdEncoded = encodeURIComponent(String(payment.razorpay_payment_id));
        const res = await fetch(`https://api.razorpay.com/v1/payments/${payIdEncoded}/refund`, {
          method: "POST",
          signal: AbortSignal.timeout(10000),
          headers: {
            "Content-Type": "application/json",
            Authorization: "Basic " + btoa(`${rzpKeyId}:${rzpKeySecret}`),
          },
          body: JSON.stringify({ amount: amount_paise, notes: { reason: reason.trim(), admin_id: user.id } }),
        });
        if (!res.ok) {
          return new Response(JSON.stringify({ error: "Gateway refund request declined" }), {
            status: 502,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          });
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
          initiated_by: user.id,
          processed_by: user.id,
          processed_at: status === "processed" ? new Date().toISOString() : null,
        })
        .select()
        .single();
      if (rErr) throw rErr;

      if (status === "processed" && refundedSoFar + amount_paise === payment.amount_paise) {
        await service.from("payments").update({ payment_status: "refunded" }).eq("id", payment_id);
      }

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
      if (allowed !== true) {
        return new Response(JSON.stringify({ error: "Forbidden" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { booking_id, labor_id, reason } = body;
      if (
        typeof booking_id !== "string" ||
        !UUID_RE.test(booking_id) ||
        typeof labor_id !== "string" ||
        !UUID_RE.test(labor_id) ||
        typeof reason !== "string" ||
        !reason.trim() ||
        reason.trim().length > 500
      ) {
        return new Response(JSON.stringify({ error: "Valid booking_id, labor_id and reason are required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { data: eligible } = await service.rpc("worker_eligible", { p_id: labor_id });
      if (eligible !== true) {
        return new Response(JSON.stringify({ error: "Selected professional is not eligible for assignment" }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { data: prev } = await service
        .from("bookings")
        .select("labor_id, status, booking_code, customer_id")
        .eq("id", booking_id)
        .single();
      if (!prev) {
        return new Response(JSON.stringify({ error: "Booking not found" }), {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      if (!["REQUESTED", "ACCEPTED", "ON_THE_WAY", "ARRIVED"].includes(prev.status)) {
        return new Response(JSON.stringify({ error: `Cannot reassign booking in ${prev.status} status` }), {
          status: 409,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { error: updErr } = await service
        .from("bookings")
        .update({ labor_id, status: "REQUESTED", dispatched_at: new Date().toISOString() })
        .eq("id", booking_id)
        .eq("status", prev.status)
        .select("id")
        .single();
      if (updErr) throw updErr;

      if (prev.labor_id && prev.labor_id !== labor_id) {
        const { count } = await service
          .from("bookings")
          .select("id", { count: "exact", head: true })
          .eq("labor_id", prev.labor_id)
          .neq("id", booking_id)
          .in("status", ["ACCEPTED", "ON_THE_WAY", "ARRIVED", "IN_PROGRESS"]);
        if (!count || count === 0) {
          await service.from("labor_profiles").update({ is_occupied: false }).eq("id", prev.labor_id);
        }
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
  } catch (err) {
    console.error("admin-operations failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Administrative operation failed" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
