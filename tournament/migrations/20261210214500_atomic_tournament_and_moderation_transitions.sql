CREATE OR REPLACE FUNCTION public.admin_transition_match(p_admin_id uuid,p_action text,p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 r public.match_reports%ROWTYPE; m public.matches%ROWTYPE;
 d text; s1 integer; s2 integer; w uuid; wa uuid; reason_text text;
 t timestamptz:=clock_timestamp(); no_show text; new_status text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.tournament_admins WHERE user_id=p_admin_id AND role='owner') THEN
  RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501';
 END IF;
 IF p_action='review_result' THEN
  SELECT * INTO r FROM public.match_reports WHERE id=nullif(p_payload->>'report_id','')::uuid;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',409,'message','This screenshot is no longer awaiting review.'); END IF;
  SELECT * INTO m FROM public.matches WHERE id=r.match_id FOR UPDATE;
  IF NOT FOUND OR m.status<>'reported' THEN RETURN jsonb_build_object('success',false,'status',409,'message','This fixture is no longer awaiting result review.'); END IF;
  -- Lock in match-then-report order, matching fixture resolution to avoid deadlocks.
  SELECT * INTO r FROM public.match_reports WHERE id=r.id FOR UPDATE;
  IF NOT FOUND OR r.status<>'pending' THEN RETURN jsonb_build_object('success',false,'status',409,'message','This screenshot is no longer awaiting review.'); END IF;
  d:=p_payload->>'decision'; reason_text:=left(coalesce(p_payload->>'reason','Administrator result review'),1000);
  IF d='reject' THEN
   UPDATE public.match_reports SET status='rejected',reviewed_by=p_admin_id,reviewed_at=t WHERE id=r.id AND status='pending';
   IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',409,'message','The screenshot was already reviewed.'); END IF;
   UPDATE public.matches SET status='scheduled',reported_by=NULL,screenshot_submitted_at=NULL,next_fixture_due_at=NULL,
    preparation_started_at=t,result_deadline_at=t+interval '36 hours',reminder_sent_at=NULL,no_show_checked_at=NULL
    WHERE id=m.id AND status='reported';
   IF NOT FOUND THEN RAISE EXCEPTION 'Fixture state changed during rejection'; END IF;
   INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
    VALUES(p_admin_id,'reject_match_evidence','match',m.id,jsonb_build_object('report_id',r.id,'reason',reason_text));
   INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
    SELECT x,'match_evidence_rejected','Screenshot needs a new submission','The submitted screenshot was not accepted. Check the fixture and submit valid evidence.','/tournament/fixtures.html',m.id
    FROM unnest(ARRAY[m.player_1,m.player_2]) AS q(x) WHERE x IS NOT NULL;
   RETURN jsonb_build_object('success',true,'message','Evidence rejected. The fixture is ready for a new submission.');
  END IF;
  IF d IS NULL OR d NOT IN ('approve','edit') THEN RETURN jsonb_build_object('success',false,'status',400,'message','Choose approve, edit or reject.'); END IF;
  s1:=CASE WHEN d='edit' THEN nullif(p_payload->>'score_1','')::integer ELSE r.proposed_score_1 END;
  s2:=CASE WHEN d='edit' THEN nullif(p_payload->>'score_2','')::integer ELSE r.proposed_score_2 END;
  IF s1 IS NULL OR s2 IS NULL OR s1<0 OR s2<0 OR s1>99 OR s2>99 THEN RETURN jsonb_build_object('success',false,'status',400,'message','Enter valid non-negative scores.'); END IF;
  w:=NULL; wa:=NULL;
  IF s1>s2 THEN w:=m.player_1; wa:=CASE WHEN m.player_1 IS NULL THEN m.player_1_archived_id END;
  ELSIF s2>s1 THEN w:=m.player_2; wa:=CASE WHEN m.player_2 IS NULL THEN m.player_2_archived_id END;
  ELSIF m.stage<>'group' THEN
   w:=CASE WHEN d='edit' THEN nullif(p_payload->>'winner_player_id','')::uuid ELSE r.proposed_winner_player_id END;
   IF w IS NULL OR (w IS DISTINCT FROM m.player_1 AND w IS DISTINCT FROM m.player_2) THEN
    RETURN jsonb_build_object('success',false,'status',400,'message','A tied knockout score requires the verified winner after extra time and penalties.');
   END IF;
  END IF;
  IF d='edit' OR m.score_1 IS DISTINCT FROM s1 OR m.score_2 IS DISTINCT FROM s2 THEN
   INSERT INTO public.match_result_audit(match_id,admin_user_id,old_score_1,old_score_2,new_score_1,new_score_2,reason)
    VALUES(m.id,p_admin_id,m.score_1,m.score_2,s1,s2,reason_text);
  END IF;
  UPDATE public.matches SET score_1=s1,score_2=s2,status='confirmed',confirmed_at=t,winner_player_id=w,winner_player_id_archived=wa,
   is_surrender=coalesce((p_payload->>'is_surrender')::boolean,false),next_fixture_due_at=coalesce(m.next_fixture_due_at,t+interval '12 hours')
   WHERE id=m.id AND status='reported';
  IF NOT FOUND THEN RAISE EXCEPTION 'Fixture state changed during result approval'; END IF;
  UPDATE public.match_reports SET status='approved',reviewed_by=p_admin_id,reviewed_at=t WHERE id=r.id AND status='pending';
  IF NOT FOUND THEN RAISE EXCEPTION 'Report state changed during result approval'; END IF;
  INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
   VALUES(p_admin_id,CASE WHEN d='edit' THEN 'edit_match_result' ELSE 'approve_match_result' END,'match',m.id,
    jsonb_build_object('report_id',r.id,'score_1',s1,'score_2',s2,'reason',reason_text));
  INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
   SELECT x,'match_result_confirmed','Match result confirmed',format('The verified result is %s–%s. Your tournament statistics and group table have been updated.',s1,s2),
    '/tournament/fixtures.html',m.id FROM unnest(ARRAY[m.player_1,m.player_2]) AS q(x) WHERE x IS NOT NULL;
  RETURN jsonb_build_object('success',true,'score_1',s1,'score_2',s2,'winner_player_id',w);
 ELSIF p_action='resolve_fixture' THEN
  SELECT * INTO m FROM public.matches WHERE id=nullif(p_payload->>'match_id','')::uuid FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',404,'message','Fixture not found.'); END IF;
  s1:=nullif(p_payload->>'score_1','')::integer; s2:=nullif(p_payload->>'score_2','')::integer;
  IF s1 IS NULL OR s2 IS NULL OR s1<0 OR s2<0 OR s1>99 OR s2>99 THEN RETURN jsonb_build_object('success',false,'status',400,'message','Enter valid non-negative scores.'); END IF;
  no_show:=nullif(p_payload->>'no_show_resolution','');
  IF no_show IS NOT NULL AND no_show NOT IN ('player_1_surrender','player_2_surrender','both_absent','admin_decision') THEN RETURN jsonb_build_object('success',false,'status',400,'message','Invalid no-show resolution.'); END IF;
  IF no_show='both_absent' AND (s1<>0 OR s2<>0) THEN RETURN jsonb_build_object('success',false,'status',400,'message','A both-absent fixture must be recorded as 0–0.'); END IF;
  w:=NULL; wa:=NULL;
  IF s1>s2 THEN w:=m.player_1; wa:=CASE WHEN m.player_1 IS NULL THEN m.player_1_archived_id END;
  ELSIF s2>s1 THEN w:=m.player_2; wa:=CASE WHEN m.player_2 IS NULL THEN m.player_2_archived_id END;
  ELSIF m.stage<>'group' AND no_show IS DISTINCT FROM 'both_absent' THEN
   w:=nullif(p_payload->>'winner_player_id','')::uuid;
   IF w IS NULL THEN RETURN jsonb_build_object('success',false,'status',400,'message','A tied knockout score requires the player who won after extra time and penalties.'); END IF;
   IF w IS NOT DISTINCT FROM m.player_1 OR w IS NOT DISTINCT FROM m.player_2 THEN NULL;
   ELSIF w IS NOT DISTINCT FROM m.player_1_archived_id OR w IS NOT DISTINCT FROM m.player_2_archived_id THEN wa:=w; w:=NULL;
   ELSE RETURN jsonb_build_object('success',false,'status',400,'message','A tied knockout score requires the player who won after extra time and penalties.'); END IF;
  END IF;
  reason_text:=left(coalesce(p_payload->>'reason','Administrator fixture decision'),1000);
  new_status:=CASE WHEN coalesce((p_payload->>'cancelled')::boolean,false) THEN 'cancelled' ELSE 'confirmed' END;
  INSERT INTO public.match_result_audit(match_id,admin_user_id,old_score_1,old_score_2,new_score_1,new_score_2,reason)
   VALUES(m.id,p_admin_id,m.score_1,m.score_2,s1,s2,reason_text);
  UPDATE public.matches SET score_1=s1,score_2=s2,status=new_status,confirmed_at=t,winner_player_id=w,winner_player_id_archived=wa,
   is_surrender=coalesce((p_payload->>'is_surrender')::boolean,false),no_show_resolution=coalesce(no_show,'admin_decision'),
   next_fixture_due_at=t+interval '12 hours' WHERE id=m.id;
  UPDATE public.match_reports SET status='rejected',reviewed_by=p_admin_id,reviewed_at=t WHERE match_id=m.id AND status='pending';
  INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
   VALUES(p_admin_id,'resolve_fixture','match',m.id,jsonb_build_object('score_1',s1,'score_2',s2,'reason',reason_text,'no_show_resolution',no_show));
  INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
   SELECT x,'fixture_resolved','Fixture decision recorded',format('The administrator recorded the fixture decision: %s–%s.',s1,s2),
    '/tournament/fixtures.html',m.id FROM unnest(ARRAY[m.player_1,m.player_2]) AS q(x) WHERE x IS NOT NULL;
  RETURN jsonb_build_object('success',true);
 ELSE
  RETURN jsonb_build_object('success',false,'status',400,'message','Unsupported fixture transition.');
 END IF;
