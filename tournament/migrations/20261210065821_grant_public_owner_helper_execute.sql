-- RLS policies used by public reads call this boolean helper; it reveals no user data.
GRANT EXECUTE ON FUNCTION private.is_arena_admin() TO anon, authenticated;
