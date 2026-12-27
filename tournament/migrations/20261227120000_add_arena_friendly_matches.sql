-- Isolated pre-tournament friendly matches and screenshot review.
-- Friendly records never enter the official matches table or tournament standings.

CREATE TABLE public.friendly_matches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
  round_number integer NOT NULL CHECK (round_number > 0),
  player_1 uuid REFERENCES public.players(id) ON DELETE SET NULL,
  player_2 uuid REFERENCES public.players(id) ON DELETE SET NULL,
  player_1_name_snapshot text NOT NULL,
  player_2_name_snapshot text NOT NULL,
  player_1_base_team_snapshot text,
  player_2_base_team_snapshot text,
  status text NOT NULL DEFAULT 'scheduled'
    CHECK (status IN ('scheduled','reported','confirmed','cancelled')),
  score_1 integer,
  score_2 integer,
  reported_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  scheduled_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  preparation_started_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  result_deadline_at timestamptz NOT NULL DEFAULT (statement_timestamp() + interval '36 hours'),
  screenshot_submitted_at timestamptz,
  confirmed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT friendly_matches_distinct_players CHECK (player_1 IS NULL OR player_2 IS NULL OR player_1<>player_2),
  CONSTRAINT friendly_matches_score_pair_check CHECK (
    (score_1 IS NULL AND score_2 IS NULL)
    OR (score_1 IS NOT NULL AND score_2 IS NOT NULL AND score_1 BETWEEN 0 AND 99 AND score_2 BETWEEN 0 AND 99)
  )
);

CREATE OR REPLACE FUNCTION private.enforce_friendly_match_player_tournament()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.player_1 IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.players p WHERE p.id=NEW.player_1 AND p.tournament_id=NEW.tournament_id
  ) THEN
    RAISE EXCEPTION 'Friendly player 1 must belong to the selected tournament.' USING ERRCODE='23514';
  END IF;
  IF NEW.player_2 IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.players p WHERE p.id=NEW.player_2 AND p.tournament_id=NEW.tournament_id
  ) THEN
    RAISE EXCEPTION 'Friendly player 2 must belong to the selected tournament.' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION private.enforce_friendly_match_player_tournament() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER friendly_matches_validate_player_tournament
  BEFORE INSERT OR UPDATE OF tournament_id,player_1,player_2 ON public.friendly_matches
  FOR EACH ROW EXECUTE FUNCTION private.enforce_friendly_match_player_tournament();

CREATE INDEX friendly_matches_tournament_round_idx
  ON public.friendly_matches(tournament_id,round_number,created_at);
CREATE INDEX friendly_matches_pending_idx
  ON public.friendly_matches(tournament_id,created_at)
  WHERE status IN ('scheduled','reported');
CREATE UNIQUE INDEX friendly_matches_player_1_open_idx
  ON public.friendly_matches(player_1) WHERE status IN ('scheduled','reported') AND player_1 IS NOT NULL;
CREATE UNIQUE INDEX friendly_matches_player_2_open_idx
  ON public.friendly_matches(player_2) WHERE status IN ('scheduled','reported') AND player_2 IS NOT NULL;

CREATE TABLE public.friendly_match_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  match_id uuid NOT NULL REFERENCES public.friendly_matches(id) ON DELETE CASCADE,
  submitted_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  proposed_score_1 integer NOT NULL CHECK (proposed_score_1 BETWEEN 0 AND 99),
  proposed_score_2 integer NOT NULL CHECK (proposed_score_2 BETWEEN 0 AND 99),
  screenshot_path text NOT NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  submitted_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  ai_review_status text NOT NULL DEFAULT 'not_configured'
    CHECK (ai_review_status IN ('not_configured','pending','clear','uncertain','flagged')),
  ai_review_notes text,
  ai_review_started_at timestamptz,
  ai_processing_consent_at timestamptz,
  ai_processing_consent_version text,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT friendly_match_reports_ai_consent_pair_check CHECK (
    (ai_processing_consent_at IS NULL AND ai_processing_consent_version IS NULL)
    OR (ai_processing_consent_at IS NOT NULL AND ai_processing_consent_version='2026-12-27-v1')
  )
);

