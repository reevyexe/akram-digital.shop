import { createAdminClient, handleOptions, jsonResponse, requireAdmin, requireVerifiedUser, safeError } from "../_shared/http.ts";

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, origin);

  try {
    const user = await requireVerifiedUser(req);
    await requireAdmin(user.id, ["owner", "admin", "referee"]);
    const body = await req.json();
    const reportId = typeof body.report_id === "string" ? body.report_id : "";
    const decision = body.decision === "approve" ? "approve" : body.decision === "reject" ? "reject" : "";

    if (!reportId || !decision) return jsonResponse({ error: "A report_id and approve/reject decision are required." }, 400, origin);

    const admin = createAdminClient();
    const { data: report, error: reportError } = await admin
      .from("match_reports")
      .select("id,match_id,submitted_by,proposed_score_1,proposed_score_2,status")
      .eq("id", reportId)
      .maybeSingle();

    if (reportError) throw reportError;
    if (!report || report.status !== "pending") return jsonResponse({ error: "Pending report not found." }, 404, origin);

    if (decision === "approve") {
      const { error: matchUpdateError } = await admin
        .from("matches")
        .update({
          score_1: report.proposed_score_1,
          score_2: report.proposed_score_2,
          status: "confirmed",
          reported_by: report.submitted_by,
          confirmed_at: new Date().toISOString(),
        })
        .eq("id", report.match_id)
        .neq("status", "confirmed");
      if (matchUpdateError) throw matchUpdateError;
    }

    const { error: reportUpdateError } = await admin
      .from("match_reports")
      .update({
        status: decision === "approve" ? "approved" : "rejected",
        reviewed_by: user.id,
        reviewed_at: new Date().toISOString(),
      })
      .eq("id", reportId)
      .eq("status", "pending");
    if (reportUpdateError) throw reportUpdateError;

    await admin.from("admin_audit_log").insert({
      admin_user_id: user.id,
      action: decision === "approve" ? "match_result_approved" : "match_result_rejected",
      entity_type: "match_report",
      entity_id: reportId,
      details: { match_id: report.match_id },
    });

    return jsonResponse({ success: true, decision }, 200, origin);
  } catch (error) {
    const message = safeError(error);
    return jsonResponse({ error: message }, message.includes("permission") ? 403 : 400, origin);
  }
});
