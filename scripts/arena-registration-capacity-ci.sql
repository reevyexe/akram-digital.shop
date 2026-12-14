\set ON_ERROR_STOP on
CREATE SCHEMA auth;
CREATE SCHEMA private;
DO $roles$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
END;
$roles$;
CREATE TABLE auth.users (id uuid PRIMARY KEY, email text UNIQUE NOT NULL);
CREATE TABLE public.tournaments (
  id uuid PRIMARY KEY, name text NOT NULL, status text NOT NULL,
  max_players integer NOT NULL, registration_closed_at timestamptz
);
CREATE TABLE public.players (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
  email text NOT NULL, email_verified boolean NOT NULL DEFAULT false,
  display_name text NOT NULL, club_id uuid, instagram_url text,
  rules_accepted_at timestamptz, rules_version text,
  status text NOT NULL DEFAULT 'registered',
  availability_status text NOT NULL DEFAULT 'available'
);
CREATE TABLE public.player_profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  preferred_club_id uuid
);

-- Model the existing production close-on-capacity trigger.
CREATE OR REPLACE FUNCTION private.close_registration_when_full()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $close$
DECLARE v_capacity integer; v_count integer;
BEGIN
  SELECT max_players INTO v_capacity FROM public.tournaments WHERE id=NEW.tournament_id FOR UPDATE;
  SELECT count(*)::integer INTO v_count FROM public.players
    WHERE tournament_id=NEW.tournament_id AND status IN ('registered','active');
  IF v_count >= v_capacity THEN
    UPDATE public.tournaments SET status='registration_closed',
      registration_closed_at=coalesce(registration_closed_at,clock_timestamp())
    WHERE id=NEW.tournament_id AND status='registration_open';
  END IF;
  RETURN NEW;
END;
$close$;
CREATE TRIGGER players_close_registration_when_full
AFTER INSERT OR UPDATE OF status ON public.players
FOR EACH ROW EXECUTE FUNCTION private.close_registration_when_full();

-- Existing vulnerable RPC: player and profile writes are atomic, but capacity
-- is not serialized and no authoritative quota check is performed.
CREATE OR REPLACE FUNCTION public.register_arena_player_atomic(
  p_user_id uuid, p_tournament_id uuid, p_email text, p_display_name text,
  p_club_id uuid, p_instagram_url text, p_rules_version text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog','public'
AS $old$
DECLARE v_player public.players%rowtype;
BEGIN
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
REVOKE ALL ON FUNCTION public.register_arena_player_atomic(uuid,uuid,text,text,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.register_arena_player_atomic(uuid,uuid,text,text,uuid,text,text) TO service_role;
