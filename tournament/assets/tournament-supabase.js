// Public browser configuration only. The anon key is safe to expose when RLS is enabled.
window.REevyexeTournamentConfig = Object.freeze({
  url: "https://pwghpvhuyxjfwvudvbwp.supabase.co",
  anonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InB3Z2hwdmh1eXhqZnd2dWR2YndwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY3NTcyODEsImV4cCI6MjExMjMzMzI4MX0.xOuGOGqsWZCAAnL7IoDyGq9ArZLuRyRa1oF_NEG6vSI"
});
window.arenaSupabase = window.supabase.createClient(
  window.REevyexeTournamentConfig.url,
  window.REevyexeTournamentConfig.anonKey
);