CREATE TABLE public.friendly_match_ai_consents (
  match_id uuid NOT NULL REFERENCES public.friendly_matches(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  consent_version text NOT NULL CHECK (consent_version='2026-12-27-v1'),
  consented_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  PRIMARY KEY(match_id,user_id)
);
CREATE INDEX friendly_match_ai_consents_user_idx ON public.friendly_match_ai_consents(user_id,match_id);
CREATE UNIQUE INDEX friendly_match_reports_one_pending_idx
  ON public.friendly_match_reports(match_id) WHERE status='pending';
CREATE INDEX friendly_match_reports_pending_created_idx
  ON public.friendly_match_reports(created_at) WHERE status='pending';

ALTER TABLE public.friendly_matches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friendly_match_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friendly_match_ai_consents ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.friendly_matches,public.friendly_match_reports,public.friendly_match_ai_consents FROM anon,authenticated;
GRANT SELECT ON TABLE public.friendly_matches,public.friendly_match_reports,public.friendly_match_ai_consents TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON TABLE public.friendly_matches,public.friendly_match_reports,public.friendly_match_ai_consents TO service_role;
GRANT INSERT (match_id,submitted_by,proposed_score_1,proposed_score_2,screenshot_path,ai_processing_consent_version)
  ON public.friendly_match_reports TO authenticated;
GRANT SELECT (id,match_id,submitted_by,proposed_score_1,proposed_score_2,screenshot_path,status,reviewed_by,reviewed_at,submitted_at,ai_review_status,ai_review_notes,ai_processing_consent_version,created_at)
  ON public.friendly_match_reports TO authenticated;

CREATE POLICY friendly_matches_participants_read
  ON public.friendly_matches FOR SELECT TO authenticated
  USING (
    player_1=(SELECT auth.uid())
    OR player_2=(SELECT auth.uid())
    OR EXISTS (SELECT 1 FROM public.tournament_admins a WHERE a.user_id=(SELECT auth.uid()) AND a.role='owner')
  );

CREATE POLICY friendly_match_reports_participants_read
  ON public.friendly_match_reports FOR SELECT TO authenticated
  USING (
    submitted_by=(SELECT auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.friendly_matches m
      WHERE m.id=friendly_match_reports.match_id
        AND (m.player_1=(SELECT auth.uid()) OR m.player_2=(SELECT auth.uid()))
    )
    OR EXISTS (SELECT 1 FROM public.tournament_admins a WHERE a.user_id=(SELECT auth.uid()) AND a.role='owner')
  );

CREATE POLICY friendly_match_reports_participant_insert
  ON public.friendly_match_reports FOR INSERT TO authenticated
  WITH CHECK (
    submitted_by=(SELECT auth.uid())
    AND private.can_post()
    AND status='pending'
    AND screenshot_path IS NOT NULL
    AND split_part(screenshot_path,'/',1)=match_id::text
    AND split_part(screenshot_path,'/',2)=submitted_by::text
    AND split_part(screenshot_path,'/',3)<>''
    AND split_part(screenshot_path,'/',4)=''
    AND EXISTS (
      SELECT 1 FROM storage.objects o
      WHERE o.bucket_id='arena-friendly-evidence' AND o.name=friendly_match_reports.screenshot_path
    )
    AND EXISTS (
      SELECT 1 FROM public.friendly_matches m
      WHERE m.id=friendly_match_reports.match_id
        AND m.status='scheduled'
        AND m.preparation_started_at IS NOT NULL
        AND m.result_deadline_at IS NOT NULL
        AND statement_timestamp()>=m.preparation_started_at
        AND statement_timestamp()<m.result_deadline_at
        AND EXISTS (
          SELECT 1 FROM public.tournaments t
          WHERE t.id=m.tournament_id
            AND t.status IN ('registration_open','registration_closed')
            AND (t.scheduled_start_at IS NULL OR statement_timestamp()<t.scheduled_start_at)
        )
        AND (m.player_1=(SELECT auth.uid()) OR m.player_2=(SELECT auth.uid()))
        AND (
          (friendly_match_reports.proposed_score_1=friendly_match_reports.proposed_score_2)
          OR (friendly_match_reports.proposed_score_1>friendly_match_reports.proposed_score_2 AND m.player_1=(SELECT auth.uid()))
          OR (friendly_match_reports.proposed_score_2>friendly_match_reports.proposed_score_1 AND m.player_2=(SELECT auth.uid()))
        )
    )
  );

CREATE POLICY friendly_match_ai_consents_participant_read
  ON public.friendly_match_ai_consents FOR SELECT TO authenticated
  USING (
    user_id=(SELECT auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.friendly_matches m
      WHERE m.id=friendly_match_ai_consents.match_id
        AND (m.player_1=(SELECT auth.uid()) OR m.player_2=(SELECT auth.uid()))
    )
    OR EXISTS (SELECT 1 FROM public.tournament_admins a WHERE a.user_id=(SELECT auth.uid()) AND a.role='owner')
  );

CREATE POLICY friendly_match_ai_consents_active_session
  ON public.friendly_match_ai_consents AS RESTRICTIVE FOR ALL TO authenticated
  USING (private.has_active_session())
  WITH CHECK (private.has_active_session());

CREATE POLICY friendly_matches_active_session
  ON public.friendly_matches AS RESTRICTIVE FOR ALL TO authenticated
  USING (private.has_active_session())
  WITH CHECK (private.has_active_session());
CREATE POLICY friendly_match_reports_active_session
  ON public.friendly_match_reports AS RESTRICTIVE FOR ALL TO authenticated
  USING (private.has_active_session())
  WITH CHECK (private.has_active_session());

INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
VALUES('arena-friendly-evidence','arena-friendly-evidence',false,10485760,ARRAY['image/jpeg','image/png','image/webp'])
ON CONFLICT(id) DO NOTHING;

CREATE POLICY friendly_match_evidence_read
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id='arena-friendly-evidence'
    AND (
      EXISTS (SELECT 1 FROM public.tournament_admins a WHERE a.user_id=(SELECT auth.uid()) AND a.role='owner')
      OR EXISTS (
        SELECT 1 FROM public.friendly_matches m
        WHERE m.id::text=split_part(storage.objects.name,'/',1)
          AND (m.player_1=(SELECT auth.uid()) OR m.player_2=(SELECT auth.uid()))
      )
    )
  );

