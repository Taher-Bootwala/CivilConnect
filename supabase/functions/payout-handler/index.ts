// CivilConnect Edge Function: payout-handler
// Handles Professional Ledger Balance Inquiry (with sanitized errors & strict origin CORS)

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.38.4";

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

    const body = await req.json();
    const { action = "get_balance" } = body;

    const { data: labor, error: laborErr } = await supabase
      .from("labor_profiles")
      .select("kyc_status, gross_cash_collected_paise, platform_dues_paise, is_cash_locked")
      .eq("id", user.id)
      .single();

    if (laborErr || !labor) {
      return new Response(JSON.stringify({ error: "Professional profile not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    if (labor.kyc_status !== "verified") {
      return new Response(JSON.stringify({ error: "KYC verification required" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: acc2000 } = await supabase
      .from("ledger_accounts")
      .select("id")
      .eq("code", "2000")
      .single();
    if (!acc2000) {
      return new Response(JSON.stringify({ error: "Ledger account unavailable" }), {
        status: 503,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: ledgerLines, error: ledgerErr } = await supabase
      .from("ledger_entries")
      .select("debit_paise, credit_paise")
      .eq("account_id", acc2000.id)
      .eq("labor_id", user.id);
    if (ledgerErr) throw ledgerErr;

    const totalCredits = (ledgerLines || []).reduce((sum, line) => sum + Number(line.credit_paise), 0);
    const totalDebits = (ledgerLines || []).reduce((sum, line) => sum + Number(line.debit_paise), 0);
    const withdrawableBalancePaise = Math.max(0, totalCredits - totalDebits);

    if (action === "get_balance") {
      return new Response(
        JSON.stringify({
          success: true,
          withdrawable_balance_paise: withdrawableBalancePaise,
          withdrawable_balance_rupees: (withdrawableBalancePaise / 100).toFixed(2),
          gross_cash_collected_paise: labor.gross_cash_collected_paise,
          platform_dues_paise: labor.platform_dues_paise,
          is_cash_locked: labor.is_cash_locked,
        }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    if (action === "request_payout") {
      return new Response(JSON.stringify({ error: "Payout provider unavailable" }), {
        status: 503,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ error: "Unknown action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    console.error("payout-handler failure", err instanceof Error ? err.name : "unknown");
    return new Response(JSON.stringify({ error: "Payout inquiry failed" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
