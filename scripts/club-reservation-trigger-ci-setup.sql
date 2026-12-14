-- Minimal disposable PostgreSQL fixture for the production club-reservation trigger.
-- This file is used only by the GitHub Actions PostgreSQL service.
DO $roles$
DECLARE
  role_name text;
BEGIN
  FOREACH role_name IN ARRAY ARRAY['anon', 'authenticated', 'service_role', 'supabase_auth_admin']
  LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = role_name) THEN
      EXECUTE format('CREATE ROLE %I NOLOGIN', role_name);
    END IF;
  END LOOP;
END;
$roles$;

CREATE TABLE public.clubs (
  id uuid PRIMARY KEY,
  is_reserved boolean NOT NULL DEFAULT false
);

CREATE TABLE public.players (
  id uuid PRIMARY KEY,
  club_id uuid REFERENCES public.clubs(id),
  status text NOT NULL
);

ALTER TABLE public.players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clubs ENABLE ROW LEVEL SECURITY;

-- Model the Auth -> player cascade and the restricted Auth deletion actor.
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
ALTER TABLE public.players
  ADD CONSTRAINT players_auth_user_fk
  FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;
GRANT USAGE ON SCHEMA auth TO supabase_auth_admin;
GRANT SELECT (id), DELETE ON auth.users TO supabase_auth_admin;

-- Model a pre-existing function ACL: CREATE OR REPLACE must not preserve
-- EXECUTE access granted to an unrelated custom role.
CREATE ROLE arena_unexpected_executor NOLOGIN;
CREATE OR REPLACE FUNCTION public.sync_club_reservation()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
  RETURN NULL;
END;
$function$;
GRANT EXECUTE ON FUNCTION public.sync_club_reservation()
  TO arena_unexpected_executor;
