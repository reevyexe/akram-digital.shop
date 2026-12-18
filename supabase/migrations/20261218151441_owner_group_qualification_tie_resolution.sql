
CREATE TABLE IF NOT EXISTS public.arena_group_qualification_overrides (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
 group_id uuid NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
 first_player_id uuid NOT NULL,second_player_id uuid NOT NULL,
 admin_user_id uuid NOT NULL REFERENCES auth.users(id),
 reason text NOT NULL CHECK(char_length(btrim(reason)) BETWEEN 5 AND 1000),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(tournament_id,group_id),CHECK(first_player_id<>second_player_id)
);
ALTER TABLE public.arena_group_qualification_overrides ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.arena_group_qualification_overrides FROM PUBLIC,anon,authenticated;
GRANT ALL ON public.arena_group_qualification_overrides TO service_role;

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

DO $migration$
DECLARE function_def text;
 old_vars text := '  tie_count integer;'||chr(10)||'  group_index integer;';
 new_vars text := '  tie_count integer;'||chr(10)||'  group_index integer;'||chr(10)||'  override_first uuid;'||chr(10)||'  override_second uuid;';
 old_block text := $old$
      if group_size<2 or tie_count>0 then
        if not exists(select 1 from public.admin_inbox where category='system' and status='open'
          and reference_id=p_tournament_id and title='Group qualification needs review') then
          insert into public.admin_inbox(category,title,body,reference_id)
          values('system','Group qualification needs review',
            group_names[group_index]||' has too few eligible players or a tie affecting the top-two positions. Review the standings before creating the quarter-finals.',
            p_tournament_id);
        end if;
        return;
      end if;

      select player_id into first_id
      from public.arena_group_standings
      where tournament_id=p_tournament_id and group_name=group_names[group_index]
        and status in ('registered','active','waitlisted')
      order by points desc,goal_difference desc,goals_for desc,player_id limit 1;

      select player_id into second_id
      from public.arena_group_standings
      where tournament_id=p_tournament_id and group_name=group_names[group_index]
        and status in ('registered','active','waitlisted')
      order by points desc,goal_difference desc,goals_for desc,player_id offset 1 limit 1;
$old$;
 new_block text := $new$
      if group_size<2 then
        if not exists(select 1 from public.admin_inbox where category='system' and status='open'
          and reference_id=p_tournament_id and title='Group qualification needs review') then
          insert into public.admin_inbox(category,title,body,reference_id)
          values('system','Group qualification needs review',
            group_names[group_index]||' has too few eligible players. Review the standings before creating the quarter-finals.',
            p_tournament_id);
        end if;
        return;
      end if;

      first_id := null;
      second_id := null;
      select o.first_player_id,o.second_player_id into override_first,override_second
      from public.arena_group_qualification_overrides o
      join public.groups g on g.id=o.group_id
      where o.tournament_id=p_tournament_id and g.name=group_names[group_index];

      if tie_count>0 then
        if override_first is null or override_second is null
          or not exists(select 1 from public.arena_group_standings s where s.tournament_id=p_tournament_id
            and s.group_name=group_names[group_index] and s.player_id=override_first)
          or not exists(select 1 from public.arena_group_standings s where s.tournament_id=p_tournament_id
            and s.group_name=group_names[group_index] and s.player_id=override_second) then
          if not exists(select 1 from public.admin_inbox where category='system' and status='open'
            and reference_id=p_tournament_id and title='Group qualification needs review') then
            insert into public.admin_inbox(category,title,body,reference_id)
            values('system','Group qualification needs review',
              group_names[group_index]||' has a tie affecting the top-two positions. Choose and record the two qualifiers in Arena Admin.',
              p_tournament_id);
          end if;
          return;
        end if;
        first_id := override_first;
        second_id := override_second;
      else
        select player_id into first_id
        from public.arena_group_standings
        where tournament_id=p_tournament_id and group_name=group_names[group_index]
          and status in ('registered','active','waitlisted')
        order by points desc,goal_difference desc,goals_for desc,player_id limit 1;
        select player_id into second_id
        from public.arena_group_standings
        where tournament_id=p_tournament_id and group_name=group_names[group_index]
          and status in ('registered','active','waitlisted')
        order by points desc,goal_difference desc,goals_for desc,player_id offset 1 limit 1;
      end if;
$new$;
BEGIN
 function_def:=pg_get_functiondef('private.advance_arena_bracket(uuid)'::regprocedure);
 IF position(old_vars in function_def)=0 THEN RAISE EXCEPTION 'Could not locate bracket variable declaration for safe patch'; END IF;
 function_def:=replace(function_def,old_vars,new_vars);
 IF position(old_block in function_def)=0 THEN RAISE EXCEPTION 'Could not locate bracket qualification block for safe patch'; END IF;
 function_def:=replace(function_def,old_block,new_block);
 EXECUTE function_def;
END;
$migration$;
