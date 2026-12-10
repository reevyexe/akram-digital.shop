CREATE OR REPLACE FUNCTION private.enforce_moderation_report_rate_limit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $$
DECLARE
 v_count integer;
BEGIN
 IF NEW.reported_by IS NULL THEN
  RAISE EXCEPTION 'A reporter identity is required.' USING ERRCODE='23514';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(NEW.reported_by::text,0));
 SELECT count(*) INTO v_count
 FROM public.moderation_reports
 WHERE reported_by=NEW.reported_by
   AND created_at >= clock_timestamp()-interval '10 minutes';
 IF v_count >= 5 THEN
  RAISE EXCEPTION 'Rate limit exceeded for moderation reports. Try again later.' USING ERRCODE='P0001';
 END IF;
 RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS moderation_reports_rate_limit ON public.moderation_reports;
CREATE TRIGGER moderation_reports_rate_limit
BEFORE INSERT ON public.moderation_reports
FOR EACH ROW EXECUTE FUNCTION private.enforce_moderation_report_rate_limit();

CREATE UNIQUE INDEX IF NOT EXISTS moderation_reports_one_active_report_per_reporter_target
ON public.moderation_reports(reported_by,content_type,content_id)
WHERE reported_by IS NOT NULL AND ai_status IN ('pending','actioned');

REVOKE ALL ON FUNCTION private.enforce_moderation_report_rate_limit() FROM PUBLIC,anon,authenticated;
