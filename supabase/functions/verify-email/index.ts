import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser, safeError } from "../_shared/http.ts";

// Supabase Auth owns the verification token lifecycle. This function verifies the
// authenticated JWT against Auth and synchronizes the verified state to the player row.
Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, origin);

  try {
    const user = await requireVerifiedUser(req);
    await enforceRateLimit(user.id, "verify-email", 10, 600);
    const admin = createAdminClient();
    const { error } = await admin
      .from("players")
      .update({ email_verified: true })
      .eq("id", user.id);

    if (error) throw error;
    return jsonResponse({ success: true, email_verified: true }, 200, origin);
  } catch (error) {
    const message = safeError(error);
    return jsonResponse({ error: message }, message.includes("Rate limit") ? 429 : 401, origin);
  }
});
