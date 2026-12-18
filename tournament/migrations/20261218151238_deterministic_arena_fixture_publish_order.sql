
CREATE OR REPLACE FUNCTION public.publish_next_arena_fixture(p_admin_id uuid,p_tournament_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE t public.tournaments%ROWTYPE;m public.matches%ROWTYPE;due_at timestamptz;now_at timestamptz:=clock_timestamp();
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.tournament_admins WHERE user_id=p_admin_id AND role='owner') THEN
  RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501';
 END IF;
 SELECT * INTO t FROM public.tournaments WHERE id=p_tournament_id FOR UPDATE;
 IF NOT FOUND OR t.status NOT IN ('registration_closed','in_progress') THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','There is no drawn tournament ready for fixtures.');
 END IF;
 IF t.scheduled_start_at IS NULL OR t.scheduled_start_at>now_at THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','The scheduled tournament start time has not arrived yet.');
 END IF;
 IF EXISTS(SELECT 1 FROM public.matches WHERE tournament_id=t.id AND status='reported') THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','Review the submitted screenshot before publishing another fixture.');
 END IF;
 IF EXISTS(SELECT 1 FROM public.matches WHERE tournament_id=t.id AND status='scheduled' AND preparation_started_at IS NOT NULL) THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','The currently published fixture must be completed or resolved before another is published.');
 END IF;
 SELECT max(next_fixture_due_at) INTO due_at FROM public.matches WHERE tournament_id=t.id AND next_fixture_due_at IS NOT NULL;
 IF due_at IS NOT NULL AND due_at>now_at THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','The 12-hour waiting period has not finished yet.');
 END IF;
 SELECT x.* INTO m FROM public.matches x
 WHERE x.tournament_id=t.id AND x.status='scheduled' AND x.preparation_started_at IS NULL
 ORDER BY CASE x.stage WHEN 'group' THEN 1 WHEN 'quarter_final' THEN 2 WHEN 'semi_final' THEN 3 ELSE 4 END,
  x.match_number NULLS LAST,x.created_at,x.id
 LIMIT 1 FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',404,'message','There are no unpublished fixtures remaining.'); END IF;
 UPDATE public.matches x SET scheduled_at=now_at,preparation_started_at=now_at,result_deadline_at=now_at+interval '36 hours',
  player_1_base_team_snapshot=coalesce(x.player_1_base_team_snapshot,(SELECT d.base_team_name FROM public.arena_player_directory d WHERE d.id=x.player_1)),
  player_2_base_team_snapshot=coalesce(x.player_2_base_team_snapshot,(SELECT d.base_team_name FROM public.arena_player_directory d WHERE d.id=x.player_2))
 WHERE x.id=m.id RETURNING x.* INTO m;
 UPDATE public.tournaments SET status='in_progress' WHERE id=t.id;
 INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
 SELECT x,'fixture_published','Your next Arena fixture is ready',
  'Your 12-hour preparation period has started. Contact your opponent using the Instagram links on the fixture page.',
  '/tournament/fixtures.html',m.id FROM unnest(ARRAY[m.player_1,m.player_2]) AS q(x) WHERE x IS NOT NULL;
 INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
 VALUES(p_admin_id,'publish_fixture','match',m.id,jsonb_build_object('preparation_started_at',now_at,'result_deadline_at',now_at+interval '36 hours'));
 RETURN jsonb_build_object('success',true,'fixture',to_jsonb(m));
END;
$function$;
