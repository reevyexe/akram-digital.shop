-- This migration follows the team-power grants already merged into main.
-- Make the Arena directory obey caller permissions and player visibility RLS.
ALTER VIEW public.arena_player_directory SET (security_invoker = true);
GRANT SELECT (team_power) ON TABLE public.archived_players TO anon, authenticated;

-- Keep active-session enforcement restrictive; a permissive ALL policy would
-- otherwise OR with the public-profile policy and expose every player row.
DROP POLICY IF EXISTS "require_active_auth_session" ON public.players;
CREATE POLICY "require_active_auth_session"
  ON public.players
  AS RESTRICTIVE
  FOR ALL
  TO authenticated
  USING (private.has_active_session())
  WITH CHECK (private.has_active_session());

-- Players retain access to their own row; banned accounts are not public.
DROP POLICY IF EXISTS "read own or public player profile" ON public.players;
CREATE POLICY "read own or public player profile"
  ON public.players
  FOR SELECT
  TO anon, authenticated
  USING (
    id = (SELECT auth.uid())
    OR (
      status IN ('registered', 'active', 'waitlisted')
      AND is_banned IS FALSE
    )
  );
