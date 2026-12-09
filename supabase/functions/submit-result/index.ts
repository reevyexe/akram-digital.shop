import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser, safeError } from "../_shared/http.ts";

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, origin);

  try {
    const user = await requireVerifiedUser(req);
    await enforceRateLimit(user.id, "submit-result", 5, 600);
    const body = await req.json();
    const matchId = typeof body.match_id === "string" ? body.match_id : "";
    const score1 = body.score_1;
    const score2 = body.score_2;
    const notes = typeof body.notes === "string" ? body.notes.trim().slice(0, 500) : null;

    if (!matchId || !Number.isInteger(score1) || !Number.isInteger(score2) ||
        score1 < 0 || score2 < 0 || score1 > 99 || score2 > 99) {
      return jsonResponse({ error: "Provide a valid match and scores between 0 and 99." }, 400, origin);
    }

    const admin = createAdminClient();
    const { data: match, error: matchError } = await admin
      .from("matches")
      .select("id,player_1,player_2,status")
      .eq("id", matchId)
      .maybeSingle();

    if (matchError) throw matchError;
    if (!match) return jsonResponse({ error: "Match not found." }, 404, origin);
    if (match.player_1 !== user.id && match.player_2 !== user.id) {
      return jsonResponse({ error: "You are not a participant in this match." }, 403, origin);
    }
    if (match.status === "confirmed" || match.status === "cancelled") {
      return jsonResponse({ error: "This match is no longer accepting reports." }, 409, origin);
    }

    const { data: report, error: reportError } = await admin
      .from("match_reports")
      .insert({
        match_id: matchId,
        submitted_by: user.id,
        proposed_score_1: score1,
        proposed_score_2: score2,
        notes,
        status: "pending",
      })
      .select("id,match_id,status,created_at")
      .single();

    if (reportError) {
      if (reportError.code === "23505") return jsonResponse({ error: "You have already submitted a report for this match." }, 409, origin);
      throw reportError;
    }

    // This marks the fixture as reported; official scores remain unchanged until an admin resolves it.
    const { error: markError } = await admin.from("matches").update({ status: "reported", reported_by: user.id }).eq("id", matchId);
    if (markError) console.error("Report saved, but fixture status could not be updated:", markError.message);
    return jsonResponse({ success: true, report }, 201, origin);
  } catch (error) {
    const message = safeError(error);
    return jsonResponse({ error: message }, message.includes("Rate limit") ? 429 : 400, origin);
  }
});
