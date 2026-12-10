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

  try {
    const authHeader = req.headers.get("Authorization") || "";
    if (!authHeader.startsWith("Bearer ")) {
      return respond({ error: "Sign in to manage this account." }, 401, origin);
    }

    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anonKey || !serviceKey) throw new Error("Server configuration is incomplete.");

    const token = authHeader.slice(7);
    const verifier = createClient(url, anonKey, {
      global: { headers: { Authorization: `Bearer ${token}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await verifier.auth.getUser(token);
    if (authError || !authData.user) return respond({ error: "Your session is invalid. Sign in again." }, 401, origin);
    const caller = authData.user;

    const body = await req.json().catch(() => ({}));
    const targetId = typeof body.target_user_id === "string" && body.target_user_id.trim()
      ? body.target_user_id.trim()
      : caller.id;
    const confirmation = typeof body.confirm_display_name === "string"
      ? body.confirm_display_name.trim()
      : "";

    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: target, error: targetError } = await admin
      .from("players")
      .select("id,display_name")
      .eq("id", targetId)
      .maybeSingle();
    if (targetError) throw targetError;
    if (!target) return respond({ error: "That player profile no longer exists." }, 404, origin);
    if (!confirmation || confirmation !== target.display_name) {
      return respond({ error: "Type the player's exact display name to confirm deletion." }, 400, origin);
    }

    const deletingSomeoneElse = targetId !== caller.id;
    const { data: callerRole, error: callerRoleError } = await admin
      .from("tournament_admins")
      .select("role")
      .eq("user_id", caller.id)
      .maybeSingle();
    if (callerRoleError) throw callerRoleError;
    if (deletingSomeoneElse && callerRole?.role !== "owner") {
      return respond({ error: "Only the site owner can remove another player's account." }, 403, origin);
    }

    const { data: targetRole, error: targetRoleError } = await admin
      .from("tournament_admins")
      .select("role")
      .eq("user_id", targetId)
      .maybeSingle();
    if (targetRoleError) throw targetRoleError;
    if (targetRole) {
      return respond({ error: "Owner and administrator accounts are protected from profile deletion." }, 403, origin);
    }

    const { data: auditRows, error: auditError } = await admin
      .from("admin_audit_log")
      .select("id")
      .eq("admin_user_id", targetId)
      .limit(1);
    if (auditError) throw auditError;
    if (auditRows?.length) {
      return respond({ error: "This account has retained administrator audit records and cannot be deleted." }, 409, origin);
    }

    // Auth deletion cascades the player's profile. Match foreign keys preserve
    // tournament history by setting only the deleted player's ID to null.
    const { error: deleteError } = await admin.auth.admin.deleteUser(targetId);
    if (deleteError) {
      return respond({
        error: "The account could not be fully removed. It may still own uploaded files or have records that need review.",
      }, 409, origin);
    }

    return respond({
      success: true,
      deleted_user_id: targetId,
      self_deleted: !deletingSomeoneElse,
    }, 200, origin);
  } catch (_error) {
    return respond({ error: "Account deletion failed. Please try again or contact the site owner." }, 500, origin);
  }
});
