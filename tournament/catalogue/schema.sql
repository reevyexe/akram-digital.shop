-- Reevyexe Fact Card Catalogue
-- Run ONLY in a newly created, separate catalogue Supabase project.
-- Do not run against the existing Reevyexe Arena project.
create extension if not exists pgcrypto;

create table if not exists public.fact_cards (
  card_id text primary key check (card_id ~ '^rvx_fact_[a-z0-9]+_[0-9]{3}$'),
  player_name text not null,
  nationality text not null,
  position text not null,
  career_span text not null,
  appearances integer check (appearances is null or appearances >= 0),
  goals integer check (goals is null or goals >= 0),
  assists integer check (assists is null or assists >= 0),
  honours jsonb not null default '[]'::jsonb,
  portrait_url text not null default '' check (portrait_url = ''),
  source_name text not null,
  source_url text not null check (source_url like 'https://%'),
  source_checked_at date,
  license text not null default 'CC0-1.0' check (license = 'CC0-1.0'),
  license_url text not null default 'https://creativecommons.org/publicdomain/zero/1.0/',
  rights_holder text not null default 'Reevyexe (original factual compilation only)',
  redistribution_ok boolean not null default false,
  notes text not null default '',
  published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists fact_cards_player_name_idx
  on public.fact_cards (lower(player_name));
create index if not exists fact_cards_published_idx
  on public.fact_cards (published) where published = true;

alter table public.fact_cards enable row level security;
revoke all on public.fact_cards from anon, authenticated;
grant select on public.fact_cards to anon, authenticated;

drop policy if exists "Published fact cards are publicly readable" on public.fact_cards;
create policy "Published fact cards are publicly readable"
  on public.fact_cards for select to anon, authenticated
  using (published = true and redistribution_ok = true);

-- Seed draft cards. Stats stay NULL until their exact counting scope and source
-- rights are verified. They remain unpublished and not cleared for redistribution.
insert into public.fact_cards
(card_id, player_name, nationality, position, career_span, appearances, goals,
 assists, honours, portrait_url, source_name, source_url, license,
 rights_holder, redistribution_ok, notes, published)
values
('rvx_fact_messi_001','Lionel Andrés Messi','Argentinian','Forward','2004–present',null,null,null,
 '["Ballon d''Or: 8 wins"]'::jsonb,'','MessiStats','https://www.messistat.com/en','CC0-1.0',
 'Reevyexe (original factual compilation only)',false,'Career totals pending independently verified counting scope and source reuse review.',false),
('rvx_fact_ronaldo_001','Cristiano Ronaldo dos Santos Aveiro','Portuguese','Forward','2002–present',null,null,null,
 '["Ballon d''Or: 5 wins"]'::jsonb,'','RonaldoStats','https://ronaldostats.app/','CC0-1.0',
 'Reevyexe (original factual compilation only)',false,'Career totals pending reconciliation of appearance-count discrepancies and source reuse review.',false),
('rvx_fact_pele_001','Edson Arantes do Nascimento','Brazilian','Forward','1956–1977',null,null,null,
 '["FIFA World Cup: 3 wins"]'::jsonb,'','RSSSF','https://rsssf.org/players/ppeledata.html','CC0-1.0',
 'Reevyexe (original factual compilation only)',false,'Totals disputed by match-counting scope. RSSSF compilation is copyrighted; obtain permission before bulk republication.',false),
('rvx_fact_maradona_001','Diego Armando Maradona','Argentinian','Attacking midfielder / Forward','1976–1997',null,null,null,
 '["FIFA World Cup: 1 win (1986)"]'::jsonb,'','The Baller Base','https://theballerbase.com/players/diego-armando-maradona/','CC0-1.0',
 'Reevyexe (original factual compilation only)',false,'Career totals pending independent verification and source reuse review.',false)
on conflict (card_id) do nothing;

comment on table public.fact_cards is
  'Reevyexe original factual card format. CC0 dedication covers only Reevyexe-owned original compilation; upstream source rights remain separate.';
