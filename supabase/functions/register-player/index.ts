import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser, safeError, escapeHtml } from "../_shared/http.ts";

function normalizeInstagramProfile(value: string): string | null {
  if (!value) return null;
  try {
    const url = new URL(value);
    if (url.protocol !== "https:" || url.username || url.password || url.port || !["instagram.com", "www.instagram.com"].includes(url.hostname.toLowerCase())) return null;
    const match = url.pathname.match(/^\/([A-Za-z0-9._]{1,30})\/?$/);
    if (!match) return null;
    return `https://www.instagram.com/${match[1]}/${url.search}`;
  } catch {
    return null;
  }
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed." }, 405, origin);

  try {
    const user = await requireVerifiedUser(req);
    // Bound abusive raw traffic separately; malformed form attempts do not consume
    // the stricter quota reserved for fully validated registration attempts.
    await enforceRateLimit(user.id, "register-player-attempt", 20, 600);
    const body = await req.json().catch(() => ({}));
    const displayName = typeof body.display_name === "string" ? body.display_name.trim().slice(0, 40) : "";
    const clubId = typeof body.club_id === "string" ? body.club_id : "";
    if (body.instagram_url !== undefined && body.instagram_url !== null && typeof body.instagram_url !== "string") {
      return jsonResponse({ error: "Instagram profile link must be a text URL or empty." }, 400, origin);
    }
    const rawInstagramUrl = typeof body.instagram_url === "string" ? body.instagram_url.trim() : "";
    const instagramUrl = normalizeInstagramProfile(rawInstagramUrl);
    const accepted = body.rules_accepted === true;
    const rulesVersion = typeof body.rules_version === "string" ? body.rules_version : "";

    if (displayName.length < 2) return jsonResponse({ error: "Display name must be at least 2 characters." }, 400, origin);
    if (!user.email) return jsonResponse({ error: "Account email is unavailable." }, 400, origin);
    if (!clubId) return jsonResponse({ error: "Choose your base team." }, 400, origin);
    if (!rawInstagramUrl) return jsonResponse({ error: "An Instagram profile link is required to register." }, 400, origin);
    if (!instagramUrl) return jsonResponse({ error: "Enter a valid public Instagram profile link." }, 400, origin);
    if (!accepted) {
      return jsonResponse({ error: "Read and accept the current tournament rules before registering." }, 400, origin);
    }

    const admin = createAdminClient();
    const { data: club, error: clubError } = await admin.from("clubs").select("id").eq("id", clubId).maybeSingle();
    if (clubError) throw clubError;
    if (!club) return jsonResponse({ error: "That base team selection is not valid." }, 400, origin);

    const { data: openTournament, error: openTournamentError } = await admin
      .from("tournaments").select("id,max_players,status,rules_version")
      .eq("status", "registration_open").order("created_at", { ascending: false }).limit(1).maybeSingle();
    if (openTournamentError) throw openTournamentError;
    let tournament: any = openTournament;
    if (!tournament) {
      const { data: closedTournament, error: closedTournamentError } = await admin
        .from("tournaments").select("id,max_players,status,rules_version")
        .eq("status", "registration_closed").order("created_at", { ascending: false }).limit(1).maybeSingle();
      if (closedTournamentError) throw closedTournamentError;
      tournament = closedTournament;
    }
    if (!tournament) return jsonResponse({ error: "Registration is not currently open and no pre-draw waiting list is available." }, 409, origin);
    if (!tournament.rules_version) {
      return jsonResponse({ error: "The current tournament rules version is not configured." }, 409, origin);
    }
    if (rulesVersion !== tournament.rules_version) {
      return jsonResponse({ error: "The tournament rules have changed. Refresh the page, review and accept the current rules, then register again." }, 409, origin);
    }

    const { data: existing, error: existingError } = await admin.from("players").select("id").eq("id", user.id).maybeSingle();
    if (existingError) throw existingError;
    if (existing) return jsonResponse({ error: "This account is already registered. Sign in to view your player profile." }, 409, origin);

    // Count only requests that passed field, club, tournament and duplicate-account validation.
    await enforceRateLimit(user.id, "register-player", 3, 600);

    // Keep player creation and profile creation in one database transaction.
    const { data: player, error: registrationError } = await admin.rpc("register_arena_player_atomic", {
      p_user_id: user.id,
      p_tournament_id: tournament.id,
      p_email: user.email,
      p_display_name: displayName,
      p_club_id: clubId,
      p_instagram_url: instagramUrl,
      p_rules_version: tournament.rules_version
    });

    if (registrationError) {
      if (registrationError.code === "23505") {
        return jsonResponse({ error: "This account is already registered." }, 409, origin);
      }
      if (registrationError.code === "23514") {
        const drawBlocked = typeof registrationError.message === "string"
          && registrationError.message.startsWith("Draw blocked:");
        return jsonResponse({
          error: drawBlocked
            ? registrationError.message
            : registrationError.message?.includes("waiting list")
              ? registrationError.message
              : "The tournament is full or registration is closed."
        }, 409, origin);
      }
      throw registrationError;
    }
    if (!player || typeof player.id !== "string" || player.id !== user.id) {
      throw new Error("Atomic registration returned no player record.");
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
            html: `<p>Hello ${escapeHtml(displayName)},</p><p>${player.status === "waitlisted" ? "Your Reevyexe Arena account has been added to the waiting list. Your place is not confirmed yet; the organiser will promote players if a tournament place becomes available." : "Your Reevyexe Arena player account is registered."}</p><p>Your selected base team is saved. ${player.status === "waitlisted" ? "You will receive an Arena notification if you are promoted." : "The tournament draw and fixtures will appear in your Arena account when published."}</p><p><a href="https://reevyexe.store/tournament/profile.html?id=${encodeURIComponent(user.id)}">View your player profile</a></p>`
          })
        });
        emailSent = mail.ok;
      } catch {
        emailSent = false;
      }
    }

    return jsonResponse({
      success: true,
      player,
      email_sent: emailSent,
      registration_limit: tournament.max_players,
      waitlisted: player.status === "waitlisted",
      profile_url: "/tournament/profile.html?id=" + encodeURIComponent(user.id)
    }, 201, origin);
  } catch (error) {
    const message = safeError(error);
    const status = message.includes("Rate limit") ? 429
      : message === "Authentication required." || message === "Invalid or expired session." ? 401
      : message === "Verify your email before continuing." ? 403
      : 500;
    const errorName = error instanceof Error ? error.name : "UnknownError";
    const errorCode = error && typeof error === "object" && "code" in error
      ? String((error as { code?: unknown }).code ?? "unknown")
      : "unknown";
    console.error("register-player request failed", { status, error_name: errorName, error_code: errorCode });
    return jsonResponse({ error: status === 500 ? "Registration could not be completed. Please try again." : message }, status, origin);
  }
});
