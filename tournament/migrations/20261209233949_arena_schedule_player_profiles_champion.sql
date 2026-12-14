
alter table public.tournaments
  add column if not exists starts_on date,
  add column if not exists champion_player_id uuid references public.players(id) on delete set null,
  add column if not exists completed_at timestamptz;

update public.tournaments
set starts_on = date '2026-12-22'
where status = 'registration_open'
  and starts_on is null;

create table if not exists public.player_profiles (
  user_id uuid primary key references public.players(id) on delete cascade,
  preferred_club_id uuid references public.clubs(id) on delete set null,
  favorite_player_name text not null,
  favorite_card_type text not null,
  favorite_overall smallint,
  favorite_card_url text,
  favorite_card_source text not null default 'PESDB community database',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint player_profiles_name_length check (char_length(trim(favorite_player_name)) between 2 and 80),
  constraint player_profiles_card_type_nonstandard check (lower(trim(favorite_card_type)) <> 'standard'),
  constraint player_profiles_overall_range check (favorite_overall is null or favorite_overall between 40 and 120),
  constraint player_profiles_card_url_safe check (favorite_card_url is null or favorite_card_url ~ '^https://')
);

alter table public.player_profiles enable row level security;

drop policy if exists "Public can read player profiles" on public.player_profiles;
create policy "Public can read player profiles"
on public.player_profiles for select to anon, authenticated
using (true);

drop policy if exists "Players can insert own profile" on public.player_profiles;
create policy "Players can insert own profile"
on public.player_profiles for insert to authenticated
with check ((select auth.uid()) = user_id);

drop policy if exists "Players can update own profile" on public.player_profiles;
create policy "Players can update own profile"
on public.player_profiles for update to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

grant select on public.player_profiles to anon, authenticated;
grant insert, update on public.player_profiles to authenticated;
grant all on public.player_profiles to service_role;
