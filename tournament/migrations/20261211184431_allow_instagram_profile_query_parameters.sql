-- Keep Instagram tracking/query parameters on valid profile URLs.
-- Registration and profile editing preserve the supplied query string, so the
-- database constraint must allow it while continuing to reject unsafe hosts,
-- schemes, and extra path segments.
ALTER TABLE public.players
  DROP CONSTRAINT IF EXISTS players_instagram_url_check;

ALTER TABLE public.players
  ADD CONSTRAINT players_instagram_url_check
  CHECK (
    instagram_url IS NULL
    OR instagram_url ~* $regex$^https://(www\.)?instagram\.com/[A-Za-z0-9._]{1,30}/?(\?[A-Za-z0-9._~!$&'()*+,;=:@%/?-]*)?$$regex$
  );
