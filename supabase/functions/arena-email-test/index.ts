import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const cors = {
  "Access-Control-Allow-Origin": "https://reevyexe.store",
  "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

function reply(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json; charset=utf-8" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ success: false, error: "Method not allowed." }, 405);

  try {
    const auth = req.headers.get("Authorization") || "";
    if (!auth.startsWith("Bearer ")) return reply({ success: false, error: "Sign in as the Arena owner first." }, 401);

    const url = Deno.env.get("SUPABASE_URL");
    const anon = Deno.env.get("SUPABASE_ANON_KEY");
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const resendKey = Deno.env.get("RESEND_API_KEY");
    const from = Deno.env.get("RESEND_FROM_EMAIL");
    if (!url || !anon || !service) throw new Error("Supabase server configuration is incomplete.");
    if (!resendKey || !from) throw new Error("Resend configuration is incomplete. Check RESEND_API_KEY and RESEND_FROM_EMAIL.");

    const userClient = createClient(url, anon, {
      global: { headers: { Authorization: auth } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: userData, error: userError } = await userClient.auth.getUser(auth.slice(7));
    if (userError || !userData.user || !userData.user.email_confirmed_at) {
      return reply({ success: false, error: "A verified owner session is required." }, 401);
    }

    const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: owner, error: roleError } = await admin
      .from("tournament_admins")
      .select("role")
      .eq("user_id", userData.user.id)
      .maybeSingle();
    if (roleError) throw roleError;
    if (owner?.role !== "owner") return reply({ success: false, error: "Arena owner access is required." }, 403);

    const sentAt = new Date().toISOString();
    const response = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        "Authorization": "Bearer " + resendKey,
        "Content-Type": "application/json",
        "Idempotency-Key": "reevyexe-arena-resend-config-test-v1",
      },
      body: JSON.stringify({
        from,
        to: ["reevy2024@gmail.com"],
        subject: "Reevyexe Arena — email delivery test",
        html: "<div style='font-family:Arial,sans-serif;max-width:560px;margin:auto;padding:28px;background:#101827;color:#f8fafc;border-radius:14px'><h1 style='color:#60a5fa'>Reevyexe Arena</h1><p>Your transactional email connection is working.</p><p>This is a one-time configuration test. No tournament, player, group, or fixture data was changed.</p><p style='color:#94a3b8;font-size:12px'>Sent at " + sentAt + "</p></div>",
      }),
    });

    const result = await response.json().catch(() => ({}));
    if (!response.ok) {
      console.error("Resend test rejected", { status: response.status, name: result?.name || "ResendError" });
      return reply({ success: false, error: "Resend rejected the test email (HTTP " + response.status + "). Check the sender/domain configuration in Resend." }, 502);
    }

    return reply({ success: true, recipient: "reevy2024@gmail.com", provider_id: result?.id || null, sent_at: sentAt });
  } catch (error) {
    console.error("arena-email-test failed", error instanceof Error ? error.name : "UnknownError");
    return reply({ success: false, error: error instanceof Error ? error.message : "Email test failed." }, 500);
  }
});
