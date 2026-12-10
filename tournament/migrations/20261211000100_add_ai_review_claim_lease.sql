-- Give AI screenshot-review claims a lease so interrupted requests can recover.
-- A recent pending claim is treated as in progress; stale claims can be safely retried.
ALTER TABLE public.match_reports
  ADD COLUMN IF NOT EXISTS ai_review_started_at timestamptz;

COMMENT ON COLUMN public.match_reports.ai_review_started_at IS
  'Timestamp when an AI screenshot review claimed this report; stale claims may be retried after five minutes.';

CREATE OR REPLACE FUNCTION public.claim_arena_ai_review(p_report_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  claimed boolean := false;
BEGIN
  UPDATE public.match_reports
  SET ai_review_status = 'pending',
      ai_review_started_at = statement_timestamp(),
      ai_review_notes = 'AI visual review is in progress. Administrator approval is still required.'
  WHERE id = p_report_id
    AND status = 'pending'
    AND (
      ai_review_status = 'not_configured'
      OR (
        ai_review_status = 'pending'
        AND (
          ai_review_started_at IS NULL
          OR ai_review_started_at < statement_timestamp() - interval '5 minutes'
        )
      )
    )
  RETURNING true INTO claimed;

  RETURN coalesce(claimed, false);
END;
$function$;

REVOKE ALL ON FUNCTION public.claim_arena_ai_review(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_arena_ai_review(uuid) TO service_role;
