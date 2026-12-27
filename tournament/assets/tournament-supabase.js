// Supabase public browser configuration. Never place a service-role key in this file.
window.arenaSupabase = window.supabase.createClient(
  "https://pwghpvhuyxjfwvudvbwp.supabase.co",
  "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InB3Z2hwdmh1eXhqZnd2dWR2YndwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY3NTcyODEsImV4cCI6MjExMjMzMzI4MX0.xOuGOGqsWZCAAnL7IoDyGq9ArZLuRyRa1oF_NEG6vSI"
);


// Shared helpers for Arena pages.
window.arenaFunctionMessage = async function (error, fallback) {
  try {
    const response = error && error.context;
    if (response && typeof response.json === "function") {
      const body = await response.json();
      const message = body && (body.error || body.message);
      if (typeof message === "string" && message.trim()) return message.trim();
    }
  } catch (_) { /* Non-JSON or already-consumed response: use the safe fallback. */ }
  const own = error && typeof error.message === "string" ? error.message : "";
  if (own && !/non-2xx/i.test(own)) return own;
  return fallback || "The request could not be completed. Please try again.";
};

window.arenaCurrentTournament = async function (db, columns, priority) {
  const requested = String(columns || "id,name").split(",").map(value => value.trim()).filter(Boolean);
  const selectColumns = [...new Set([...requested, "status", "created_at"])].join(",");
  const { data, error } = await db.from("tournaments")
    .select(selectColumns)
    .neq("status", "draft")
    .order("created_at", { ascending: false })
    .limit(25);
  if (error) throw error;
  const order = priority || ["registration_open", "in_progress", "registration_closed", "completed", "cancelled"];
  const rank = status => {
    const index = order.indexOf(status);
    return index === -1 ? order.length : index;
  };
  return (data || []).slice().sort((a, b) =>
    rank(a.status) - rank(b.status) || new Date(b.created_at) - new Date(a.created_at)
  )[0] || null;
};
