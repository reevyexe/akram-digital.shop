CREATE OR REPLACE FUNCTION public.set_arena_group_qualification_override(
 p_admin_id uuid,p_tournament_id uuid,p_group_id uuid,p_first_player_id uuid,p_second_player_id uuid,p_reason text
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE group_name_value text;qualification_tie_rows integer;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.tournament_admins WHERE user_id=p_admin_id AND role='owner') THEN
  RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501';
 END IF;
 IF p_first_player_id IS NULL OR p_second_player_id IS NULL OR p_first_player_id=p_second_player_id THEN
  RETURN jsonb_build_object('success',false,'status',400,'message','Choose two different players to qualify.');
 END IF;
 IF p_reason IS NULL OR char_length(btrim(p_reason))<5 OR char_length(p_reason)>1000 THEN
  RETURN jsonb_build_object('success',false,'status',400,'message','Enter a reason of at least five characters.');
 END IF;
 SELECT g.name INTO group_name_value FROM public.groups g WHERE g.id=p_group_id AND g.tournament_id=p_tournament_id;
 IF group_name_value IS NULL THEN RETURN jsonb_build_object('success',false,'status',404,'message','Group not found for this tournament.'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.arena_group_standings s WHERE s.tournament_id=p_tournament_id AND s.group_id=p_group_id AND s.player_id=p_first_player_id)
 OR NOT EXISTS(SELECT 1 FROM public.arena_group_standings s WHERE s.tournament_id=p_tournament_id AND s.group_id=p_group_id AND s.player_id=p_second_player_id) THEN
  RETURN jsonb_build_object('success',false,'status',400,'message','Both qualifiers must belong to the selected group.');
 END IF;
 SELECT count(*) INTO qualification_tie_rows FROM (
  SELECT rank() OVER(ORDER BY points DESC,goal_difference DESC,goals_for DESC) AS qualification_rank,
   count(*) OVER(PARTITION BY points,goal_difference,goals_for) AS same_stat_count
  FROM public.arena_group_standings WHERE tournament_id=p_tournament_id AND group_name=group_name_value
   AND status IN ('registered','active','waitlisted')
 ) ranked WHERE qualification_rank<=2 AND same_stat_count>1;
 IF qualification_tie_rows=0 THEN RETURN jsonb_build_object('success',false,'status',409,'message','This group has no unresolved tie affecting qualification.'); END IF;
 INSERT INTO public.arena_group_qualification_overrides(tournament_id,group_id,first_player_id,second_player_id,admin_user_id,reason)
 VALUES(p_tournament_id,p_group_id,p_first_player_id,p_second_player_id,p_admin_id,btrim(p_reason))
 ON CONFLICT(tournament_id,group_id) DO UPDATE SET first_player_id=EXCLUDED.first_player_id,
  second_player_id=EXCLUDED.second_player_id,admin_user_id=EXCLUDED.admin_user_id,reason=EXCLUDED.reason,created_at=clock_timestamp();
 INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
 VALUES(p_admin_id,'resolve_group_qualification_tie','group',p_group_id,
  jsonb_build_object('tournament_id',p_tournament_id,'group',group_name_value,'first_qualifier',p_first_player_id,
   'second_qualifier',p_second_player_id,'reason',btrim(p_reason)));
 UPDATE public.admin_inbox SET status='resolved' WHERE category='system' AND title='Group qualification needs review'
  AND reference_id=p_tournament_id AND status IN ('open','in_review');
 PERFORM private.advance_arena_bracket(p_tournament_id);
 RETURN jsonb_build_object('success',true,'group',group_name_value,'first_player_id',p_first_player_id,
  'second_player_id',p_second_player_id,'message','Qualification decision saved and audited.');
END;
$function$;
REVOKE ALL ON FUNCTION public.set_arena_group_qualification_override(uuid,uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.set_arena_group_qualification_override(uuid,uuid,uuid,uuid,uuid,text) TO service_role;
