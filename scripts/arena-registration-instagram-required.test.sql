\set ON_ERROR_STOP on
BEGIN;

CREATE SCHEMA auth;
DO $roles$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
END;
$roles$;

CREATE TABLE auth.users (id uuid PRIMARY KEY, email text UNIQUE NOT NULL);
CREATE TABLE public.tournaments (
  id uuid PRIMARY KEY,
  status text NOT NULL,
  max_players integer NOT NULL
);
CREATE TABLE public.players (
  id uuid PRIMARY KEY REFERENCES auth.users(id),
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id),
  email text NOT NULL,
  email_verified boolean NOT NULL DEFAULT false,
  display_name text NOT NULL,
  club_id uuid,
  instagram_url text,
  rules_accepted_at timestamptz,
  rules_version text,
  status text NOT NULL DEFAULT 'registered',
  availability_status text NOT NULL DEFAULT 'available'
);
CREATE TABLE public.player_profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id),
  preferred_club_id uuid
);

-- Model the deployed atomic RPC before applying the forward migration.
CREATE OR REPLACE FUNCTION public.register_arena_player_atomic(
  p_user_id uuid, p_tournament_id uuid, p_email text, p_display_name text,
  p_club_id uuid, p_instagram_url text, p_rules_version text
)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public'
AS $old$
DECLARE
  v_player public.players%rowtype;
  v_tournament_status text;
  v_capacity integer;
  v_registered_count integer;
BEGIN
  SELECT t.status, t.max_players INTO v_tournament_status, v_capacity
  FROM public.tournaments t WHERE t.id=p_tournament_id FOR UPDATE;
  IF NOT FOUND OR v_tournament_status IS DISTINCT FROM 'registration_open'
     OR v_capacity IS NULL OR v_capacity < 1 THEN
    RAISE EXCEPTION 'The tournament is full or registration is closed.' USING ERRCODE='23514';
  END IF;
  SELECT count(*)::integer INTO v_registered_count FROM public.players p
  WHERE p.tournament_id=p_tournament_id AND p.status IN ('registered','active');
  IF v_registered_count >= v_capacity THEN
    RAISE EXCEPTION 'The tournament is full or registration is closed.' USING ERRCODE='23514';
  END IF;
  INSERT INTO public.players(id,tournament_id,email,email_verified,display_name,club_id,
    instagram_url,rules_accepted_at,rules_version,status)
  VALUES(p_user_id,p_tournament_id,p_email,true,p_display_name,p_club_id,
    p_instagram_url,now(),p_rules_version,'registered') RETURNING * INTO v_player;
  INSERT INTO public.player_profiles(user_id,preferred_club_id)
  VALUES(p_user_id,p_club_id)
  ON CONFLICT(user_id) DO UPDATE SET preferred_club_id=EXCLUDED.preferred_club_id;
  RETURN jsonb_build_object('id',v_player.id,'display_name',v_player.display_name,
    'status',v_player.status,'tournament_id',v_player.tournament_id,
    'club_id',v_player.club_id,'instagram_url',v_player.instagram_url,
    'availability_status',v_player.availability_status);
END;
$old$;

REVOKE ALL ON FUNCTION public.register_arena_player_atomic(uuid,uuid,text,text,uuid,text,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.register_arena_player_atomic(uuid,uuid,text,text,uuid,text,text)
  TO service_role;

\i tournament/migrations/20261214185946_require_instagram_for_arena_registration.sql

INSERT INTO public.tournaments(id,status,max_players)
VALUES ('00000000-0000-4000-8000-000000000001','registration_open',16);
INSERT INTO auth.users(id,email) VALUES
 ('00000000-0000-4000-8000-000000000101','missing-null@example.invalid'),
 ('00000000-0000-4000-8000-000000000102','missing-blank@example.invalid'),
 ('00000000-0000-4000-8000-000000000103','valid-instagram@example.invalid');

DO $tests$
BEGIN
  BEGIN
    PERFORM public.register_arena_player_atomic(
      '00000000-0000-4000-8000-000000000101',
      '00000000-0000-4000-8000-000000000001',
      'missing-null@example.invalid','Missing Instagram Null',NULL,NULL,'arena-season-1-v1'
    );
    RAISE EXCEPTION 'NULL Instagram registration unexpectedly succeeded.';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM <> 'A valid Instagram profile link is required.' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.register_arena_player_atomic(
      '00000000-0000-4000-8000-000000000102',
      '00000000-0000-4000-8000-000000000001',
      'missing-blank@example.invalid','Missing Instagram Blank',NULL,'   ','arena-season-1-v1'
    );
    RAISE EXCEPTION 'Blank Instagram registration unexpectedly succeeded.';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM <> 'A valid Instagram profile link is required.' THEN RAISE; END IF;
  END;

  IF EXISTS (SELECT 1 FROM public.players WHERE id IN (
    '00000000-0000-4000-8000-000000000101',
    '00000000-0000-4000-8000-000000000102'
  )) THEN
    RAISE EXCEPTION 'Rejected registrations left partial player records.';
  END IF;

  IF EXISTS (SELECT 1 FROM public.player_profiles WHERE user_id IN (
    '00000000-0000-4000-8000-000000000101',
    '00000000-0000-4000-8000-000000000102'
  )) THEN
    RAISE EXCEPTION 'Rejected registrations left partial profile records.';
  END IF;

  PERFORM public.register_arena_player_atomic(
    '00000000-0000-4000-8000-000000000103',
    '00000000-0000-4000-8000-000000000001',
    'valid-instagram@example.invalid','Valid Instagram Player',NULL,
    'https://www.instagram.com/arena_qa_user/','arena-season-1-v1'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.players
    WHERE id='00000000-0000-4000-8000-000000000103'
      AND instagram_url='https://www.instagram.com/arena_qa_user/'
  ) THEN
    RAISE EXCEPTION 'Valid Instagram registration was not persisted.';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.player_profiles
    WHERE user_id='00000000-0000-4000-8000-000000000103'
  ) THEN
    RAISE EXCEPTION 'Valid registration did not create its profile atomically.';
  END IF;
END;
$tests$;

ROLLBACK;
