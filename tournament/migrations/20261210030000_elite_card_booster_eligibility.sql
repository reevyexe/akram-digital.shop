alter table public.player_cards
  add column if not exists boosters jsonb not null default '[]'::jsonb,
  add column if not exists is_old_legendary boolean not null default false;

alter table public.player_cards
  drop constraint if exists player_cards_boosters_array_check,
  add constraint player_cards_boosters_array_check
    check (jsonb_typeof(boosters) = 'array'),
  drop constraint if exists player_cards_eligibility_check,
  add constraint player_cards_eligibility_check
    check (
      published = false
      or (
        jsonb_array_length(boosters) >= 2
        and (coalesce(overall, 0) >= 101 or is_old_legendary = true)
      )
    );

grant insert (boosters, is_old_legendary) on public.player_cards to authenticated;