CREATE OR REPLACE FUNCTION private.can_upload_friendly_evidence(p_name text,p_user_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  match_id uuid;
  existing_count integer;
BEGIN
  IF p_user_id IS NULL
     OR split_part(p_name,'/',2) IS DISTINCT FROM p_user_id::text
     OR split_part(p_name,'/',3)=''
     OR split_part(p_name,'/',4)<>'' THEN
    RETURN false;
  END IF;
  BEGIN
    match_id:=split_part(p_name,'/',1)::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
    RETURN false;
  END;
  PERFORM pg_advisory_xact_lock(hashtextextended(match_id::text||':'||p_user_id::text,0));
  SELECT count(*) INTO existing_count
  FROM storage.objects o
  WHERE o.bucket_id='arena-friendly-evidence'
    AND split_part(o.name,'/',1)=match_id::text
    AND split_part(o.name,'/',2)=p_user_id::text;
  RETURN existing_count<3;
END;
$function$;
REVOKE ALL ON FUNCTION private.can_upload_friendly_evidence(text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.can_upload_friendly_evidence(text,uuid) TO authenticated;

CREATE POLICY friendly_match_evidence_upload
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id='arena-friendly-evidence'
    AND private.can_post()
    AND private.can_upload_friendly_evidence(name,(SELECT auth.uid()))
    AND EXISTS (
      SELECT 1 FROM public.friendly_matches m
      WHERE m.id::text=split_part(storage.objects.name,'/',1)
        AND m.status='scheduled'
        AND statement_timestamp()>=m.preparation_started_at
        AND statement_timestamp()<m.result_deadline_at
        AND EXISTS (
          SELECT 1 FROM public.tournaments t
          WHERE t.id=m.tournament_id
            AND t.status IN ('registration_open','registration_closed')
            AND (t.scheduled_start_at IS NULL OR statement_timestamp()<t.scheduled_start_at)
        )
        AND (m.player_1=(SELECT auth.uid()) OR m.player_2=(SELECT auth.uid()))
    )
  );

CREATE POLICY friendly_match_evidence_remove_unlinked
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id='arena-friendly-evidence'
    AND private.has_active_session()
    AND split_part(name,'/',2)=(SELECT auth.uid())::text
    AND split_part(name,'/',3)<>''
    AND split_part(name,'/',4)=''
    AND EXISTS (
      SELECT 1 FROM public.friendly_matches m
      WHERE m.id::text=split_part(storage.objects.name,'/',1)
        AND (m.player_1=(SELECT auth.uid()) OR m.player_2=(SELECT auth.uid()))
    )
    AND NOT EXISTS (SELECT 1 FROM public.friendly_match_reports r WHERE r.screenshot_path=storage.objects.name)
  );

