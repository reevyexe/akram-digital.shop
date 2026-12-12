-- Synthetic, data-free PostgreSQL 17 baseline for the pending Arena migration chain.
-- This is deliberately NOT a production dump and contains no production records,
-- credentials, secrets, or private schema snapshot. It models only the pre-chain
-- contracts required by the eight migrations and their 41 pgTAP assertions.

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE SCHEMA IF NOT EXISTS auth;
CREATE SCHEMA IF NOT EXISTS storage;
CREATE SCHEMA IF NOT EXISTS private;

DO $roles$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN BYPASSRLS; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='supabase_auth_admin') THEN CREATE ROLE supabase_auth_admin NOLOGIN BYPASSRLS; END IF;
END;
$roles$;

GRANT USAGE ON SCHEMA public, auth, storage, private, extensions TO anon, authenticated, service_role, supabase_auth_admin;
GRANT CREATE ON SCHEMA public TO postgres;

CREATE TABLE auth.users (
  id uuid PRIMARY KEY,
  email text UNIQUE
);

CREATE TABLE auth.sessions (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz,
  not_after timestamptz
);

CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql STABLE
AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

CREATE OR REPLACE FUNCTION auth.jwt()
RETURNS jsonb
LANGUAGE sql STABLE
AS $$
  SELECT coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb);
$$;

GRANT EXECUTE ON FUNCTION auth.uid(), auth.jwt() TO PUBLIC;

CREATE TABLE storage.buckets (
  id text PRIMARY KEY,
  name text NOT NULL,
  public boolean NOT NULL DEFAULT false,
  file_size_limit bigint,
  allowed_mime_types text[]
);

CREATE TABLE storage.objects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_id text NOT NULL REFERENCES storage.buckets(id),
  name text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON storage.objects TO authenticated, service_role;
GRANT SELECT ON storage.buckets TO anon, authenticated, service_role;

CREATE TABLE public.tournaments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  status text NOT NULL DEFAULT 'draft',
  max_players integer NOT NULL DEFAULT 16,
  created_at timestamptz NOT NULL DEFAULT now(),
  starts_on date,
  champion_player_id uuid,
  completed_at timestamptz,
  registration_closed_at timestamptz,
  draw_at timestamptz,
  scheduled_start_at timestamptz,
  champion_player_id_archived uuid,
  timezone text NOT NULL DEFAULT 'Africa/Algiers',
  rules_version text NOT NULL DEFAULT 'arena-season-1-v1'
);

CREATE TABLE public.clubs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  region text NOT NULL,
  country text NOT NULL,
  sort_order integer NOT NULL,
  is_reserved boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.clubs ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
  name text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.players (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
  email text NOT NULL,
  email_verified boolean NOT NULL DEFAULT false,
  display_name text NOT NULL DEFAULT 'Arena Player',
  club_id uuid REFERENCES public.clubs(id),
  group_id uuid REFERENCES public.groups(id),
  status text NOT NULL DEFAULT 'registered',
  created_at timestamptz NOT NULL DEFAULT now(),
  instagram_url text,
  availability_status text NOT NULL DEFAULT 'available',
  rules_accepted_at timestamptz,
  rules_version text,
  warning_count smallint NOT NULL DEFAULT 0,
  inactive_match_count smallint NOT NULL DEFAULT 0,
  is_banned boolean NOT NULL DEFAULT false,
  banned_at timestamptz,
  ban_reason text
);
ALTER TABLE public.players ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.player_profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  preferred_club_id uuid REFERENCES public.clubs(id),
  favorite_player_name text,
  favorite_card_type text,
  favorite_overall smallint,
  favorite_card_url text,
  favorite_card_source text NOT NULL DEFAULT 'PESDB community database',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.tournament_admins (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.tournament_admins ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.matches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
  group_id uuid REFERENCES public.groups(id),
  player_1 uuid REFERENCES public.players(id) ON DELETE SET NULL,
  player_2 uuid REFERENCES public.players(id) ON DELETE SET NULL,
  score_1 integer,
  score_2 integer,
  status text NOT NULL DEFAULT 'scheduled',
  reported_by uuid,
  scheduled_at timestamptz,
  confirmed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  stage text NOT NULL DEFAULT 'group',
  match_number integer,
  preparation_started_at timestamptz,
  result_deadline_at timestamptz,
  screenshot_submitted_at timestamptz,
  next_fixture_due_at timestamptz,
  reminder_sent_at timestamptz,
  no_show_checked_at timestamptz,
  winner_player_id uuid REFERENCES public.players(id) ON DELETE SET NULL,
  player_1_archived_id uuid,
  player_2_archived_id uuid,
  winner_player_id_archived uuid,
  player_1_name_snapshot text,
  player_2_name_snapshot text,
  player_1_base_team_snapshot text,
  player_2_base_team_snapshot text,
  is_surrender boolean NOT NULL DEFAULT false,
  no_show_resolution text
);
ALTER TABLE public.matches ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.match_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  match_id uuid NOT NULL REFERENCES public.matches(id) ON DELETE CASCADE,
  submitted_by uuid REFERENCES public.players(id) ON DELETE SET NULL,
  proposed_score_1 integer NOT NULL,
  proposed_score_2 integer NOT NULL,
  notes text,
  status text NOT NULL DEFAULT 'pending',
  reviewed_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  proposed_winner_player_id uuid,
  screenshot_path text,
  submitted_at timestamptz NOT NULL DEFAULT now(),
  ai_review_status text NOT NULL DEFAULT 'not_configured',
  ai_review_notes text
);
ALTER TABLE public.match_reports ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE ON public.match_reports TO authenticated;

