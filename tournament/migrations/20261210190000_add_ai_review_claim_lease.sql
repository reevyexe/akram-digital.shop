-- Give AI screenshot-review claims a lease so interrupted requests can recover.
-- A recent pending claim is treated as in progress; stale claims can be safely retried.
ALTER TABLE public.match_reports
  ADD COLUMN IF NOT EXISTS ai_review_started_at timestamptz;

COMMENT ON COLUMN public.match_reports.ai_review_started_at IS
  'Timestamp when an AI screenshot review claimed this report; stale claims may be retried after five minutes.';