CREATE POLICY friendly_evidence_active_session
  ON storage.objects AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    bucket_id<>'arena-friendly-evidence' OR private.has_active_session()
  )
  WITH CHECK (
    bucket_id<>'arena-friendly-evidence' OR private.has_active_session()
  );

CREATE OR REPLACE FUNCTION private.cap_friendly_deadlines_at_tournament_start()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.scheduled_start_at IS NOT NULL
     AND NEW.scheduled_start_at IS DISTINCT FROM OLD.scheduled_start_at THEN
    UPDATE public.friendly_matches
    SET result_deadline_at=least(result_deadline_at,NEW.scheduled_start_at)
    WHERE tournament_id=NEW.id
      AND status='scheduled'
      AND result_deadline_at>NEW.scheduled_start_at;
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION private.cap_friendly_deadlines_at_tournament_start() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER tournaments_cap_friendly_deadlines
  AFTER UPDATE OF scheduled_start_at ON public.tournaments
  FOR EACH ROW EXECUTE FUNCTION private.cap_friendly_deadlines_at_tournament_start();

CREATE OR REPLACE FUNCTION private.lock_friendly_report_submission_window()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  fixture public.friendly_matches%ROWTYPE;
  tournament_row public.tournaments%ROWTYPE;
  submitted_at timestamptz;