CREATE TABLE public.match_attendance (
  match_id uuid NOT NULL REFERENCES public.matches(id) ON DELETE CASCADE,
  player_id uuid NOT NULL REFERENCES public.players(id) ON DELETE CASCADE,
  checked_in_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (match_id, player_id)
);

CREATE TABLE public.archived_players (
  id uuid PRIMARY KEY,
  tournament_id uuid,
  group_id uuid,
  display_name text NOT NULL,
  base_team_name text,
  status text NOT NULL DEFAULT 'withdrawn',
  created_at timestamptz,
  archived_at timestamptz NOT NULL DEFAULT now(),
  archive_reason text NOT NULL DEFAULT 'account_deleted'
);

CREATE TABLE public.match_result_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  match_id uuid NOT NULL,
  admin_user_id uuid NOT NULL,
  old_score_1 integer,
  old_score_2 integer,
  new_score_1 integer NOT NULL,
  new_score_2 integer NOT NULL,
  reason text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.arena_notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  event_type text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  href text,
  reference_id uuid,
  read_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.admin_inbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  reference_id uuid,
  status text NOT NULL DEFAULT 'open',
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz,
  resolved_by uuid
);

-- Existing pre-chain trigger functions and triggers that later migrations replace.
CREATE OR REPLACE FUNCTION public.sync_club_reservation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER players_sync_club_reservation
AFTER INSERT OR DELETE OR UPDATE OF club_id, status ON public.players
FOR EACH ROW EXECUTE FUNCTION public.sync_club_reservation();

CREATE OR REPLACE FUNCTION private.close_registration_when_full()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  RETURN NEW;
END;
$$;

CREATE TRIGGER players_close_registration_when_full
AFTER INSERT OR UPDATE OF status ON public.players
FOR EACH ROW EXECUTE FUNCTION private.close_registration_when_full();

CREATE OR REPLACE FUNCTION private.advance_arena_bracket(p_tournament_id uuid)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  fixture_count integer;
  all_confirmed boolean;
BEGIN
  select count(*),coalesce(bool_and(status='confirmed'),false)
  into fixture_count, all_confirmed
  from public.matches
  where tournament_id = p_tournament_id;
END;
$$;

CREATE OR REPLACE FUNCTION private.process_arena_schedule()
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  tournament record;
BEGIN
  FOR tournament IN SELECT id FROM public.tournaments LOOP
    perform private.advance_arena_bracket(tournament.id);
    if exists (select 1 from public.matches m where m.tournament_id=tournament.id and m.status='reported') then
      NULL;
    end if;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_transition_match(
  p_match_id uuid,
  p_transition text,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
AS $$
DECLARE
  m public.matches%ROWTYPE;
  t timestamptz := statement_timestamp();
  no_show text := p_payload->>'no_show_resolution';
BEGIN
  SELECT * INTO m FROM public.matches WHERE id = p_match_id;
  UPDATE public.matches m
  SET no_show_resolution=coalesce(no_show,'admin_decision'),
   next_fixture_due_at=t+interval '12 hours' WHERE id=m.id;
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- The pre-chain account-deletion behavior is represented with synthetic logic:
-- archive the departing identity, preserve fixture snapshots and surrender state,
-- then allow the Auth FK cascade to remove the player row.
CREATE OR REPLACE FUNCTION private.archive_player_before_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $$
BEGIN
  INSERT INTO public.archived_players
    (id, tournament_id, group_id, display_name, status, created_at, archived_at, archive_reason)
  VALUES
    (OLD.id, OLD.tournament_id, OLD.group_id, OLD.display_name, OLD.status, OLD.created_at, statement_timestamp(), 'account_deleted')
  ON CONFLICT (id) DO NOTHING;

  UPDATE public.matches
  SET player_1_archived_id = OLD.id,
      player_1_name_snapshot = OLD.display_name,
      score_1 = 0,
      score_2 = 3,
      winner_player_id = player_2,
      is_surrender = true,
      no_show_resolution = 'player_1_surrender',
      status = 'confirmed'
  WHERE player_1 = OLD.id;

  UPDATE public.matches
  SET player_2_archived_id = OLD.id,
      player_2_name_snapshot = OLD.display_name,
      winner_player_id = NULL,
      winner_player_id_archived = OLD.id,
      score_1 = 0,
      score_2 = 3,
      status = 'confirmed'
  WHERE player_2 = OLD.id;

  RETURN OLD;
END;
$$;

CREATE TRIGGER archive_player_before_delete
BEFORE DELETE ON public.players
FOR EACH ROW EXECUTE FUNCTION private.archive_player_before_delete();

GRANT SELECT ON public.clubs TO anon, authenticated, service_role;
GRANT SELECT ON public.players TO authenticated, service_role;
GRANT SELECT ON public.matches TO authenticated, service_role;
GRANT SELECT ON public.tournaments TO authenticated, service_role;
GRANT SELECT ON public.tournament_admins TO anon, authenticated, service_role;
GRANT SELECT ON public.archived_players TO authenticated, service_role;
GRANT SELECT ON public.match_attendance TO authenticated, service_role;
GRANT SELECT ON public.match_result_audit TO service_role;
GRANT SELECT ON public.arena_notifications TO authenticated, service_role;
GRANT SELECT ON public.admin_inbox TO authenticated, service_role;
GRANT USAGE ON SCHEMA public, auth, storage, private TO anon, authenticated, service_role, supabase_auth_admin;
