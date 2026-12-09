-- Reevyexe Arena tournament schema
-- Apply only after reviewing this migration. All browser writes are routed through Edge Functions.

create table if not exists public.tournaments (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  status text not null default 'draft'
    check (status in ('draft','registration_open','registration_closed','in_progress','completed','cancelled')),
  max_players integer not null default 32 check (max_players between 1 and 128),
  created_at timestamptz not null default now()
);

create table if not exists public.clubs (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  region text not null check (region in ('Europe','Latin America')),
  country text not null,
  sort_order integer not null,
  is_reserved boolean not null default false,
  created_at timestamptz not null default now()
);

-- Season 1 reference catalogue: 26 European clubs and 6 Latin American clubs. Clubs are not assigned to player accounts.
-- Names are stored as plain text; this does not reproduce eFootball artwork or branding.
insert into public.clubs (name, region, country, sort_order) values
  ('Real Madrid','Europe','Spain',1),
  ('Barcelona','Europe','Spain',2),
  ('Atlético Madrid','Europe','Spain',3),
  ('Manchester United','Europe','England',4),
  ('Manchester City','Europe','England',5),
  ('Liverpool','Europe','England',6),
  ('Arsenal','Europe','England',7),
  ('Chelsea','Europe','England',8),
  ('Tottenham Hotspur','Europe','England',9),
  ('AC Milan','Europe','Italy',10),
  ('Inter Milan','Europe','Italy',11),
  ('Juventus','Europe','Italy',12),
  ('Roma','Europe','Italy',13),
  ('Napoli','Europe','Italy',14),
  ('Bayern Munich','Europe','Germany',15),
  ('Borussia Dortmund','Europe','Germany',16),
  ('Paris Saint-Germain','Europe','France',17),
  ('Marseille','Europe','France',18),
  ('Lyon','Europe','France',19),
  ('Benfica','Europe','Portugal',20),
  ('Porto','Europe','Portugal',21),
  ('Sporting CP','Europe','Portugal',22),
  ('Ajax','Europe','Netherlands',23),
  ('PSV Eindhoven','Europe','Netherlands',24),
  ('Celtic','Europe','Scotland',25),
  ('Galatasaray','Europe','Türkiye',26),
  ('Flamengo','Latin America','Brazil',27),
  ('Palmeiras','Latin America','Brazil',28),
  ('Corinthians','Latin America','Brazil',29),
  ('Santos','Latin America','Brazil',30),
  ('Boca Juniors','Latin America','Argentina',31),
  ('River Plate','Latin America','Argentina',32)
on conflict (name) do update
set region = excluded.region,
    country = excluded.country,
    sort_order = excluded.sort_order;

create table if not exists public.groups (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now(),
  unique (tournament_id, name),
  unique (id, tournament_id)
);

create table if not exists public.players (
  id uuid primary key references auth.users(id) on delete cascade,
  tournament_id uuid not null references public.tournaments(id) on delete restrict,
  email text not null,
  email_verified boolean not null default false,
  display_name text not null default 'Arena Player',
  club_id uuid references public.clubs(id) on delete restrict,
  group_id uuid,
  status text not null default 'registered'
    check (status in ('registered','active','waitlisted','disqualified','withdrawn')),
  created_at timestamptz not null default now(),
  constraint players_group_same_tournament_fk
    foreign key (group_id, tournament_id)
    references public.groups(id, tournament_id)
    on delete set null (group_id)
);

create unique index if not exists players_id_tournament_unique
  on public.players (id, tournament_id);

create index if not exists players_tournament_status_idx
  on public.players (tournament_id, status);

create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  group_id uuid references public.groups(id) on delete set null,
  player_1 uuid not null,
  player_2 uuid not null,
  score_1 integer check (score_1 is null or score_1 >= 0),
  score_2 integer check (score_2 is null or score_2 >= 0),
  status text not null default 'scheduled'
    check (status in ('scheduled','reported','confirmed','cancelled')),
  reported_by uuid references auth.users(id) on delete set null,
  scheduled_at timestamptz,
  confirmed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint matches_distinct_players check (player_1 <> player_2),
  constraint matches_player_1_same_tournament_fk foreign key (player_1, tournament_id) references public.players(id, tournament_id) on delete restrict,
  constraint matches_player_2_same_tournament_fk foreign key (player_2, tournament_id) references public.players(id, tournament_id) on delete restrict,
  constraint matches_group_same_tournament_fk
    foreign key (group_id, tournament_id)
    references public.groups(id, tournament_id)
    on delete set null (group_id),
  constraint matches_score_pair_check
    check ((score_1 is null and score_2 is null) or (score_1 is not null and score_2 is not null))
);


