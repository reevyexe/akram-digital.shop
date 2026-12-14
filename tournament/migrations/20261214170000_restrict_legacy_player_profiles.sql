-- The legacy favorite-card profile table is no longer used by the public Arena UI.
-- Keep self-service access for signed-in users, but stop exposing these fields anonymously
-- or allowing one authenticated player to read another player's legacy profile.
BEGIN;

REVOKE SELECT ON TABLE public.player_profiles FROM anon, PUBLIC;

DROP POLICY IF EXISTS "Public can read player profiles" ON public.player_profiles;

CREATE POLICY "Players can read own profile"
ON public.player_profiles
FOR SELECT
TO authenticated
USING (user_id = (SELECT auth.uid()));

COMMENT ON POLICY "Players can read own profile"
ON public.player_profiles
IS 'Legacy profile data is private to its owner; public player identity is served through the curated arena_player_directory view.';

COMMIT;
