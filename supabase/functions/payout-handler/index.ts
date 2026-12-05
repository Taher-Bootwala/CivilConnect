// CivilHand Edge Function: payout-handler
// Handles Professional Payout Requests, Ledger Balance Validation & Razorpay Route/Fund Transfers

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

    const authHeader = req.headers.get("Authorization");
    if (!authHeader) throw new Error("Missing authorization header");
    const { data: { user }, error: authErr } = await supabase.auth.getUser(authHeader.replace("Bearer ", ""));
    if (authErr || !user) throw new Error("Unauthorized");
    const {data:account}=await supabase.from("profiles").select("role,is_active").eq("id",user.id).single();
    if (!account?.is_active || !["worker"].includes(account.role)) return new Response("Forbidden",{status:403});
    if (account.role==="worker" && (await supabase.rpc("worker_eligible",{p_id:user.id})).data!==true) return new Response("Worker restricted",{status:403});


    const body = await req.json();
    const { action = "request_payout", amount_paise } = body;

    // Fetch professional profile and banking details
    const { data: labor, error: laborErr } = await supabase
      .from("labor_profiles")
      .select("*, profile:profiles(*)")
      .eq("id", user.id)
      .single();

    if (laborErr || !labor) throw new Error("Professional profile not found");
    if (labor.kyc_status !== "verified") throw new Error("KYC must be verified to request payouts");

    // 1. Calculate Authoritative Withdrawable Balance from Double-Entry Ledger
    // Withdrawable balance = Total Credit to 2000 (Earnings Payable) minus Total Debit to 2000 (Payouts already made/in flight)
    const { data: acc2000 } = await supabase
      .from("ledger_accounts")
      .select("id")
      .eq("code", "2000")
      .single();

    if (!acc2000) throw new Error("Account 2000 (Earnings Payable) not configured");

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
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (action === "request_payout") {
      return new Response(JSON.stringify({error:"Payout provider unavailable"}),{status:503,headers:corsHeaders});
    }

    return new Response(JSON.stringify({ error: "Unknown action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err.message || "Internal error" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
