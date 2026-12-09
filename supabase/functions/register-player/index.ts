import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser, safeError } from "../_shared/http.ts";

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, origin);

  try {
    const user = await requireVerifiedUser(req);
    await enforceRateLimit(user.id, "register-player", 3, 600);
    const body = await req.json().catch(() => ({}));
    const requestedName = typeof body.display_name === "string" ? body.display_name.trim() : "";
    const displayName = (requestedName || user.user_metadata?.display_name || "Arena Player").trim().slice(0, 40);
    if (displayName.length < 2) return jsonResponse({ error: "Display name must be at least 2 characters." }, 400, origin);
    if (!user.email) return jsonResponse({ error: "Account email is unavailable." }, 400, origin);

    const admin = createAdminClient();
    const { data: tournament, error: tournamentError } = await admin
      .from("tournaments")
      .select("id,max_players,status")
      .eq("status", "registration_open")
      .order("created_at", { ascending: true })
      .limit(1)
      .maybeSingle();

    if (tournamentError) throw tournamentError;
    if (!tournament) return jsonResponse({ error: "Registration is not currently open." }, 409, origin);

    const { data: existing, error: existingError } = await admin
      .from("players").select("id").eq("id", user.id).maybeSingle();
    if (existingError) throw existingError;
    if (existing) return jsonResponse({ error: "This account is already registered. Sign in to your dashboard." }, 409, origin);

    // The database trigger locks the tournament row and enforces its capacity.
    const { data: player, error: insertError } = await admin
      .from("players")
      .insert({
        id: user.id,
        tournament_id: tournament.id,
        email: user.email,
        email_verified: true,
        display_name: displayName,
        status: "registered",
      })
      .select("id,display_name,status,tournament_id")
      .single();

    if (insertError) {
      if (insertError.code === "23505") return jsonResponse({ error: "This account is already registered." }, 409, origin);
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
            subject: "Welcome to Reevyexe Arena",
            html: `<p>Hello ${escapeHtml(displayName)},</p><p>Your Reevyexe Arena player registration is confirmed.</p><p>Sign in to your player dashboard to follow the tournament.</p>`,
          }),
        });
        emailSent = mail.ok;
      } catch { emailSent = false; }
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
