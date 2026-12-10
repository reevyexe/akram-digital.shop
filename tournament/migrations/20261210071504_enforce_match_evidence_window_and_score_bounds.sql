CREATE UNIQUE INDEX IF NOT EXISTS matches_knockout_slot_unique_idx
  ON public.matches(tournament_id,stage,match_number)
  WHERE stage IN ('quarter_final','semi_final','final') AND match_number IS NOT NULL;

ALTER TABLE public.matches DROP CONSTRAINT IF EXISTS matches_score_1_check;
ALTER TABLE public.matches ADD CONSTRAINT matches_score_1_check CHECK (score_1 IS NULL OR score_1 BETWEEN 0 AND 99);
ALTER TABLE public.matches DROP CONSTRAINT IF EXISTS matches_score_2_check;
ALTER TABLE public.matches ADD CONSTRAINT matches_score_2_check CHECK (score_2 IS NULL OR score_2 BETWEEN 0 AND 99);
ALTER TABLE public.match_reports DROP CONSTRAINT IF EXISTS match_reports_proposed_score_1_check;
ALTER TABLE public.match_reports ADD CONSTRAINT match_reports_proposed_score_1_check CHECK (proposed_score_1 BETWEEN 0 AND 99);
ALTER TABLE public.match_reports DROP CONSTRAINT IF EXISTS match_reports_proposed_score_2_check;
ALTER TABLE public.match_reports ADD CONSTRAINT match_reports_proposed_score_2_check CHECK (proposed_score_2 BETWEEN 0 AND 99);

DROP POLICY IF EXISTS "participants can submit match reports" ON public.match_reports;
CREATE POLICY "participants can submit match reports" ON public.match_reports
FOR INSERT TO authenticated WITH CHECK (
  submitted_by = (SELECT auth.uid()) AND private.can_post()
  AND status = 'pending' AND screenshot_path IS NOT NULL
  AND proposed_score_1 BETWEEN 0 AND 99 AND proposed_score_2 BETWEEN 0 AND 99
  AND split_part(screenshot_path,'/',1) = match_id::text
  AND split_part(screenshot_path,'/',2) = submitted_by::text
  AND split_part(screenshot_path,'/',3) <> '' AND split_part(screenshot_path,'/',4) = ''
  AND EXISTS (
    SELECT 1 FROM public.matches m
    WHERE m.id = match_reports.match_id AND m.status = 'scheduled'
      AND m.preparation_started_at IS NOT NULL AND m.result_deadline_at IS NOT NULL
      AND now() >= m.preparation_started_at + interval '12 hours'
      AND now() < m.result_deadline_at
      AND (m.player_1 = (SELECT auth.uid()) OR m.player_2 = (SELECT auth.uid()))
      AND (
        (match_reports.proposed_score_1 <> match_reports.proposed_score_2 AND match_reports.proposed_winner_player_id IS NULL)
        OR (match_reports.proposed_score_1 = match_reports.proposed_score_2 AND (
          (m.stage = 'group' AND match_reports.proposed_winner_player_id IS NULL)
          OR (m.stage <> 'group' AND (match_reports.proposed_winner_player_id = m.player_1 OR match_reports.proposed_winner_player_id = m.player_2))
        ))
      )
  )
);

DROP POLICY IF EXISTS "fixture participants upload evidence" ON storage.objects;
CREATE POLICY "fixture participants upload evidence" ON storage.objects
FOR INSERT TO authenticated WITH CHECK (
  bucket_id = 'arena-match-evidence' AND private.can_post()
  AND split_part(name,'/',2) = (SELECT auth.uid())::text
  AND split_part(name,'/',3) <> '' AND split_part(name,'/',4) = ''
  AND EXISTS (
    SELECT 1 FROM public.matches m
    WHERE m.id::text = split_part(name,'/',1) AND m.status = 'scheduled'
      AND m.preparation_started_at IS NOT NULL AND m.result_deadline_at IS NOT NULL
      AND now() >= m.preparation_started_at + interval '12 hours'
      AND now() < m.result_deadline_at
      AND (m.player_1 = (SELECT auth.uid()) OR m.player_2 = (SELECT auth.uid()))
  )
);

