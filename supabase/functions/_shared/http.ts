import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const allowedOrigins = new Set([
  "https://reevyexe.store",
  "https://www.reevyexe.store",
  "https://reevyexe.github.io",
  "http://localhost:5500",
  "http://127.0.0.1:5500",
]);

export function corsHeaders(origin: string | null): Record<string, string> {
  const safeOrigin = origin && allowedOrigins.has(origin) ? origin : "https://reevyexe.store";
  return {
    "Access-Control-Allow-Origin": safeOrigin,
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}

export function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
  origin: string | null = null,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(origin), "Content-Type": "application/json; charset=utf-8" },
  });
}

export function handleOptions(req: Request): Response | null {
  if (req.method !== "OPTIONS") return null;
  return new Response("ok", { headers: corsHeaders(req.headers.get("origin")) });
}

export function getBearerToken(req: Request): string | null {
  const value = req.headers.get("Authorization") || "";
  return value.startsWith("Bearer ") ? value.slice(7) : null;
}

export function createUserClient(token: string) {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: `Bearer ${token}` } }, auth: { persistSession: false } },
  );
}

export function createAdminClient() {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!key) throw new Error("Server configuration is incomplete");
  return createClient(Deno.env.get("SUPABASE_URL")!, key, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
}

export async function requireVerifiedUser(req: Request) {
  const token = getBearerToken(req);
  if (!token) throw new Error("Authentication required");
  const client = createUserClient(token);
  const { data, error } = await client.auth.getUser(token);
  if (error || !data.user) throw new Error("Invalid or expired session");
  if (!data.user.email_confirmed_at) throw new Error("Verify your email before continuing");
  return data.user;
}

export async function requireAdmin(userId: string, roles = ["owner", "admin", "referee"]) {
  const admin = createAdminClient();
  const { data, error } = await admin
    .from("tournament_admins")
    .select("role")
    .eq("user_id", userId)
    .maybeSingle();
  if (error || !data || !roles.includes(data.role)) throw new Error("Administrator permission required");
  return data.role as string;
}

export function safeError(error: unknown): string {
  return error instanceof Error ? error.message : "Unexpected server error";
}

export async function enforceRateLimit(userId: string, action: string, maxRequests: number, windowSeconds: number) {
  const admin = createAdminClient();
  const { data, error } = await admin.rpc("consume_function_rate_limit", {
    p_user_id: userId,
    p_action: action,
    p_max_requests: maxRequests,
    p_window_seconds: windowSeconds,
  });
  if (error) throw error;
  if (data !== true) throw new Error("Rate limit exceeded. Please wait before trying again.");
}