BEGIN
  SELECT * INTO fixture FROM public.friendly_matches WHERE id=NEW.match_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'This friendly match is no longer accepting screenshots.' USING ERRCODE='23514';
  END IF;
  SELECT * INTO tournament_row FROM public.tournaments WHERE id=fixture.tournament_id;
  submitted_at:=clock_timestamp();
  IF tournament_row.status NOT IN ('registration_open','registration_closed')
     OR (tournament_row.scheduled_start_at IS NOT NULL AND submitted_at>=tournament_row.scheduled_start_at)
     OR fixture.status IS DISTINCT FROM 'scheduled'
     OR fixture.preparation_started_at IS NULL
     OR fixture.result_deadline_at IS NULL
     OR submitted_at<fixture.preparation_started_at
     OR submitted_at>=fixture.result_deadline_at
     OR (NEW.submitted_by IS DISTINCT FROM fixture.player_1 AND NEW.submitted_by IS DISTINCT FROM fixture.player_2) THEN
    RAISE EXCEPTION 'This friendly match is outside its screenshot-submission window.' USING ERRCODE='23514';
  END IF;
  IF NEW.proposed_score_1>NEW.proposed_score_2 AND NEW.submitted_by IS DISTINCT FROM fixture.player_1 THEN
    RAISE EXCEPTION 'The winner must submit the friendly match screenshot.' USING ERRCODE='23514';
  END IF;
  IF NEW.proposed_score_2>NEW.proposed_score_1 AND NEW.submitted_by IS DISTINCT FROM fixture.player_2 THEN
    RAISE EXCEPTION 'The winner must submit the friendly match screenshot.' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION private.enforce_friendly_report_ai_consent()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP='INSERT' THEN
    IF NEW.ai_processing_consent_version IS NULL THEN
      IF NEW.ai_processing_consent_at IS NOT NULL THEN
        RAISE EXCEPTION 'AI consent timestamp cannot be supplied without consent.' USING ERRCODE='23514';
      END IF;
      NEW.submitted_at:=statement_timestamp();
      RETURN NEW;
    END IF;
    IF NEW.ai_processing_consent_version IS DISTINCT FROM '2026-12-27-v1' THEN
      RAISE EXCEPTION 'Unsupported AI evidence-processing consent version.' USING ERRCODE='23514';
    END IF;
    NEW.submitted_at:=statement_timestamp();
    NEW.ai_processing_consent_at:=statement_timestamp();
    RETURN NEW;
  END IF;
  IF NEW.ai_processing_consent_version IS DISTINCT FROM OLD.ai_processing_consent_version
     OR NEW.ai_processing_consent_at IS DISTINCT FROM OLD.ai_processing_consent_at
     OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at THEN
    RAISE EXCEPTION 'AI consent and submission timestamps are immutable.' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION private.on_friendly_report_submitted()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE fixture public.friendly_matches%ROWTYPE;
BEGIN
  UPDATE public.friendly_matches
  SET status='reported',reported_by=NEW.submitted_by,screenshot_submitted_at=NEW.submitted_at
  WHERE id=NEW.match_id AND status='scheduled'
  RETURNING * INTO fixture;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Friendly match state changed during screenshot submission.' USING ERRCODE='23514';
  END IF;
  INSERT INTO public.admin_inbox(category,title,body,reference_id)
  VALUES('screenshot_review','Friendly match screenshot needs review',
    'A player submitted friendly-match evidence. Review the screenshot; friendly results never affect tournament standings.',
    NEW.match_id);
  INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
  SELECT participant_id,'friendly_evidence_submitted','Friendly screenshot submitted',
    'Your friendly-match screenshot was submitted and is awaiting administrator review.',
    '/tournament/friendly.html',NEW.match_id
  FROM (SELECT fixture.player_1 AS participant_id UNION SELECT fixture.player_2) participants
  WHERE participant_id IS NOT NULL;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.lock_friendly_report_submission_window() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION private.enforce_friendly_report_ai_consent() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION private.on_friendly_report_submitted() FROM PUBLIC,anon,authenticated;

CREATE TRIGGER lock_friendly_report_submission_window
  BEFORE INSERT ON public.friendly_match_reports
  FOR EACH ROW EXECUTE FUNCTION private.lock_friendly_report_submission_window();
CREATE TRIGGER enforce_friendly_report_ai_consent
  BEFORE INSERT OR UPDATE ON public.friendly_match_reports
  FOR EACH ROW EXECUTE FUNCTION private.enforce_friendly_report_ai_consent();
CREATE TRIGGER friendly_match_reports_after_submit
  AFTER INSERT ON public.friendly_match_reports
  FOR EACH ROW EXECUTE FUNCTION private.on_friendly_report_submitted();

