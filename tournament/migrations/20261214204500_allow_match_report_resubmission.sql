-- A rejected report must not permanently lock the same player out of resubmitting.
-- The separate partial unique index on pending reports continues to prevent concurrent submissions.
DROP INDEX IF EXISTS public.match_reports_match_id_submitted_by_key;
