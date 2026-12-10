-- Fix the Instagram URL constraint so valid profile links pass registration
-- and profile updates while non-Instagram schemes remain rejected.
ALTER TABLE public.players
  DROP CONSTRAINT IF EXISTS players_instagram_url_check;

ALTER TABLE public.players
  ADD CONSTRAINT players_instagram_url_check
  CHECK (
    instagram_url IS NULL
    OR instagram_url ~* '^https://(www\.)?instagram\.com/[A-Za-z0-9._]+/?$'
  );
