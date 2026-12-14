
create or replace function public.set_tournament_champion_on_completion()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status = 'completed' and old.status is distinct from 'completed' then
    with appearances as (
      select m.player_1 as player_id, m.score_1 as gf, m.score_2 as ga
      from public.matches m
      where m.tournament_id = new.id and m.status = 'confirmed'
      union all
      select m.player_2 as player_id, m.score_2 as gf, m.score_1 as ga
      from public.matches m
      where m.tournament_id = new.id and m.status = 'confirmed'
    ),
    totals as (
      select p.id,
             count(*) filter (where a.gf > a.ga) as wins,
             coalesce(sum(a.gf),0) as goals_for,
             coalesce(sum(a.ga),0) as goals_against
      from public.players p
      left join appearances a on a.player_id = p.id
      where p.tournament_id = new.id and p.status in ('registered','active')
      group by p.id
    )
    select id into new.champion_player_id
    from totals
    order by wins desc, goals_for desc, goals_against asc, id asc
    limit 1;

    new.completed_at := coalesce(new.completed_at, now());
  end if;
  return new;
end;
$$;

drop trigger if exists tournaments_set_champion_on_completion on public.tournaments;
create trigger tournaments_set_champion_on_completion
before update of status on public.tournaments
for each row
execute function public.set_tournament_champion_on_completion();