END; $$;

CREATE OR REPLACE FUNCTION public.publish_next_arena_fixture(p_admin_id uuid,p_tournament_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE t public.tournaments%ROWTYPE; m public.matches%ROWTYPE; due_at timestamptz; now_at timestamptz:=clock_timestamp();
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.tournament_admins WHERE user_id=p_admin_id AND role='owner') THEN RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501'; END IF;
 SELECT * INTO t FROM public.tournaments WHERE id=p_tournament_id FOR UPDATE;
 IF NOT FOUND OR t.status NOT IN ('registration_closed','in_progress') THEN RETURN jsonb_build_object('success',false,'status',409,'message','There is no drawn tournament ready for fixtures.'); END IF;
 IF t.scheduled_start_at IS NULL OR t.scheduled_start_at>now_at THEN RETURN jsonb_build_object('success',false,'status',409,'message','The scheduled tournament start time has not arrived yet.'); END IF;
 IF EXISTS(SELECT 1 FROM public.matches WHERE tournament_id=t.id AND status='reported') THEN RETURN jsonb_build_object('success',false,'status',409,'message','Review the submitted screenshot before publishing another fixture.'); END IF;
 IF EXISTS(SELECT 1 FROM public.matches WHERE tournament_id=t.id AND status='scheduled' AND preparation_started_at IS NOT NULL) THEN RETURN jsonb_build_object('success',false,'status',409,'message','The currently published fixture must be completed or resolved before another is published.'); END IF;
 SELECT max(next_fixture_due_at) INTO due_at FROM public.matches WHERE tournament_id=t.id AND next_fixture_due_at IS NOT NULL;
 IF due_at IS NOT NULL AND due_at>now_at THEN RETURN jsonb_build_object('success',false,'status',409,'message','The 12-hour waiting period has not finished yet.'); END IF;
 SELECT * INTO m FROM public.matches WHERE tournament_id=t.id AND status='scheduled' AND preparation_started_at IS NULL ORDER BY created_at LIMIT 1 FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',404,'message','There are no unpublished fixtures remaining.'); END IF;
 UPDATE public.matches x SET scheduled_at=now_at,preparation_started_at=now_at,result_deadline_at=now_at+interval '36 hours',
  player_1_base_team_snapshot=coalesce(x.player_1_base_team_snapshot,(SELECT d.base_team_name FROM public.arena_player_directory d WHERE d.id=x.player_1)),
  player_2_base_team_snapshot=coalesce(x.player_2_base_team_snapshot,(SELECT d.base_team_name FROM public.arena_player_directory d WHERE d.id=x.player_2))
  WHERE x.id=m.id RETURNING x.* INTO m;
 UPDATE public.tournaments SET status='in_progress' WHERE id=t.id;
 INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
  SELECT x,'fixture_published','Your next Arena fixture is ready','Your 12-hour preparation period has started. Contact your opponent using the Instagram links on the fixture page.','/tournament/fixtures.html',m.id
  FROM unnest(ARRAY[m.player_1,m.player_2]) AS q(x) WHERE x IS NOT NULL;
 INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
  VALUES(p_admin_id,'publish_fixture','match',m.id,jsonb_build_object('preparation_started_at',now_at,'result_deadline_at',now_at+interval '36 hours'));
 RETURN jsonb_build_object('success',true,'fixture',to_jsonb(m));
