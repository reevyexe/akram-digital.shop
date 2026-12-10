create or replace function private.enforce_registration_capacity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  capacity integer;
  current_status text;
  registered_count integer;
begin
  if new.status not in ('registered','active') then
    return new;
  end if;

  select t.max_players,t.status into capacity,current_status
  from public.tournaments t
  where t.id=new.tournament_id
  for update;

  if capacity is null then
    raise exception using errcode='23514',message='Tournament not found.';
  end if;

  if tg_op='UPDATE' then
    if old.status in ('registered','active') then
      return new;
    end if;
  end if;

  if current_status<>'registration_open' then
    raise exception using errcode='23514',message='Registration is closed.';
  end if;

  select count(*) into registered_count
  from public.players p
  where p.tournament_id=new.tournament_id
    and p.status in ('registered','active')
    and (tg_op='INSERT' or p.id<>new.id);

  if registered_count>=capacity then
    raise exception using errcode='23514',message='The tournament has reached its player limit.';
  end if;

  return new;
end;
$$;
revoke all on function private.enforce_registration_capacity() from public;

create or replace function private.advance_arena_bracket(p_tournament_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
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
  qf_ids uuid[];
  semi_ids uuid[];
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
      where tournament_id=p_tournament_id and group_name=group_names[group_index] and status in ('registered','active','waitlisted');

      select count(*) into tie_count
      from (
        select rank() over(order by points desc,goal_difference desc,goals_for desc) as qualification_rank,
               count(*) over(partition by points,goal_difference,goals_for) as tied_count
        from public.arena_group_standings
        where tournament_id=p_tournament_id and group_name=group_names[group_index] and status in ('registered','active','waitlisted')
      ) ranked
      where qualification_rank <= 2 and tied_count > 1;

      if group_size<2 or tie_count>0 then
        if not exists(select 1 from public.admin_inbox where category='system' and status='open' and reference_id=p_tournament_id and title='Group qualification needs review') then
          insert into public.admin_inbox(category,title,body,reference_id)
          values('system','Group qualification needs review',
            group_names[group_index]||' has an incomplete group or a tie affecting the top-two qualification places. Review the standings and decide the qualifiers.',
            p_tournament_id);
        end if;
        return;
      end if;

      select player_id into first_id
      from public.arena_group_standings
      where tournament_id=p_tournament_id and group_name=group_names[group_index] and status in ('registered','active','waitlisted')
      order by points desc,goal_difference desc,goals_for desc,player_id
      limit 1;

      select player_id into second_id
      from public.arena_group_standings
      where tournament_id=p_tournament_id and group_name=group_names[group_index] and status in ('registered','active','waitlisted')
      order by points desc,goal_difference desc,goals_for desc,player_id
      offset 1 limit 1;

      qualifiers := qualifiers || jsonb_build_object(
        group_names[group_index],
        jsonb_build_object('first',first_id,'second',second_id)
      );
    end loop;

    insert into public.matches(tournament_id,player_1,player_2,stage,match_number,status)
    values
      (p_tournament_id,(qualifiers->'Group A'->>'first')::uuid,(qualifiers->'Group B'->>'second')::uuid,'quarter_final',1,'scheduled'),
      (p_tournament_id,(qualifiers->'Group B'->>'first')::uuid,(qualifiers->'Group A'->>'second')::uuid,'quarter_final',2,'scheduled'),
      (p_tournament_id,(qualifiers->'Group C'->>'first')::uuid,(qualifiers->'Group D'->>'second')::uuid,'quarter_final',3,'scheduled'),
      (p_tournament_id,(qualifiers->'Group D'->>'first')::uuid,(qualifiers->'Group C'->>'second')::uuid,'quarter_final',4,'scheduled');
  end if;

  select count(*),coalesce(bool_and(status='confirmed' and winner_player_id is not null),false)
    into stage_count,all_confirmed
  from public.matches
  where tournament_id=p_tournament_id and stage='quarter_final';
  if stage_count=4 and all_confirmed
     and not exists(select 1 from public.matches where tournament_id=p_tournament_id and stage='semi_final') then
    select array_agg(winner_player_id order by match_number) into qf_ids
    from public.matches where tournament_id=p_tournament_id and stage='quarter_final';
    insert into public.matches(tournament_id,player_1,player_2,stage,match_number,status)
    values(p_tournament_id,qf_ids[1],qf_ids[2],'semi_final',1,'scheduled'),
          (p_tournament_id,qf_ids[3],qf_ids[4],'semi_final',2,'scheduled');
  end if;

  select count(*),coalesce(bool_and(status='confirmed' and winner_player_id is not null),false)
    into stage_count,all_confirmed
  from public.matches
  where tournament_id=p_tournament_id and stage='semi_final';
  if stage_count=2 and all_confirmed
     and not exists(select 1 from public.matches where tournament_id=p_tournament_id and stage='final') then
    select array_agg(winner_player_id order by match_number) into semi_ids
    from public.matches where tournament_id=p_tournament_id and stage='semi_final';
    insert into public.matches(tournament_id,player_1,player_2,stage,match_number,status)
    values(p_tournament_id,semi_ids[1],semi_ids[2],'final',1,'scheduled');
  end if;

  if exists(select 1 from public.matches where tournament_id=p_tournament_id and stage='final'
            and status='confirmed' and winner_player_id is not null) then
    update public.tournaments t
    set status='completed',champion_player_id=m.winner_player_id,
        completed_at=coalesce(t.completed_at,now())
    from public.matches m
    where t.id=p_tournament_id and m.tournament_id=t.id and m.stage='final'
      and m.status='confirmed' and m.winner_player_id is not null;
  end if;
end;
$$;

revoke all on function private.advance_arena_bracket(uuid) from public;
