\set ON_ERROR_STOP on
BEGIN;

CREATE TABLE public.player_cards (
  id uuid PRIMARY KEY,
  label text NOT NULL
);
CREATE TABLE public.player_profiles (
  id uuid PRIMARY KEY,
  favorite_card_id uuid
    REFERENCES public.player_cards(id)
);
INSERT INTO public.player_cards(id,label)
VALUES ('00000000-0000-4000-8000-000000000001','legacy test card');
INSERT INTO public.player_profiles(id,favorite_card_id)
VALUES ('00000000-0000-4000-8000-000000000002','00000000-0000-4000-8000-000000000001');

-- A populated catalogue must make the migration refuse to run.
SAVEPOINT populated_catalogue;
\set ON_ERROR_STOP off
\i tournament/migrations/20261214192639_retire_unused_player_cards_catalog.sql
\set ON_ERROR_STOP on
ROLLBACK TO SAVEPOINT populated_catalogue;

DO $assert_guard$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.player_cards WHERE id='00000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'Retirement guard removed a populated card catalogue.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.player_profiles WHERE favorite_card_id='00000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'Retirement guard removed a favorite-card reference.';
  END IF;
END;
$assert_guard$;

DELETE FROM public.player_profiles;
DELETE FROM public.player_cards;

\i tournament/migrations/20261214192639_retire_unused_player_cards_catalog.sql

DO $assert_retired$
BEGIN
  IF to_regclass('public.player_cards') IS NOT NULL THEN
    RAISE EXCEPTION 'Player-card catalogue table still exists.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public'
      AND table_name='player_profiles'
      AND column_name='favorite_card_id'
  ) THEN
    RAISE EXCEPTION 'Favorite-card profile column still exists.';
  END IF;
END;
$assert_retired$;

ROLLBACK;
