-- Reevyexe Arena player-card catalogue schema
create table if not exists public.player_cards (
  id uuid primary key default gen_random_uuid(),
  player_name text not null check (char_length(btrim(player_name)) between 2 and 80),
  edition text not null check (char_length(btrim(edition)) between 2 and 60 and lower(btrim(edition)) <> 'standard'),
  overall smallint check (overall is null or overall between 40 and 120),
  position text check (position is null or char_length(position) <= 30),
  nationality text check (nationality is null or char_length(nationality) <= 60),
  club_name text check (club_name is null or char_length(club_name) <= 80),
  playstyle text check (playstyle is null or char_length(playstyle) <= 80),
  attributes jsonb not null default '{}'::jsonb check (jsonb_typeof(attributes) = 'object'),
  skills text[] not null default '{}',
  artwork_url text check (artwork_url is null or artwork_url ~* '^https://'),
  source_url text not null check (source_url ~* '^https://'),
  rights_note text not null check (char_length(btrim(rights_note)) between 8 and 500),
  created_by uuid not null references auth.users(id) on delete cascade,
  published boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists player_cards_search_idx on public.player_cards using gin (to_tsvector('simple', player_name || ' ' || edition || ' ' || coalesce(position,'')));
create index if not exists player_cards_published_idx on public.player_cards (published, player_name);
alter table public.player_profiles add column if not exists favorite_card_id uuid references public.player_cards(id) on delete set null;
alter table public.player_cards enable row level security;
revoke all on public.player_cards from anon, authenticated;
grant select on public.player_cards to anon, authenticated;
grant insert (player_name, edition, overall, position, nationality, club_name, playstyle, attributes, skills, artwork_url, source_url, rights_note, created_by) on public.player_cards to authenticated;
grant update (published) on public.player_cards to authenticated;
create policy "Published player cards are public" on public.player_cards for select to anon, authenticated using (published = true);
create policy "Contributors can view their own card submissions" on public.player_cards for select to authenticated using (created_by = (select auth.uid()));
create policy "Signed-in Arena players can submit card entries" on public.player_cards for insert to authenticated with check (created_by = (select auth.uid()) and exists (select 1 from public.players p where p.id = (select auth.uid()) and p.status in ('registered','active','waitlisted')) and published = false);
create policy "Arena admins can review card submissions" on public.player_cards for select to authenticated using (exists (select 1 from public.tournament_admins a where a.user_id = (select auth.uid()) and a.role in ('owner','admin')));
create policy "Arena admins can publish card entries" on public.player_cards for update to authenticated using (exists (select 1 from public.tournament_admins a where a.user_id = (select auth.uid()) and a.role in ('owner','admin'))) with check (exists (select 1 from public.tournament_admins a where a.user_id = (select auth.uid()) and a.role in ('owner','admin')));
