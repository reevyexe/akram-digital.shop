import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const allowedOrigins = new Set([
  "https://reevyexe.store",
  "https://www.reevyexe.store",
  "https://reevyexe.github.io",
  "http://localhost:5500",
  "http://127.0.0.1:5500",
]);

function cors(origin: string | null): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": origin && allowedOrigins.has(origin) ? origin : "https://reevyexe.store",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}

function respond(body: Record<string, unknown>, status: number, origin: string | null) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors(origin), "Content-Type": "application/json; charset=utf-8" },
  });
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(origin) });
  if (req.method !== "POST") return respond({ error: "Method not allowed." }, 405, origin);

  let stage = "initialization";
  try {
    stage = "authentication";
    const authHeader = req.headers.get("Authorization") || "";
    if (!authHeader.startsWith("Bearer ")) {
      return respond({ error: "Sign in to manage this account." }, 401, origin);
    }

    stage = "configuration";
    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anonKey || !serviceKey) throw new Error("Server configuration is incomplete.");

    stage = "verify_session";
    const token = authHeader.slice(7);
    const verifier = createClient(url, anonKey, {
      global: { headers: { Authorization: `Bearer ${token}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await verifier.auth.getUser(token);
    if (authError || !authData.user) return respond({ error: "Your session is invalid. Sign in again." }, 401, origin);
    const caller = authData.user;

    stage = "verify_recent_identity";
    if (!caller.email_confirmed_at) {
      return respond({ error: "Verify your email before managing an account." }, 403, origin);
    }

    stage = "parse_request";
    const body = await req.json().catch(() => ({}));
    const targetId = typeof body.target_user_id === "string" && body.target_user_id.trim()
      ? body.target_user_id.trim()
      : caller.id;
    const confirmation = typeof body.confirm_display_name === "string"
      ? body.confirm_display_name.trim()
      : "";

    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(targetId)) {
      return respond({ error: "Choose a valid player account." }, 400, origin);
    }

    stage = "create_admin_client";
    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    stage = "rate_limit";
    const { data: rateAllowed, error: rateError } = await admin.rpc("consume_function_rate_limit", {
      p_user_id: caller.id, p_action: "manage-player-account", p_max_requests: 3, p_window_seconds: 600,
    });
    if (rateError) throw rateError;
    if (rateAllowed !== true) return respond({ error: "Too many account-management attempts. Please try again later." }, 429, origin);

    stage = "verify_recent_identity";
    // getUser(token) above validates the JWT signature and user with Supabase Auth.
    // Extract only its session_id claim, then check that exact Auth session's
    // created_at in Postgres. Account-wide last_sign_in_at can be changed by a
    // different device and is not suitable for this authorization decision.
    const tokenParts = token.split(".");
    if (tokenParts.length !== 3 || !tokenParts[1]) {
      return respond({ error: "For security, sign in again before deleting an account." }, 403, origin);
    }
    let sessionId: string | null = null;
    try {
      const encodedPayload = tokenParts[1].replace(/-/g, "+").replace(/_/g, "/");
      const paddedPayload = encodedPayload.padEnd(Math.ceil(encodedPayload.length / 4) * 4, "=");
      const claims = JSON.parse(atob(paddedPayload));
      sessionId = typeof claims.session_id === "string" ? claims.session_id : null;
    } catch {
      sessionId = null;
    }
    if (!sessionId || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(sessionId)) {
      return respond({ error: "For security, sign in again before deleting an account." }, 403, origin);
    }
    const { data: recentSession, error: recentSessionError } = await admin.rpc("is_recent_auth_session", {
      p_session_id: sessionId,
      p_user_id: caller.id,
      p_max_age_seconds: 600,
    });
    if (recentSessionError) throw recentSessionError;
    if (recentSession !== true) {
      return respond({ error: "For security, sign in again before deleting an account." }, 403, origin);
    }

    stage = "load_target_player";
    const { data: target, error: targetError } = await admin
      .from("players").select("id,display_name").eq("id", targetId).maybeSingle();
    if (targetError) throw targetError;
    if (!target) return respond({ error: "That player profile no longer exists." }, 404, origin);
    if (!confirmation || confirmation !== target.display_name) {
      return respond({ error: "Type the player's exact display name to confirm deletion." }, 400, origin);
    }

    const deletingSomeoneElse = targetId !== caller.id;
    stage = "check_caller_role";
    const { data: callerRole, error: callerRoleError } = await admin
      .from("tournament_admins").select("role").eq("user_id", caller.id).maybeSingle();
    if (callerRoleError) throw callerRoleError;
    if (deletingSomeoneElse && callerRole?.role !== "owner") {
      return respond({ error: "Only the site owner can remove another player's account." }, 403, origin);
    }

    stage = "protect_target_role";
    const { data: targetRole, error: targetRoleError } = await admin
      .from("tournament_admins").select("role").eq("user_id", targetId).maybeSingle();
    if (targetRoleError) throw targetRoleError;
    if (targetRole) {
      return respond({ error: "Owner and administrator accounts are protected from profile deletion." }, 403, origin);
    }

    stage = "check_audit_history";
    const { data: auditRows, error: auditError } = await admin
      .from("admin_audit_log").select("id").eq("admin_user_id", targetId).limit(1);
    if (auditError) throw auditError;
    if (auditRows?.length) {
      return respond({ error: "This account has retained administrator audit records and cannot be deleted." }, 409, origin);
    }

    if (!deletingSomeoneElse) {
      stage = "revoke_self_sessions";
      const { error: revokeError } = await verifier.auth.signOut();
      if (revokeError) {
        console.error("manage-player-account session revocation failed", {
          stage, code: revokeError.code ?? "unknown",
        });
        return respond({
          error: "Your sessions could not be revoked, so the account was not deleted. Please try again.",
        }, 503, origin);
      }
    }

    if (!deletingSomeoneElse) {
      stage = "revoke_self_sessions";
      const { error: revokeError } = await admin.auth.admin.signOut(token, "global");
      if (revokeError) {
        console.error("manage-player-account session revocation failed", {
          stage, code: revokeError.code ?? "unknown",
        });
        return respond({
          error: "Your sessions could not be revoked, so the account was not deleted. Please try again.",
        }, 503, origin);
      }
    }

    stage = "delete_auth_user";
    const { error: deleteError } = await admin.auth.admin.deleteUser(targetId);
    if (deleteError) {
      console.error("manage-player-account delete rejected", {
        stage, code: deleteError.code ?? "unknown",
      });
      return respond({
        error: "The account could not be fully removed. Related records may need review before deletion.",
      }, 409, origin);
    }

    return respond({ success: true, self_deleted: !deletingSomeoneElse }, 200, origin);
  } catch (error) {
    const errorName = error instanceof Error ? error.name : "UnknownError";
    const errorCode = error && typeof error === "object" && "code" in error
      ? String((error as { code?: unknown }).code ?? "unknown")
      : "unknown";
    // Keep internal diagnostics useful without logging database messages or exposing
    // internal execution stages to the caller.
    console.error("manage-player-account failed", { stage, errorName, errorCode });
    return respond({
      error: "Account deletion failed. Please try again or contact the site owner.",
    }, 500, origin);
  }
});
