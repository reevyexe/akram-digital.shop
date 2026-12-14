-- Let each player hide their tactical identity without removing their saved setup.
ALTER TABLE public.player_tactical_profiles
  ADD COLUMN IF NOT EXISTS is_public boolean NOT NULL DEFAULT true;

DROP POLICY IF EXISTS "Public can read player tactical profiles"
  ON public.player_tactical_profiles;
DROP POLICY IF EXISTS "Players can read visible tactical profiles"
  ON public.player_tactical_profiles;

CREATE POLICY "Players can read visible tactical profiles"
  ON public.player_tactical_profiles
  FOR SELECT
  USING (
    is_public IS TRUE
    OR user_id = (SELECT auth.uid())
  );