END; $$;

CREATE OR REPLACE FUNCTION public.issue_first_community_warning(p_report_id uuid,p_player_id uuid,p_admin_message text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE c smallint; r public.moderation_reports%ROWTYPE; a uuid;
BEGIN
 SELECT * INTO r FROM public.moderation_reports WHERE id=p_report_id FOR UPDATE;
 IF NOT FOUND OR r.ai_status<>'pending' THEN RETURN false; END IF;
 IF r.content_type='post' THEN SELECT author_id INTO a FROM public.community_posts WHERE id=r.content_id;
 ELSIF r.content_type='reply' THEN SELECT author_id INTO a FROM public.community_replies WHERE id=r.content_id;
 ELSIF r.content_type='poll' THEN SELECT created_by INTO a FROM public.community_polls WHERE id=r.content_id; END IF;
 IF a IS DISTINCT FROM p_player_id THEN RETURN false; END IF;
 SELECT warning_count INTO c FROM public.players WHERE id=p_player_id AND status IN ('registered','active','waitlisted') AND NOT is_banned FOR UPDATE;
 IF NOT FOUND OR c<>0 THEN RETURN false; END IF;
 UPDATE public.players SET warning_count=1 WHERE id=p_player_id AND warning_count=0;
 IF NOT FOUND THEN RETURN false; END IF;
 UPDATE public.moderation_reports SET ai_status='actioned',admin_decision='automatic_first_warning',reviewed_at=clock_timestamp()
  WHERE id=p_report_id AND ai_status='pending';
 IF NOT FOUND THEN RAISE EXCEPTION 'Moderation report changed while issuing warning'; END IF;
 INSERT INTO public.admin_inbox(category,title,body,reference_id) VALUES('moderation','Automatic first warning issued',p_admin_message,r.content_id);
 INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
  VALUES(p_player_id,'automatic_first_warning','First Arena community warning','A post or reply was flagged as a clear violation of the Arena community rules. Please review the rules before posting again.','/tournament/rules.html',r.content_id);
 RETURN true;
END; $$;

CREATE OR REPLACE FUNCTION public.increment_player_warning(p_player_id uuid)
RETURNS smallint LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE c smallint;
BEGIN
 UPDATE public.players SET warning_count=least(warning_count::integer+1,32767)::smallint
 WHERE id=p_player_id AND status IN ('registered','active','waitlisted') AND NOT is_banned
 RETURNING warning_count INTO c;
 RETURN c;
END; $$;

DROP POLICY IF EXISTS "members can report community content" ON public.moderation_reports;
CREATE POLICY "active Arena members can report existing community content"
 ON public.moderation_reports FOR INSERT TO authenticated
 WITH CHECK (
  reported_by=(SELECT auth.uid()) AND private.can_post()
  AND ((content_type='post' AND EXISTS(SELECT 1 FROM public.community_posts p WHERE p.id=content_id))
    OR (content_type='reply' AND EXISTS(SELECT 1 FROM public.community_replies r WHERE r.id=content_id))
    OR (content_type='poll' AND EXISTS(SELECT 1 FROM public.community_polls p WHERE p.id=content_id))
  )
);
CREATE INDEX IF NOT EXISTS idx_moderation_reports_target_status ON public.moderation_reports(content_type,content_id,ai_status,created_at DESC);
REVOKE ALL ON FUNCTION public.admin_transition_match(uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.publish_next_arena_fixture(uuid,uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.issue_first_community_warning(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.increment_player_warning(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.admin_transition_match(uuid,text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.publish_next_arena_fixture(uuid,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.issue_first_community_warning(uuid,uuid,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.increment_player_warning(uuid) TO service_role;
