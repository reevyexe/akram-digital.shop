import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser, safeError } from "../_shared/http.ts";

// Supabase Auth owns the verification token lifecycle. This function verifies the
// authenticated JWT and active session through the shared helper before synchronizing
// the verified state to the player row. Redeploy this function with _shared/http.ts.
Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, origin);

  try {
    const user = await requireVerifiedUser(req);
    await enforceRateLimit(user.id, "verify-email", 10, 600);
    const admin = createAdminClient();
    const { data: updatedPlayer, error } = await admin
      .from("players")
      .update({ email_verified: true })
      .eq("id", user.id)
      .select("id")
      .maybeSingle();

    if (error) throw error;
    if (!updatedPlayer) {
      return jsonResponse({ error: "Player profile could not be found for this account." }, 404, origin);
    }
    return jsonResponse({ success: true, email_verified: true }, 200, origin);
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
    console.error("verify-email request failed", { status, error_name: errorName, error_code: errorCode });
    return jsonResponse({ error: status === 500 ? "Email verification could not be synchronized. Please try again." : message }, status, origin);
  }
});