-- Public standings are calculated only from administrator-confirmed match scores.
-- SECURITY INVOKER ensures the underlying players/matches RLS policies still apply.
create or replace view public.tournament_leaderboard
with (security_invoker = true)
as
select
  p.tournament_id,
  p.id as player_id,
  p.display_name,
  c.name as club_name,
  count(m.id)::integer as played,
  count(m.id) filter (
    where (m.player_1 = p.id and m.score_1 > m.score_2)
       or (m.player_2 = p.id and m.score_2 > m.score_1)
  )::integer as wins,
  count(m.id) filter (where m.score_1 = m.score_2)::integer as draws,
  count(m.id) filter (
    where (m.player_1 = p.id and m.score_1 < m.score_2)
       or (m.player_2 = p.id and m.score_2 < m.score_1)
  )::integer as losses,
  coalesce(sum(case when m.player_1 = p.id then m.score_1
                    when m.player_2 = p.id then m.score_2 end), 0)::integer as goals_for,
  coalesce(sum(case when m.player_1 = p.id then m.score_2
                    when m.player_2 = p.id then m.score_1 end), 0)::integer as goals_against,
  (coalesce(sum(case when m.player_1 = p.id then m.score_1
                     when m.player_2 = p.id then m.score_2 end), 0)
   - coalesce(sum(case when m.player_1 = p.id then m.score_2
                       when m.player_2 = p.id then m.score_1 end), 0))::integer as goal_difference,
  (count(m.id) filter (
    where (m.player_1 = p.id and m.score_1 > m.score_2)
       or (m.player_2 = p.id and m.score_2 > m.score_1)
  ) * 3 + count(m.id) filter (where m.score_1 = m.score_2))::integer as points
from public.players p
left join public.clubs c on c.id = p.club_id
left join public.matches m
  on m.tournament_id = p.tournament_id
 and m.status = 'confirmed'
 and (m.player_1 = p.id or m.player_2 = p.id)
where p.status = 'active'
group by p.tournament_id, p.id, p.display_name, c.name;

grant select on public.tournament_leaderboard to anon, authenticated;

create table if not exists public.match_reports (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  submitted_by uuid not null references auth.users(id) on delete restrict,
  proposed_score_1 integer not null check (proposed_score_1 >= 0),
  proposed_score_2 integer not null check (proposed_score_2 >= 0),
  notes text,
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  reviewed_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  unique (match_id, submitted_by)
);

create table if not exists public.tournament_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','admin','referee')),
  created_at timestamptz not null default now()
);

