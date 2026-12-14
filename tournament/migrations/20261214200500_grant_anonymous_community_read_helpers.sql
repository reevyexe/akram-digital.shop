-- These helpers are referenced by policies and the public aggregate poll-results view.
-- Both are SECURITY DEFINER with an empty search_path:
-- is_arena_admin() returns only a boolean, and the poll helper returns
-- aggregate counts for public community polls and published official polls.
GRANT EXECUTE ON FUNCTION private.is_arena_admin() TO anon;
GRANT EXECUTE ON FUNCTION private.community_poll_result_counts() TO anon;
