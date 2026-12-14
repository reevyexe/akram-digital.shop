-- Public-read RLS policies call these hardened helpers for anonymous visitors.
-- The owner helper returns only a boolean; the poll helper returns aggregate counts.
GRANT EXECUTE ON FUNCTION private.is_arena_admin() TO anon;
GRANT EXECUTE ON FUNCTION private.community_poll_result_counts() TO anon;
