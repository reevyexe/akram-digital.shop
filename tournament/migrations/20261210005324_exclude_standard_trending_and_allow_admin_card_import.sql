-- Reevyexe Arena: restrict excluded card editions and permit admin-only bulk imports.
alter table public.player_cards
  drop constraint if exists player_cards_edition_check;

alter table public.player_cards
  add constraint player_cards_edition_check
  check (
    char_length(btrim(edition)) between 2 and 60
    and lower(btrim(edition)) not in ('standard', 'trending')
  );

drop policy if exists "Arena admins can import card entries" on public.player_cards;
create policy "Arena admins can import card entries"
  on public.player_cards
  for insert
  to authenticated
  with check (
    created_by = (select auth.uid())
    and published = false
    and exists (
      select 1 from public.tournament_admins a
      where a.user_id = (select auth.uid())
        and a.role in ('owner', 'admin')
    )
  );