CREATE OR REPLACE FUNCTION private.advance_arena_bracket(p_tournament_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  stage_count integer;
  all_confirmed boolean;
  group_size integer;
  tie_count integer;
  group_index integer;
  group_names text[] := array['Group A','Group B','Group C','Group D'];
  qualifiers jsonb := '{}'::jsonb;
  first_id uuid;
  second_id uuid;
  first_archived uuid;
  second_archived uuid;
begin
  select count(*),coalesce(bool_and(status='confirmed'),false)
    into stage_count,all_confirmed
  from public.matches
  where tournament_id=p_tournament_id and stage='group';

  if stage_count=24 and all_confirmed
     and not exists(select 1 from public.matches where tournament_id=p_tournament_id and stage='quarter_final') then
    for group_index in 1..4 loop
      select count(*) into group_size
      from public.arena_group_standings
      where tournament_id=p_tournament_id and group_name=group_names[group_index]
        and status in ('registered','active','waitlisted');

      select count(*) into tie_count
      from (
        select rank() over(order by points desc,goal_difference desc,goals_for desc) as qualification_rank,
               count(*) over(partition by points,goal_difference,goals_for) as tied_count
        from public.arena_group_standings
        where tournament_id=p_tournament_id and group_name=group_names[group_index]
          and status in ('registered','active','waitlisted')
      ) ranked
      where qualification_rank<=2 and tied_count>1;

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

      qualifiers:=qualifiers||jsonb_build_object(group_names[group_index],
        jsonb_build_object('first',first_id,'second',second_id));
    end loop;

    insert into public.matches(tournament_id,player_1,player_2,stage,match_number,status,
      player_1_name_snapshot,player_2_name_snapshot,player_1_base_team_snapshot,player_2_base_team_snapshot)
    values
      (p_tournament_id,(qualifiers->'Group A'->>'first')::uuid,(qualifiers->'Group B'->>'second')::uuid,'quarter_final',1,'scheduled',
       (select p.display_name from public.players p where p.id=(qualifiers->'Group A'->>'first')::uuid),
       (select p.display_name from public.players p where p.id=(qualifiers->'Group B'->>'second')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group A'->>'first')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group B'->>'second')::uuid)),
      (p_tournament_id,(qualifiers->'Group B'->>'first')::uuid,(qualifiers->'Group A'->>'second')::uuid,'quarter_final',2,'scheduled',
       (select p.display_name from public.players p where p.id=(qualifiers->'Group B'->>'first')::uuid),
       (select p.display_name from public.players p where p.id=(qualifiers->'Group A'->>'second')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group B'->>'first')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group A'->>'second')::uuid)),
      (p_tournament_id,(qualifiers->'Group C'->>'first')::uuid,(qualifiers->'Group D'->>'second')::uuid,'quarter_final',3,'scheduled',
       (select p.display_name from public.players p where p.id=(qualifiers->'Group C'->>'first')::uuid),
       (select p.display_name from public.players p where p.id=(qualifiers->'Group D'->>'second')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group C'->>'first')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group D'->>'second')::uuid)),
      (p_tournament_id,(qualifiers->'Group D'->>'first')::uuid,(qualifiers->'Group C'->>'second')::uuid,'quarter_final',4,'scheduled',
       (select p.display_name from public.players p where p.id=(qualifiers->'Group D'->>'first')::uuid),
       (select p.display_name from public.players p where p.id=(qualifiers->'Group C'->>'second')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group D'->>'first')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group C'->>'second')::uuid)) ON CONFLICT DO NOTHING ON CONFLICT DO NOTHING;
  end if;

  select count(*),coalesce(bool_and(status='confirmed'
    and coalesce(winner_player_id,winner_player_id_archived) is not null),false)
    into stage_count,all_confirmed
  from public.matches where tournament_id=p_tournament_id and stage='quarter_final';

  if stage_count=4 and all_confirmed
     and not exists(select 1 from public.matches where tournament_id=p_tournament_id and stage='semi_final') then
    with pairs as (
      select 1 as match_number,a.winner_player_id as p1,b.winner_player_id as p2,
             a.winner_player_id_archived as a1,b.winner_player_id_archived as a2
      from public.matches a join public.matches b
        on b.tournament_id=a.tournament_id and b.stage='quarter_final' and b.match_number=2
      where a.tournament_id=p_tournament_id and a.stage='quarter_final' and a.match_number=1
      union all
      select 2,a.winner_player_id,b.winner_player_id,a.winner_player_id_archived,b.winner_player_id_archived
      from public.matches a join public.matches b
        on b.tournament_id=a.tournament_id and b.stage='quarter_final' and b.match_number=4
      where a.tournament_id=p_tournament_id and a.stage='quarter_final' and a.match_number=3
    )
    insert into public.matches(tournament_id,player_1,player_2,player_1_archived_id,player_2_archived_id,
      player_1_name_snapshot,player_2_name_snapshot,player_1_base_team_snapshot,player_2_base_team_snapshot,
      stage,match_number,status)
    select p_tournament_id,p.p1,p.p2,p.a1,p.a2,
      coalesce(active1.display_name,archived1.display_name),coalesce(active2.display_name,archived2.display_name),
      coalesce(club1.name,archived1.base_team_name),coalesce(club2.name,archived2.base_team_name),
      'semi_final',p.match_number,'scheduled'
    from pairs p
    left join public.players active1 on active1.id=p.p1
    left join public.archived_players archived1 on archived1.id=p.a1
    left join public.clubs club1 on club1.id=active1.club_id
    left join public.players active2 on active2.id=p.p2
    left join public.archived_players archived2 on archived2.id=p.a2
    left join public.clubs club2 on club2.id=active2.club_id ON CONFLICT DO NOTHING ON CONFLICT DO NOTHING;
  end if;

  select count(*),coalesce(bool_and(status='confirmed'
    and coalesce(winner_player_id,winner_player_id_archived) is not null),false)
    into stage_count,all_confirmed
  from public.matches where tournament_id=p_tournament_id and stage='semi_final';

  if stage_count=2 and all_confirmed
     and not exists(select 1 from public.matches where tournament_id=p_tournament_id and stage='final') then
    insert into public.matches(tournament_id,player_1,player_2,player_1_archived_id,player_2_archived_id,
      player_1_name_snapshot,player_2_name_snapshot,player_1_base_team_snapshot,player_2_base_team_snapshot,
      stage,match_number,status)
    select p_tournament_id,a.winner_player_id,b.winner_player_id,a.winner_player_id_archived,b.winner_player_id_archived,
      coalesce(active1.display_name,archived1.display_name),coalesce(active2.display_name,archived2.display_name),
      coalesce(club1.name,archived1.base_team_name),coalesce(club2.name,archived2.base_team_name),
      'final',1,'scheduled'
    from public.matches a join public.matches b
      on b.tournament_id=a.tournament_id and b.stage='semi_final' and b.match_number=2
    left join public.players active1 on active1.id=a.winner_player_id
    left join public.archived_players archived1 on archived1.id=a.winner_player_id_archived
    left join public.clubs club1 on club1.id=active1.club_id
    left join public.players active2 on active2.id=b.winner_player_id
    left join public.archived_players archived2 on archived2.id=b.winner_player_id_archived
    left join public.clubs club2 on club2.id=active2.club_id
    where a.tournament_id=p_tournament_id and a.stage='semi_final' and a.match_number=1 ON CONFLICT DO NOTHING ON CONFLICT DO NOTHING;
  end if;

  select winner_player_id,winner_player_id_archived into first_id,second_archived
  from public.matches
  where tournament_id=p_tournament_id and stage='final' and status='confirmed'
    and coalesce(winner_player_id,winner_player_id_archived) is not null
  limit 1;

  if first_id is not null or second_archived is not null then
    update public.tournaments
    set status='completed',champion_player_id=first_id,champion_player_id_archived=second_archived,
        completed_at=coalesce(completed_at,now())
    where id=p_tournament_id;
  end if;
end;
$function$

