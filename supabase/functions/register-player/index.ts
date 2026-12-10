import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser, safeError, escapeHtml } from "../_shared/http.ts";

const RULES_VERSION = "arena-season-1-v1";
const INSTAGRAM_PROFILE = /^https:\/\/(www\.)?instagram\.com\/[A-Za-z0-9._]+\/?$/i;

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed." }, 405, origin);

  try {
    const user = await requireVerifiedUser(req);
    await enforceRateLimit(user.id, "register-player", 3, 600);
    const body = await req.json().catch(() => ({}));
    const displayName = typeof body.display_name === "string" ? body.display_name.trim().slice(0, 40) : "";
    const clubId = typeof body.club_id === "string" ? body.club_id : "";
    const instagramUrl = typeof body.instagram_url === "string" ? body.instagram_url.trim() : "";
    const accepted = body.rules_accepted === true;
    const rulesVersion = typeof body.rules_version === "string" ? body.rules_version : "";

    if (displayName.length < 2) return jsonResponse({ error: "Display name must be at least 2 characters." }, 400, origin);
    if (!user.email) return jsonResponse({ error: "Account email is unavailable." }, 400, origin);
    if (!clubId) return jsonResponse({ error: "Choose your base team." }, 400, origin);
    if (!INSTAGRAM_PROFILE.test(instagramUrl)) return jsonResponse({ error: "Enter a valid public Instagram profile link." }, 400, origin);
    if (!accepted || rulesVersion !== RULES_VERSION) {
      return jsonResponse({ error: "Read and accept the current tournament rules before registering." }, 400, origin);
    }

    const admin = createAdminClient();
    const { data: club, error: clubError } = await admin.from("clubs").select("id").eq("id", clubId).maybeSingle();
    if (clubError) throw clubError;
    if (!club) return jsonResponse({ error: "That base team selection is not valid." }, 400, origin);

    const { data: tournament, error: tournamentError } = await admin
      .from("tournaments").select("id,max_players,status")
      .eq("status", "registration_open").order("created_at", { ascending: true }).limit(1).maybeSingle();
    if (tournamentError) throw tournamentError;
    if (!tournament) return jsonResponse({ error: "Registration is not currently open." }, 409, origin);

    const { data: existing, error: existingError } = await admin.from("players").select("id").eq("id", user.id).maybeSingle();
    if (existingError) throw existingError;
    if (existing) return jsonResponse({ error: "This account is already registered. Sign in to view your player profile." }, 409, origin);

    const { data: player, error: insertError } = await admin.from("players").insert({
      id: user.id,
      tournament_id: tournament.id,
      email: user.email,
      email_verified: true,
      display_name: displayName,
      club_id: clubId,
      instagram_url: instagramUrl,
      rules_accepted_at: new Date().toISOString(),
      rules_version: RULES_VERSION,
      status: "registered"
    }).select("id,display_name,status,tournament_id,club_id,instagram_url,availability_status").single();

    if (insertError) {
      if (insertError.code === "23505") return jsonResponse({ error: "This account is already registered." }, 409, origin);
      if (insertError.code === "23514") return jsonResponse({ error: "The tournament is full or registration is closed." }, 409, origin);
      throw insertError;
    }

    // Player registration is the primary operation. This legacy profile row is optional;
    // do not leave a successfully registered player seeing a failed-registration response.
    let profileSynced = true;
    const { error: profileError } = await admin.from("player_profiles").upsert({
      user_id: user.id,
      preferred_club_id: clubId
    }, { onConflict: "user_id" });
    if (profileError) {
      profileSynced = false;
      console.error("register-player optional profile sync failed", {
        user_id: user.id,
        message: safeError(profileError).slice(0, 500)
      });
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
            html: `<p>Hello ${escapeHtml(displayName)},</p><p>Your Reevyexe Arena player account is registered.</p><p>Your selected base team is saved. The tournament draw and fixtures will appear in your Arena account when published.</p><p><a href="https://reevyexe.store/tournament/profile.html?id=${encodeURIComponent(user.id)}">View your player profile</a></p>`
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
      profile_synced: profileSynced,
      registration_limit: tournament.max_players,
      profile_url: "/tournament/profile.html?id=" + encodeURIComponent(user.id)
    }, 201, origin);
  } catch (error) {
    const message = safeError(error);
    const status = message.includes("Rate limit") ? 429
      : message === "Authentication required." || message === "Invalid or expired session." ? 401
      : message === "Verify your email before continuing." ? 403
      : 500;
    console.error("register-player request failed", { status, message: message.slice(0, 500) });
    return jsonResponse({ error: status === 500 ? "Registration could not be completed. Please try again." : message }, status, origin);
  }
});
