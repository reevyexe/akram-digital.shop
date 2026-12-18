import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const cors = {
  "Access-Control-Allow-Origin": "https://reevyexe.store",
  "Access-Control-Allow-Headers": "content-type, x-arena-worker-token",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const escapeHtml = (value: unknown) => String(value ?? "").replace(/[&<>"']/g, c =>
  ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!)
);
function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status, headers: { ...cors, "Content-Type": "application/json; charset=utf-8" },
  });
}
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed." }, 405);
  try {
    const token = req.headers.get("x-arena-worker-token") || "";
    if (!token) return json({ error: "Worker authentication required." }, 401);
    const url = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !serviceKey) throw new Error("Supabase service configuration is missing.");
    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: validToken, error: tokenError } = await admin.rpc("validate_arena_worker_token", { p_token: token });
    if (tokenError) throw tokenError;
    if (validToken !== true) return json({ error: "Invalid worker token." }, 401);

    const summary = { draws_created: 0, emails_queued: 0, emails_sent: 0, email_failures: 0 };
    const { data: dueTournaments, error: dueError } = await admin.from("tournaments")
      .select("id,name,draw_scheduled_at,status").eq("status", "registration_closed")
      .lte("draw_scheduled_at", new Date().toISOString()).order("draw_scheduled_at", { ascending: true });
    if (dueError) throw dueError;

    for (const tournament of dueTournaments || []) {
      const [groupCountResult, matchCountResult] = await Promise.all([
        admin.from("groups").select("id", { count: "exact", head: true }).eq("tournament_id", tournament.id),
        admin.from("matches").select("id", { count: "exact", head: true }).eq("tournament_id", tournament.id),
      ]);
      if (groupCountResult.error) throw groupCountResult.error;
      if (matchCountResult.error) throw matchCountResult.error;
      if ((groupCountResult.count || 0) > 0 || (matchCountResult.count || 0) > 0) continue;
      const { data: owner, error: ownerError } = await admin.from("tournament_admins")
        .select("user_id").eq("role", "owner").order("created_at").limit(1).maybeSingle();
      if (ownerError) throw ownerError;
      if (!owner?.user_id) throw new Error("No tournament owner is configured.");
      const { data: draw, error: drawError } = await admin.rpc("generate_arena_group_draw", {
        p_admin_id: owner.user_id, p_tournament_id: tournament.id,
      });
      if (drawError) throw drawError;
      if (!draw?.success) {
        await admin.from("arena_automation_log").insert({
          tournament_id: tournament.id, task: "scheduled_group_draw", status: "retry",
          details: { message: draw?.message || "Draw not ready.", scheduled_at: tournament.draw_scheduled_at },
        });
        continue;
      }
      summary.draws_created++;
      await admin.from("arena_automation_log").insert({
        tournament_id: tournament.id, task: "scheduled_group_draw", status: "success",
        details: { group_count: 4, fixture_count: draw.group_fixtures, executed_at: new Date().toISOString() },
      });
    }

    const { count: dueEmailCount, error: dueEmailCountError } = await admin.from("arena_draw_email_outbox")
      .select("id", { count: "exact", head: true }).eq("status", "pending")
      .lte("next_attempt_at", new Date().toISOString());
    if (dueEmailCountError) throw dueEmailCountError;
    summary.emails_queued = dueEmailCount || 0;

    const resendKey = Deno.env.get("RESEND_API_KEY");
    const from = Deno.env.get("RESEND_FROM_EMAIL");
    const { data: pending, error: pendingError } = await admin.from("arena_draw_email_outbox")
      .select("id,tournament_id,user_id,reference_id,event_type,recipient_email,subject,html_body,attempts")
      .eq("status", "pending").lte("next_attempt_at", new Date().toISOString())
      .order("created_at", { ascending: true }).limit(40);
    if (pendingError) throw pendingError;
    for (const mail of pending || []) {
      const attempt = (mail.attempts || 0) + 1;
      try {
        if (!resendKey || !from) throw new Error("Resend is not configured: RESEND_API_KEY or RESEND_FROM_EMAIL is missing.");
        const response = await fetch("https://api.resend.com/emails", {
          method: "POST",
          headers: {
            "Authorization": "Bearer " + resendKey,
            "Content-Type": "application/json",
            "Idempotency-Key": "arena-" + mail.event_type + "-" + mail.tournament_id + "-" + (mail.reference_id || mail.user_id) + "-" + mail.user_id,
          },
          body: JSON.stringify({ from, to: [mail.recipient_email], subject: mail.subject, html: mail.html_body }),
        });
        const result = await response.json().catch(() => ({}));
        if (!response.ok) throw new Error("Resend rejected the message (HTTP " + response.status + ").");
        const { error: updateError } = await admin.from("arena_draw_email_outbox").update({
          status: "sent", attempts: attempt, sent_at: new Date().toISOString(),
          provider_id: result.id || null, last_error: null,
        }).eq("id", mail.id);
        if (updateError) throw updateError;
        summary.emails_sent++;
      } catch (error) {
        const message = error instanceof Error ? error.message : "Unknown email error.";
        const terminal = attempt >= 8;
        const delayMinutes = Math.min(360, 5 * (2 ** Math.min(attempt - 1, 6)));
        const { error: updateError } = await admin.from("arena_draw_email_outbox").update({
          status: terminal ? "failed" : "pending", attempts: attempt,
          next_attempt_at: new Date(Date.now() + delayMinutes * 60_000).toISOString(),
          last_error: message.slice(0, 500),
        }).eq("id", mail.id);
        if (updateError) throw updateError;
        await admin.from("arena_automation_log").insert({
          tournament_id: mail.tournament_id, task: "group_draw_email",
          status: terminal ? "failed" : "retry", attempt,
          details: { user_id: mail.user_id, error: message.slice(0, 300), retry_in_minutes: terminal ? null : delayMinutes },
        });
        summary.email_failures++;
      }
    }
    return json({ success: true, resend_configured: !!resendKey && !!from, ...summary });
  } catch (error) {
    console.error("arena-draw-worker failed", error instanceof Error ? error.name : "UnknownError");
    return json({ error: "Arena scheduled draw worker failed." }, 500);
  }
});
