import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const allowedOrigins = new Set([
  "https://reevyexe.store",
  "https://www.reevyexe.store",
  "https://reevyexe.github.io",
  "http://localhost:5500",
  "http://127.0.0.1:5500"
]);

export function corsHeaders(origin: string | null): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": origin && allowedOrigins.has(origin) ? origin : "https://reevyexe.store",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin"
  };
}

export function jsonResponse(body: Record<string, unknown>, status = 200, origin: string | null = null): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(origin), "Content-Type": "application/json; charset=utf-8" }
  });
}

export function handleOptions(req: Request): Response | null {
  if (req.method !== "OPTIONS") return null;
  return new Response("ok", { headers: corsHeaders(req.headers.get("origin")) });
}

function getBearerToken(req: Request): string | null {
  const value = req.headers.get("Authorization") || "";
  return value.startsWith("Bearer ") ? value.slice(7) : null;
}

function createUserClient(token: string) {
  return createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false }
  });
}

export function createAdminClient() {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!key) throw new Error("Server configuration is incomplete.");
  return createClient(Deno.env.get("SUPABASE_URL")!, key, {
    auth: { autoRefreshToken: false, persistSession: false }
  });
}

function getSessionIdFromVerifiedToken(token: string): string | null {
  const parts = token.split(".");
  if (parts.length !== 3 || !parts[1]) return null;
  try {
    const encodedPayload = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const paddedPayload = encodedPayload.padEnd(Math.ceil(encodedPayload.length / 4) * 4, "=");
    const claims = JSON.parse(atob(paddedPayload));
    const sessionId = typeof claims.session_id === "string" ? claims.session_id : "";
    return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(sessionId)
      ? sessionId
      : null;
  } catch {
    return null;
  }
}

export async function requireVerifiedUser(req: Request) {
  const token = getBearerToken(req);
  if (!token) throw new Error("Authentication required.");
  const client = createUserClient(token);
  const { data, error } = await client.auth.getUser(token);
  if (error || !data.user) throw new Error("Invalid or expired session.");

  // Auth.getUser validates the JWT and resolves the authoritative account.
  // Also require its exact session row to exist: a revoked refresh-token session
  // can otherwise leave an already-issued access JWT usable until expiry.
  const sessionId = getSessionIdFromVerifiedToken(token);
  if (!sessionId) throw new Error("Invalid or expired session.");
  const admin = createAdminClient();
  const { data: activeSession, error: sessionError } = await admin.rpc("is_active_auth_session", {
    p_session_id: sessionId,
    p_user_id: data.user.id,
  });
  if (sessionError || activeSession !== true) throw new Error("Invalid or expired session.");

  if (!data.user.email_confirmed_at) throw new Error("Verify your email before continuing.");
  return data.user;
}

export async function hasRecentAuthSession(req: Request, userId: string, admin = createAdminClient(), maxAgeSeconds = 600): Promise<boolean> {
  const token = getBearerToken(req);
  const sessionId = token ? getSessionIdFromVerifiedToken(token) : null;
  if (!sessionId) return false;
  const { data, error } = await admin.rpc("is_recent_auth_session", {
    p_session_id: sessionId,
    p_user_id: userId,
    p_max_age_seconds: maxAgeSeconds,
  });
  if (error) throw error;
  return data === true;
}

export async function enforceRateLimit(userId: string, action: string, maxRequests: number, windowSeconds: number) {
  const admin = createAdminClient();
  const { data, error } = await admin.rpc("consume_function_rate_limit", {
    p_user_id: userId, p_action: action, p_max_requests: maxRequests, p_window_seconds: windowSeconds
  });
  if (error) throw error;
  if (data !== true) throw new Error("Rate limit exceeded. Please wait before trying again.");
}

export function safeError(error: unknown): string {
  return error instanceof Error ? error.message : "Unexpected server error.";
}

export function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, (char) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  })[char]!);
}