CREATE OR REPLACE FUNCTION public.generate_arena_friendly_round(p_admin_id uuid,p_tournament_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  t public.tournaments%ROWTYPE;
  player_ids uuid[];
  player_count integer;
  round_no integer;
  i integer;
  p1 uuid;
  p2 uuid;
  p1_name text;
  p2_name text;
  p1_team text;
  p2_team text;
  created_count integer:=0;
  expired_count integer:=0;
  created_id uuid;
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.tournament_admins WHERE user_id=p_admin_id AND role='owner') THEN
    RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501';
  END IF;
  SELECT * INTO t FROM public.tournaments WHERE id=p_tournament_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success',false,'status',404,'message','Tournament not found.');
  END IF;
  IF t.status NOT IN ('registration_open','registration_closed')
     OR (t.scheduled_start_at IS NOT NULL AND t.scheduled_start_at<=clock_timestamp()) THEN
    RETURN jsonb_build_object('success',false,'status',409,'message','Friendly rounds are only available while the tournament is waiting to start.');
  END IF;

  WITH expired AS (
    UPDATE public.friendly_matches
    SET status='cancelled'
    WHERE tournament_id=t.id AND status='scheduled'
      AND result_deadline_at<=clock_timestamp()
    RETURNING id,player_1,player_2
  ), expired_notifications AS (
    INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
    SELECT participant_id,'friendly_match_expired','Friendly match expired',
      'The friendly match submission window expired without a result. You can be paired again in a future round.',
      '/tournament/friendly.html',e.id
    FROM expired e
    CROSS JOIN LATERAL (VALUES(e.player_1),(e.player_2)) v(participant_id)
    WHERE participant_id IS NOT NULL
    RETURNING id
  )
  SELECT count(*) INTO expired_count FROM expired;

  SELECT array_agg(p.id ORDER BY random()) INTO player_ids
  FROM public.players p
  WHERE p.tournament_id=t.id
    AND p.status IN ('registered','active')
    AND p.email_verified IS TRUE
    AND p.club_id IS NOT NULL
    AND p.rules_accepted_at IS NOT NULL
    AND p.rules_version IS NOT DISTINCT FROM t.rules_version
    AND coalesce(p.is_banned,false)=false
    AND NOT EXISTS (
      SELECT 1 FROM public.friendly_matches f
      WHERE f.tournament_id=t.id
        AND f.status IN ('scheduled','reported')
        AND p.id IN (f.player_1,f.player_2)
    );
  player_count:=coalesce(array_length(player_ids,1),0);
  IF player_count<2 THEN
    RETURN jsonb_build_object('success',false,'status',409,'message','At least two eligible registered players who are not already in an open friendly are required.','eligible_players',player_count);
  END IF;
  SELECT coalesce(max(round_number),0)+1 INTO round_no
  FROM public.friendly_matches WHERE tournament_id=t.id;
  FOR i IN 1..(player_count/2) LOOP
    p1:=player_ids[(i*2)-1];
    p2:=player_ids[i*2];
    SELECT p.display_name,c.name INTO p1_name,p1_team
    FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=p1;
    SELECT p.display_name,c.name INTO p2_name,p2_team
    FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=p2;
    INSERT INTO public.friendly_matches(
      tournament_id,round_number,player_1,player_2,player_1_name_snapshot,player_2_name_snapshot,
      player_1_base_team_snapshot,player_2_base_team_snapshot,status,scheduled_at,
      preparation_started_at,result_deadline_at
    ) VALUES (
      t.id,round_no,p1,p2,p1_name,p2_name,p1_team,p2_team,'scheduled',
      statement_timestamp(),statement_timestamp(),
      CASE WHEN t.scheduled_start_at IS NULL THEN statement_timestamp()+interval '36 hours'
        ELSE least(statement_timestamp()+interval '36 hours',t.scheduled_start_at) END
    ) RETURNING id INTO created_id;
    created_count:=created_count+1;
    INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
    VALUES
      (p1,'friendly_match_ready','Your friendly match is ready',
       'A random pre-tournament friendly has been assigned. Open Friendly Matches to play and submit your screenshot.',
       '/tournament/friendly.html',created_id),
      (p2,'friendly_match_ready','Your friendly match is ready',
       'A random pre-tournament friendly has been assigned. Open Friendly Matches to play and submit your screenshot.',
       '/tournament/friendly.html',created_id);
  END LOOP;
  IF player_count%2=1 THEN
    INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
    VALUES(player_ids[player_count],'friendly_match_waiting','Waiting for a friendly opponent',
      'You were left unpaired in this random round. You will be considered for the next friendly round.',
      '/tournament/friendly.html',t.id);
  END IF;
  INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
  VALUES(p_admin_id,'generate_friendly_round','tournament',t.id,
    jsonb_build_object('round_number',round_no,'eligible_players',player_count,
      'matches_created',created_count,'expired_matches',expired_count,'unpaired_player',
      CASE WHEN player_count%2=1 THEN player_ids[player_count] ELSE NULL END));
  RETURN jsonb_build_object(
    'success',true,'tournament_id',t.id,'round_number',round_no,
    'eligible_players',player_count,'matches_created',created_count,'expired_matches',expired_count,
    'unpaired_player',CASE WHEN player_count%2=1 THEN player_ids[player_count] ELSE NULL END
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_arena_friendly_ai_consent(p_match_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  actor_id uuid:=auth.uid();
  fixture public.friendly_matches%ROWTYPE;
BEGIN
  IF actor_id IS NULL OR private.has_active_session() IS NOT TRUE THEN
    RETURN jsonb_build_object('success',false,'status',401,'message','An active authenticated session is required.');
  END IF;
  SELECT * INTO fixture FROM public.friendly_matches WHERE id=p_match_id;
  IF NOT FOUND OR (fixture.player_1 IS DISTINCT FROM actor_id AND fixture.player_2 IS DISTINCT FROM actor_id) THEN
    RETURN jsonb_build_object('success',false,'status',403,'message','Only a participant can consent to AI processing for this friendly match.');
  END IF;
  IF fixture.status IS DISTINCT FROM 'reported'
     OR NOT EXISTS (
       SELECT 1 FROM public.friendly_match_reports r
       WHERE r.match_id=p_match_id AND r.status='pending'
     ) THEN
    RETURN jsonb_build_object('success',false,'status',409,'message','This friendly screenshot is no longer awaiting review.');
  END IF;
  INSERT INTO public.friendly_match_ai_consents(match_id,user_id,consent_version)
  VALUES(p_match_id,actor_id,'2026-12-27-v1')
  ON CONFLICT(match_id,user_id) DO NOTHING;
  RETURN jsonb_build_object('success',true,'consented',true);
END;
$function$;
REVOKE ALL ON FUNCTION public.record_arena_friendly_ai_consent(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.record_arena_friendly_ai_consent(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.claim_arena_friendly_ai_review(p_report_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE claimed boolean:=false;
BEGIN
  UPDATE public.friendly_match_reports
  SET ai_review_status='pending',
      ai_review_started_at=statement_timestamp(),
      ai_review_notes='AI visual review is in progress. Administrator approval is still required.'
  WHERE id=p_report_id AND status='pending'
    AND (
      SELECT count(DISTINCT c.user_id)=2
      FROM public.friendly_match_ai_consents c
      JOIN public.friendly_matches m ON m.id=c.match_id
      WHERE c.match_id=friendly_match_reports.match_id
        AND c.consent_version='2026-12-27-v1'
        AND c.user_id IN (m.player_1,m.player_2)
    )
    AND (
      ai_review_status='not_configured'
      OR (ai_review_status='pending' AND (
        ai_review_started_at IS NULL
        OR ai_review_started_at<statement_timestamp()-interval '5 minutes'
      ))
    )
  RETURNING true INTO claimed;
  RETURN coalesce(claimed,false);
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_review_friendly_match_report(
  p_admin_id uuid,p_report_id uuid,p_decision text,p_score_1 integer DEFAULT NULL,
  p_score_2 integer DEFAULT NULL,p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  r public.friendly_match_reports%ROWTYPE;
  m public.friendly_matches%ROWTYPE;
  s1 integer;
  s2 integer;
  t timestamptz:=clock_timestamp();
  reason_text text:=left(coalesce(p_reason,'Administrator friendly-match review'),1000);
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.tournament_admins WHERE user_id=p_admin_id AND role='owner') THEN
    RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501';
  END IF;
  SELECT * INTO r FROM public.friendly_match_reports WHERE id=p_report_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',404,'message','Friendly screenshot report not found.'); END IF;
  SELECT * INTO m FROM public.friendly_matches WHERE id=r.match_id FOR UPDATE;
  IF NOT FOUND OR m.status<>'reported' THEN
    RETURN jsonb_build_object('success',false,'status',409,'message','This friendly match is no longer awaiting review.');
  END IF;
  SELECT * INTO r FROM public.friendly_match_reports WHERE id=p_report_id FOR UPDATE;
  IF NOT FOUND OR r.status<>'pending' THEN
    RETURN jsonb_build_object('success',false,'status',409,'message','This friendly screenshot was already reviewed.');
  END IF;

  IF p_decision='reject' THEN
    UPDATE public.friendly_match_reports SET status='rejected',reviewed_by=p_admin_id,reviewed_at=t
    WHERE id=r.id AND status='pending';
    UPDATE public.friendly_matches SET status='scheduled',reported_by=NULL,screenshot_submitted_at=NULL,
      preparation_started_at=t,result_deadline_at=t+interval '36 hours'
    WHERE id=m.id AND status='reported';
    INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
    VALUES(p_admin_id,'reject_friendly_evidence','friendly_match',m.id,
      jsonb_build_object('report_id',r.id,'reason',reason_text));
    INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
    SELECT x,'friendly_evidence_rejected','Friendly screenshot needs a new submission',
      'The friendly screenshot was not accepted. Check the match and submit valid evidence.',
      '/tournament/friendly.html',m.id
    FROM unnest(ARRAY[m.player_1,m.player_2]) q(x) WHERE x IS NOT NULL;
    RETURN jsonb_build_object('success',true,'message','Friendly screenshot rejected. The match is ready for a new submission.');
  END IF;

  IF p_decision IS NULL OR p_decision NOT IN ('approve','edit') THEN
    RETURN jsonb_build_object('success',false,'status',400,'message','Choose approve, edit or reject.');
  END IF;
  s1:=CASE WHEN p_decision='edit' THEN p_score_1 ELSE r.proposed_score_1 END;
  s2:=CASE WHEN p_decision='edit' THEN p_score_2 ELSE r.proposed_score_2 END;
  IF s1 IS NULL OR s2 IS NULL OR s1<0 OR s2<0 OR s1>99 OR s2>99 THEN
    RETURN jsonb_build_object('success',false,'status',400,'message','Enter valid non-negative scores.');
  END IF;
  UPDATE public.friendly_matches SET score_1=s1,score_2=s2,status='confirmed',confirmed_at=t
  WHERE id=m.id AND status='reported';
  UPDATE public.friendly_match_reports SET status='approved',reviewed_by=p_admin_id,reviewed_at=t
  WHERE id=r.id AND status='pending';
  INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
  VALUES(p_admin_id,CASE WHEN p_decision='edit' THEN 'edit_friendly_result' ELSE 'approve_friendly_result' END,
    'friendly_match',m.id,jsonb_build_object('report_id',r.id,'score_1',s1,'score_2',s2,'reason',reason_text));
  INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
  SELECT x,'friendly_result_confirmed','Friendly result confirmed',
    format('Your friendly result is %s–%s. This result does not affect tournament standings.',s1,s2),
    '/tournament/friendly.html',m.id
  FROM unnest(ARRAY[m.player_1,m.player_2]) q(x) WHERE x IS NOT NULL;
  RETURN jsonb_build_object('success',true,'score_1',s1,'score_2',s2);
END;
$function$;

REVOKE ALL ON FUNCTION public.generate_arena_friendly_round(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.generate_arena_friendly_round(uuid,uuid) TO service_role;
REVOKE ALL ON FUNCTION public.claim_arena_friendly_ai_review(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.claim_arena_friendly_ai_review(uuid) TO service_role;
REVOKE ALL ON FUNCTION public.admin_review_friendly_match_report(uuid,uuid,text,integer,integer,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.admin_review_friendly_match_report(uuid,uuid,text,integer,integer,text) TO service_role;
