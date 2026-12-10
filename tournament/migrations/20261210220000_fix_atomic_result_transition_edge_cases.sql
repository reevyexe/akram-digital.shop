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
