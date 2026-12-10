-- Permit trusted Edge Functions to query public views that call private helpers.
GRANT USAGE ON SCHEMA private TO service_role;
GRANT EXECUTE ON FUNCTION private.visible_instagram_url(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION private.community_poll_result_counts() TO service_role;
