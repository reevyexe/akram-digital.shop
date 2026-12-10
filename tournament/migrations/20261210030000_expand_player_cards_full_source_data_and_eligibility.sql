-- Expand Reevyexe Arena player cards for complete source snapshots.
alter table public.player_cards
  add column if not exists source_card_id text,
  add column if not exists source_player_id text,
  add column if not exists source_player_type smallint,
  add column if not exists source_details jsonb not null default '{}'::jsonb,
  add column if not exists additional_positions jsonb not null default '[]'::jsonb,
  add column if not exists com_skills text[] not null default '{}',
  add column if not exists player_model jsonb not null default '{}'::jsonb,
  add column if not exists age smallint,
  add column if not exists height_cm smallint,
  add column if not exists weight_kg smallint,
  add column if not exists preferred_foot text,
  add column if not exists weak_foot_usage smallint,
  add column if not exists weak_foot_accuracy smallint,
  add column if not exists form smallint,
  add column if not exists condition_rating smallint,
  add column if not exists injury_resistance smallint,
  add column if not exists country_id integer,
  add column if not exists team_id text,
  add column if not exists league_name text,
  add column if not exists league_id integer,
  add column if not exists data_pack_id integer,
  add column if not exists level_cap smallint,
  add column if not exists source_fetched_at timestamptz,
  add column if not exists source_page_sha256 text;

alter table public.player_cards
  drop constraint if exists player_cards_edition_check;
alter table public.player_cards
  add constraint player_cards_edition_check
  check (
    char_length(btrim(edition)) between 2 and 60
    and lower(btrim(edition)) not in ('standard', 'trending', 'featured')
  );

alter table public.player_cards
  drop constraint if exists player_cards_eligibility_check;
alter table public.player_cards
  add constraint player_cards_eligibility_check
  check (
    published = false
    or (
      lower(btrim(edition)) not in ('standard', 'trending', 'featured')
      and (coalesce(overall, 0) >= 99 or is_old_legendary = true)
    )
  );

alter table public.player_cards
  drop constraint if exists player_cards_source_details_check;
alter table public.player_cards
  add constraint player_cards_source_details_check
  check (jsonb_typeof(source_details) = 'object');

alter table public.player_cards
  drop constraint if exists player_cards_additional_positions_check;
alter table public.player_cards
  add constraint player_cards_additional_positions_check
  check (jsonb_typeof(additional_positions) = 'array');

alter table public.player_cards
  drop constraint if exists player_cards_player_model_check;
alter table public.player_cards
  add constraint player_cards_player_model_check
  check (jsonb_typeof(player_model) = 'object');

create unique index if not exists player_cards_source_card_id_uidx
  on public.player_cards (source_card_id)
  where source_card_id is not null;
create index if not exists player_cards_source_type_idx
  on public.player_cards (source_player_type, published);
