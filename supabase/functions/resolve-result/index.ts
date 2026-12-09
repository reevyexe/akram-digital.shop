import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireAdmin, requireVerifiedUser, safeError } from "../_shared/http.ts";

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, origin);

  try {
    const user = await requireVerifiedUser(req);
    await requireAdmin(user.id, ["owner", "admin"]);
    await enforceRateLimit(user.id, "resolve-result", 20, 600);

    const body = await req.json();
    const reportId = typeof body.report_id === "string" ? body.report_id : "";
    const decision = body.decision === "approve" ? "approve" : body.decision === "reject" ? "reject" : "";
    if (!reportId || !decision) {
      return jsonResponse({ error: "A report_id and approve/reject decision are required." }, 400, origin);
    }

    const admin = createAdminClient();
    const { data: report, error: reportError } = await admin
      .from("match_reports")
      .select("id,match_id,submitted_by,proposed_score_1,proposed_score_2,status")
      .eq("id", reportId)
      .maybeSingle();

    if (reportError) throw reportError;
    if (!report || report.status !== "pending") {
      return jsonResponse({ error: "Pending report not found." }, 404, origin);
    }

    // Claim the pending report first. The conditional update ensures two admins cannot
    // approve/reject the same report concurrently.
    const finalReportStatus = decision === "approve" ? "approved" : "rejected";
    const { data: claimed, error: claimError } = await admin
      .from("match_reports")
      .update({ status: finalReportStatus, reviewed_by: user.id, reviewed_at: new Date().toISOString() })
      .eq("id", reportId)
      .eq("status", "pending")
      .select("id")
      .maybeSingle();

    if (claimError) throw claimError;
    if (!claimed) return jsonResponse({ error: "This report has already been reviewed." }, 409, origin);

    if (decision === "approve") {
      const { data: updatedMatch, error: matchUpdateError } = await admin
        .from("matches")
        .update({
          score_1: report.proposed_score_1,
          score_2: report.proposed_score_2,
          status: "confirmed",
          reported_by: report.submitted_by,
          confirmed_at: new Date().toISOString(),
        })
        .eq("id", report.match_id)
        .neq("status", "confirmed")
        .neq("status", "cancelled")
        .select("id")
        .maybeSingle();

      if (matchUpdateError || !updatedMatch) {
        // Restore the report to pending if this fixture was already finalized elsewhere.
        await admin.from("match_reports")
          .update({ status: "pending", reviewed_by: null, reviewed_at: null })
          .eq("id", reportId)
          .eq("status", "approved")
          .eq("reviewed_by", user.id);
        if (matchUpdateError) throw matchUpdateError;
        return jsonResponse({ error: "This match has already been finalized or cancelled." }, 409, origin);
      }
    }

    const { error: auditError } = await admin.from("admin_audit_log").insert({
      admin_user_id: user.id,
      action: decision === "approve" ? "match_result_approved" : "match_result_rejected",
      entity_type: "match_report",
      entity_id: reportId,
      details: { match_id: report.match_id },
    });
    if (auditError) throw auditError;

    let notificationsQueued = 0;
    if (decision === "approve") {
      const resendKey = Deno.env.get("RESEND_API_KEY");
      const from = Deno.env.get("RESEND_FROM_EMAIL");
      if (resendKey && from) {
        const { data: matchDetails } = await admin
          .from("matches")
          .select("player_1,player_2,score_1,score_2")
          .eq("id", report.match_id)
          .maybeSingle();

        if (matchDetails) {
          const { data: recipients } = await admin
            .from("players")
            .select("id,email")
            .in("id", [matchDetails.player_1, matchDetails.player_2]);

          for (const recipient of recipients || []) {
            let deliveryStatus = "failed";
            let providerId: string | null = null;
            try {
              const mail = await fetch("https://api.resend.com/emails", {
                method: "POST",
                headers: { "Authorization": `Bearer ${resendKey}`, "Content-Type": "application/json" },
                body: JSON.stringify({
                  from,
                  to: [recipient.email],
                  subject: "Reevyexe Arena: match result confirmed",
                  html: `<p>An official Reevyexe Arena match result has been confirmed.</p><p>Final score: ${matchDetails.score_1} – ${matchDetails.score_2}</p><p>Sign in to your player dashboard for tournament updates.</p>`,
                }),
              });
              const payload = await mail.json().catch(() => ({}));
              deliveryStatus = mail.ok ? "sent" : "failed";
              providerId = typeof payload.id === "string" ? payload.id : null;
            } catch {
              deliveryStatus = "failed";
            }
            await admin.from("notification_log").insert({
              user_id: recipient.id,
              event_type: "match_result_confirmed",
              reference_id: report.match_id,
              status: deliveryStatus,
              provider_id: providerId,
              sent_at: deliveryStatus === "sent" ? new Date().toISOString() : null,
            });
            if (deliveryStatus === "sent") notificationsQueued++;
          }
        }
      }
    }

    return jsonResponse({ success: true, decision, notifications_sent: notificationsQueued }, 200, origin);
  } catch (error) {
    const message = safeError(error);
    const status = message.includes("Rate limit") ? 429 : message.toLowerCase().includes("permission") ? 403 : 400;
    return jsonResponse({ error: message }, status, origin);
  }
});
