-- Permit a player to submit a replacement report after an administrator rejects one.
-- Keep at most one pending report per player and fixture; retain rejected/approved history.
DO $guard$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.match_reports
    WHERE status = 'pending'
      AND submitted_by IS NOT NULL
    GROUP BY match_id, submitted_by
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'Cannot replace match report uniqueness: duplicate pending reports already exist.'
      USING ERRCODE = '23505';
  END IF;
END;
$guard$;

ALTER TABLE public.match_reports
  DROP CONSTRAINT IF EXISTS match_reports_match_id_submitted_by_key;

CREATE UNIQUE INDEX IF NOT EXISTS match_reports_one_pending_per_submitter_idx
  ON public.match_reports (match_id, submitted_by)
  WHERE status = 'pending';
