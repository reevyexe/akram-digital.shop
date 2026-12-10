-- Batch 6: harden evidence access and community write boundaries.

-- Both players in a fixture may inspect its private evidence; the uploader
-- segment remains enforced on upload, not on read.
DROP POLICY IF EXISTS "fixture participants and staff read evidence" ON storage.objects;
CREATE POLICY "fixture participants and staff read evidence"
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'arena-match-evidence'
  AND (
    private.is_arena_staff()
    OR EXISTS (
      SELECT 1
      FROM public.matches m
      WHERE m.id::text = split_part(storage.objects.name, '/', 1)
        AND (
          m.player_1 = (SELECT auth.uid())
          OR m.player_2 = (SELECT auth.uid())
        )
    )
  )
);

-- Prevent phantom reports that reference a path but no uploaded evidence object.
ALTER POLICY "participants can submit match reports"
ON public.match_reports
WITH CHECK (
  submitted_by = (SELECT auth.uid())
  AND private.can_post()
  AND status = 'pending'
  AND screenshot_path IS NOT NULL
  AND proposed_score_1 BETWEEN 0 AND 99
  AND proposed_score_2 BETWEEN 0 AND 99
  AND split_part(screenshot_path, '/', 1) = match_id::text
  AND split_part(screenshot_path, '/', 2) = submitted_by::text
  AND split_part(screenshot_path, '/', 3) <> ''
  AND split_part(screenshot_path, '/', 4) = ''
  AND EXISTS (
    SELECT 1
    FROM storage.objects o
    WHERE o.bucket_id = 'arena-match-evidence'
      AND o.name = match_reports.screenshot_path
  )
  AND EXISTS (
    SELECT 1
    FROM public.matches m
    WHERE m.id = match_reports.match_id
      AND m.status = 'scheduled'
      AND m.preparation_started_at IS NOT NULL
      AND m.result_deadline_at IS NOT NULL
      AND now() >= m.preparation_started_at + interval '12 hours'
      AND now() < m.result_deadline_at
      AND (
        m.player_1 = (SELECT auth.uid())
        OR m.player_2 = (SELECT auth.uid())
      )
      AND (
        (
          match_reports.proposed_score_1 <> match_reports.proposed_score_2
          AND match_reports.proposed_winner_player_id IS NULL
        )
        OR (
          match_reports.proposed_score_1 = match_reports.proposed_score_2
          AND (
            (m.stage = 'group' AND match_reports.proposed_winner_player_id IS NULL)
            OR (
              m.stage <> 'group'
              AND match_reports.proposed_winner_player_id IN (m.player_1, m.player_2)
            )
          )
        )
      )
  )
);

-- Serialize per-author community writes to enforce limits even for concurrent
-- direct Data API inserts.
CREATE OR REPLACE FUNCTION private.enforce_community_write_rate_limit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  actor_id uuid;
  cutoff timestamptz;
  max_rows integer;
  existing_rows bigint;
  lock_suffix text;
BEGIN
  IF TG_TABLE_NAME = 'community_posts' THEN
    actor_id := NEW.author_id;
    cutoff := now() - interval '10 minutes';
    max_rows := 5;
    lock_suffix := ':posts';
  ELSIF TG_TABLE_NAME = 'community_replies' THEN
    actor_id := NEW.author_id;
    cutoff := now() - interval '10 minutes';
    max_rows := 15;
    lock_suffix := ':replies';
  ELSIF TG_TABLE_NAME = 'community_polls' THEN
    actor_id := NEW.created_by;
    cutoff := now() - interval '1 hour';
    max_rows := 3;
    lock_suffix := ':polls';
  ELSE
    RAISE EXCEPTION 'Unsupported community rate-limit target.';
  END IF;

  IF actor_id IS NULL THEN
    RAISE EXCEPTION 'A community author is required.';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(actor_id::text || lock_suffix, 0)
  );

  IF TG_TABLE_NAME = 'community_posts' THEN
    SELECT count(*) INTO existing_rows
    FROM public.community_posts
    WHERE author_id = actor_id AND created_at >= cutoff;
  ELSIF TG_TABLE_NAME = 'community_replies' THEN
    SELECT count(*) INTO existing_rows
    FROM public.community_replies
    WHERE author_id = actor_id AND created_at >= cutoff;
  ELSE
    SELECT count(*) INTO existing_rows
    FROM public.community_polls
    WHERE created_by = actor_id AND created_at >= cutoff;
  END IF;

  IF existing_rows >= max_rows THEN
    RAISE EXCEPTION 'Community write rate limit exceeded. Try again later.'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.enforce_community_write_rate_limit()
FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS community_posts_write_rate_limit ON public.community_posts;
CREATE TRIGGER community_posts_write_rate_limit
BEFORE INSERT ON public.community_posts
FOR EACH ROW EXECUTE FUNCTION private.enforce_community_write_rate_limit();

DROP TRIGGER IF EXISTS community_replies_write_rate_limit ON public.community_replies;
CREATE TRIGGER community_replies_write_rate_limit
BEFORE INSERT ON public.community_replies
FOR EACH ROW EXECUTE FUNCTION private.enforce_community_write_rate_limit();

DROP TRIGGER IF EXISTS community_polls_write_rate_limit ON public.community_polls;
CREATE TRIGGER community_polls_write_rate_limit
BEFORE INSERT ON public.community_polls
FOR EACH ROW EXECUTE FUNCTION private.enforce_community_write_rate_limit();

ALTER TABLE public.moderation_reports
  ADD CONSTRAINT moderation_reports_reason_length_check
  CHECK (char_length(btrim(reason)) BETWEEN 1 AND 500);

ALTER TABLE public.community_poll_options
  ADD CONSTRAINT community_poll_options_sort_order_check
  CHECK (sort_order BETWEEN 0 AND 4);
