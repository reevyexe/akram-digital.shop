import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser, safeError } from "../_shared/http.ts";

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, origin);

  try {
    const user = await requireVerifiedUser(req);
    await enforceRateLimit(user.id, "register-player", 3, 600);
    const body = await req.json();
    const clubId = typeof body.club_id === "string" ? body.club_id : "";
    const requestedName = typeof body.display_name === "string" ? body.display_name.trim() : "";
    const displayName = (requestedName || user.user_metadata?.display_name || "Arena Player").toString().slice(0, 40);

    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(clubId)) {
      return jsonResponse({ error: "Choose a valid club." }, 400, origin);
    }
    if (!user.email) return jsonResponse({ error: "Account email is unavailable." }, 400, origin);

    const admin = createAdminClient();
    const { data: tournament, error: tournamentError } = await admin
      .from("tournaments")
      .select("id,max_players,status")
      .eq("status", "registration_open")
      .limit(1)
      .maybeSingle();

    if (tournamentError) throw tournamentError;
    if (!tournament) return jsonResponse({ error: "Registration is not currently open." }, 409, origin);

    const { data: club, error: clubError } = await admin
      .from("clubs")
      .select("id,is_reserved")
      .eq("id", clubId)
      .maybeSingle();

    if (clubError) throw clubError;
    if (!club || club.is_reserved) return jsonResponse({ error: "That club is no longer available." }, 409, origin);

    const { data: existing, error: existingError } = await admin
      .from("players")
      .select("id")
      .eq("id", user.id)
      .maybeSingle();

    if (existingError) throw existingError;
    if (existing) return jsonResponse({ error: "You are already registered." }, 409, origin);

    // Database trigger serializes registration per tournament and enforces max_players.
    // Unique partial index on players.club_id independently prevents duplicate club ownership.
    const { data: player, error: insertError } = await admin
      .from("players")
      .insert({
        id: user.id,
        tournament_id: tournament.id,
        email: user.email,
        email_verified: true,
        display_name: displayName || "Arena Player",
        club_id: clubId,
        status: "registered",
      })
      .select("id,display_name,club_id,group_id,status")
      .single();

    if (insertError) {
      if (insertError.code === "23505") return jsonResponse({ error: "This account or club is already registered." }, 409, origin);
      if (insertError.code === "23514") return jsonResponse({ error: "The tournament is full or registration is closed." }, 409, origin);
      throw insertError;
    }

    let emailSent = false;
    const resendKey = Deno.env.get("RESEND_API_KEY");
    const from = Deno.env.get("RESEND_FROM_EMAIL");
    if (resendKey && from) {
      try {
        const mail = await fetch("https://api.resend.com/emails", {
          method: "POST",
          headers: { "Authorization": `Bearer ${resendKey}`, "Content-Type": "application/json" },
          body: JSON.stringify({
            from,
            to: [user.email],
            subject: "Your Reevyexe Arena registration",
            html: `<p>Hello ${escapeHtml(displayName || "Arena Player")},</p><p>Your Reevyexe Arena registration has been received.</p><p>You can view your tournament dashboard on the Reevyexe website.</p>`,
          }),
        });
        emailSent = mail.ok;
      } catch {
        emailSent = false;
      }
    }

    return jsonResponse({ success: true, player, email_sent: emailSent }, 201, origin);
  } catch (error) {
    const message = safeError(error);
    const status = message.includes("Rate limit") ? 429 : message.includes("Authentication") || message.includes("session") || message.includes("Verify") ? 401 : 400;
    return jsonResponse({ error: message }, status, origin);
  }
});

function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, (char) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[char]!);
}
