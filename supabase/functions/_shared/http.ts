import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { sessionIdFromValidatedJwt } from "./session.ts";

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

export async function requireVerifiedUser(req: Request) {
  const token = getBearerToken(req);
  if (!token) throw new Error("Authentication required.");
  const client = createUserClient(token);
  const { data, error } = await client.auth.getUser(token);
  if (error || !data.user) throw new Error("Invalid or expired session.");

  // getUser validates the JWT; only then trust its session_id claim. The admin
  // RPC checks that this exact Auth session still exists and has not expired.
  const sessionId = sessionIdFromValidatedJwt(token);
  if (!sessionId) throw new Error("Invalid or expired session.");
  const admin = createAdminClient();
  const { data: activeSession, error: activeSessionError } = await admin.rpc("is_active_auth_session", {
    p_session_id: sessionId,
    p_user_id: data.user.id
  });
  if (activeSessionError) {
    console.error("active session verification failed", {
      error_name: activeSessionError.name ?? "UnknownError",
      error_code: activeSessionError.code ?? "unknown"
    });
    throw new Error("Invalid or expired session.");
  }
  if (activeSession !== true) throw new Error("Invalid or expired session.");

  if (!data.user.email_confirmed_at) throw new Error("Verify your email before continuing.");
  return data.user;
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
