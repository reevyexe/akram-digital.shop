-- Preserve tournament history when a player account is deleted.
-- Only the player reference becomes null; the tournament association remains intact.
alter table public.matches
  alter column player_1 drop not null,
  alter column player_2 drop not null;

alter table public.matches
  drop constraint if exists matches_player_1_same_tournament_fk,
  drop constraint if exists matches_player_2_same_tournament_fk;

alter table public.matches
  add constraint matches_player_1_same_tournament_fk
    foreign key (player_1, tournament_id)
    references public.players(id, tournament_id)
    on delete set null (player_1),
  add constraint matches_player_2_same_tournament_fk
    foreign key (player_2, tournament_id)
    references public.players(id, tournament_id)
    on delete set null (player_2);

alter table public.match_reports
  alter column submitted_by drop not null;

alter table public.match_reports
  drop constraint if exists match_reports_submitted_by_fkey;

alter table public.match_reports
  add constraint match_reports_submitted_by_fkey
    foreign key (submitted_by)
    references auth.users(id)
    on delete set null;