create table if not exists public.admin_audit_log (
  id uuid primary key default gen_random_uuid(),
  admin_user_id uuid not null references auth.users(id) on delete restrict,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.notification_log (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  event_type text not null,
  reference_id uuid,
  status text not null check (status in ('sent','failed','skipped')),
  provider_id text,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);

-- Serialize registrations per tournament so concurrent requests cannot exceed max_players.
create or replace function public.enforce_tournament_capacity()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  configured_limit integer;
  tournament_status text;
  current_count integer;
begin
  if new.status not in ('registered','active') then
    return new;
  end if;

  select max_players, status into configured_limit, tournament_status
  from public.tournaments
  where id = new.tournament_id
  for update;

  if configured_limit is null then
    raise exception 'Tournament does not exist' using errcode = '23503';
  end if;

  if new.status = 'registered' then
    if tg_op = 'INSERT' then
      if tournament_status <> 'registration_open' then
        raise exception 'Registration is closed' using errcode = '23514';
      end if;
    elsif old.status not in ('registered','active') or old.tournament_id is distinct from new.tournament_id then
      if tournament_status <> 'registration_open' then
        raise exception 'Registration is closed' using errcode = '23514';
      end if;
    end if;
  end if;

  select count(*) into current_count
  from public.players
  where tournament_id = new.tournament_id
    and status in ('registered','active')
    and id <> new.id;

  if current_count >= configured_limit then
    raise exception 'Tournament is full' using errcode = '23514';
  end if;

  return new;
end;
$$;

drop trigger if exists players_capacity_guard on public.players;
create trigger players_capacity_guard
before insert or update of status, tournament_id on public.players
for each row execute function public.enforce_tournament_capacity();

-- Keep the club catalogue's reservation flag synchronized with active registrations.
create or replace function public.sync_club_reservation()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'DELETE' then
    if old.club_id is not null then
      update public.clubs c
      set is_reserved = exists (
        select 1 from public.players p
        where p.club_id = old.club_id and p.status in ('registered','active')
      )
      where c.id = old.club_id;
    end if;
    return old;
  end if;

  if tg_op = 'UPDATE' and old.club_id is not null and old.club_id is distinct from new.club_id then
    update public.clubs c
    set is_reserved = exists (
      select 1 from public.players p
      where p.club_id = old.club_id and p.status in ('registered','active')
    )
    where c.id = old.club_id;
  end if;

  if new.club_id is not null then
    update public.clubs c
    set is_reserved = exists (
      select 1 from public.players p
      where p.club_id = new.club_id and p.status in ('registered','active')
    )
    where c.id = new.club_id;
  end if;

  return new;
end;
$$;

drop trigger if exists players_sync_club_reservation on public.players;
create trigger players_sync_club_reservation
after insert or update of club_id, status or delete on public.players
for each row execute function public.sync_club_reservation();

-- Create the first event in draft state. An administrator opens registration after setup.
insert into public.tournaments (name, status, max_players)
select 'Reevyexe Arena — Season 1', 'registration_open', 32
where not exists (select 1 from public.tournaments);

update public.tournaments
set max_players = 32, status = 'registration_open'
where id = (select id from public.tournaments order by created_at asc limit 1);


-- Atomic per-user rate limiting for privileged Edge Function actions.
create table if not exists public.function_rate_limits (
  user_id uuid not null references auth.users(id) on delete cascade,
  action text not null,
  window_started_at timestamptz not null default now(),
  request_count integer not null default 0 check (request_count >= 0),
  primary key (user_id, action)
);
alter table public.function_rate_limits enable row level security;
revoke all on public.function_rate_limits from anon, authenticated;
grant select, insert, update on public.function_rate_limits to service_role;

create or replace function public.consume_function_rate_limit(
  p_user_id uuid,
  p_action text,
  p_max_requests integer,
  p_window_seconds integer
)
returns boolean
language plpgsql
set search_path = public
as $$
declare
  resulting_count integer;
begin
  insert into public.function_rate_limits (user_id, action, window_started_at, request_count)
  values (p_user_id, p_action, now(), 1)
  on conflict (user_id, action) do update
  set window_started_at = case
        when now() - function_rate_limits.window_started_at >= make_interval(secs => p_window_seconds)
        then now() else function_rate_limits.window_started_at end,
      request_count = case
        when now() - function_rate_limits.window_started_at >= make_interval(secs => p_window_seconds)
        then 1 else function_rate_limits.request_count + 1 end
  returning request_count into resulting_count;

  return resulting_count <= p_max_requests;
end;
$$;

revoke all on function public.consume_function_rate_limit(uuid, text, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_function_rate_limit(uuid, text, integer, integer) to service_role;

grant usage on schema public to anon, authenticated, service_role;

-- RLS on every exposed application table.
alter table public.tournaments enable row level security;
alter table public.clubs enable row level security;
alter table public.groups enable row level security;
alter table public.players enable row level security;
alter table public.matches enable row level security;
alter table public.match_reports enable row level security;
alter table public.tournament_admins enable row level security;
alter table public.admin_audit_log enable row level security;
alter table public.notification_log enable row level security;

-- Public read access is intentionally limited to tournament presentation data.
create policy "public can read tournaments" on public.tournaments
for select to anon, authenticated using (status <> 'draft');

create policy "public can read clubs" on public.clubs
for select to anon, authenticated using (true);

create policy "public can read groups" on public.groups
for select to anon, authenticated using (
  exists (select 1 from public.tournaments t where t.id = tournament_id and t.status <> 'draft')
);

create policy "public can read public player fields" on public.players
for select to anon, authenticated using (status in ('registered','active'));

create policy "players can read own profile" on public.players
for select to authenticated using (id = (select auth.uid()));

create policy "players can update own profile row" on public.players
for update to authenticated
using (id = (select auth.uid()))
with check (id = (select auth.uid()));

create policy "public can read fixtures" on public.matches
for select to anon, authenticated using (
  status <> 'cancelled'
  and exists (select 1 from public.tournaments t where t.id = tournament_id and t.status <> 'draft')
);

create policy "players can read own reports" on public.match_reports
for select to authenticated using (submitted_by = (select auth.uid()));

-- No direct browser INSERT/UPDATE/DELETE policies on entries, scores, reports, admins or audit logs.
-- Edge Functions use the server-side service role only after explicit authorization checks.

revoke all on public.tournaments, public.clubs, public.groups, public.players,
  public.matches, public.match_reports, public.tournament_admins, public.admin_audit_log, public.notification_log
  from anon, authenticated;

grant select on public.tournaments, public.clubs, public.groups, public.matches to anon, authenticated;
grant select (id, tournament_id, display_name, club_id, group_id, status, created_at)
  on public.players to anon, authenticated;
grant update (display_name) on public.players to authenticated;
grant select on public.match_reports to authenticated;

-- Trigger helpers are not callable through the public Data API.
revoke all on function public.enforce_tournament_capacity() from public, anon, authenticated;
revoke all on function public.sync_club_reservation() from public, anon, authenticated;

-- The service role bypasses RLS but still needs SQL privileges. Grant only the operations
-- used by the trusted Edge Functions and trigger helpers.
grant select, update on public.tournaments to service_role;
grant select, update on public.clubs to service_role;
grant select on public.groups to service_role;
grant select, insert, update on public.players to service_role;
grant select, update on public.matches to service_role;
grant select, insert, update on public.match_reports to service_role;
grant select on public.tournament_admins to service_role;
grant insert on public.admin_audit_log to service_role;
grant insert, update on public.notification_log to service_role;

-- Admin membership and private player email are not readable through the public Data API.
