-- Give the club-reservation trigger a dedicated, non-login SECURITY DEFINER owner.
-- The owner can read only the two player columns used by the calculation,
-- and can read club IDs/update only the reservation flag. Explicit RLS
-- policies constrain it to these trigger-only operations.

DO $role$
DECLARE
  existing_role oid;
BEGIN
  SELECT oid INTO existing_role
  FROM pg_catalog.pg_roles
  WHERE rolname = 'arena_club_reservation_trigger';

  IF existing_role IS NULL THEN
    CREATE ROLE arena_club_reservation_trigger
      NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION
      NOLOGIN NOINHERIT NOBYPASSRLS;
  ELSIF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles r
    WHERE r.oid = existing_role
      AND (
        r.rolsuper
        OR r.rolcreaterole
        OR r.rolcreatedb
        OR r.rolreplication
        OR r.rolcanlogin
        OR r.rolinherit
        OR r.rolbypassrls
      )
  ) OR EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members m
    WHERE m.roleid = existing_role
       OR m.member = existing_role
  ) THEN
    RAISE EXCEPTION 'Existing arena_club_reservation_trigger role is not least-privilege.';
  END IF;
END;
$role$;

GRANT USAGE, CREATE ON SCHEMA public
  TO arena_club_reservation_trigger;

GRANT SELECT (club_id, status) ON public.players
  TO arena_club_reservation_trigger;
GRANT SELECT (id), UPDATE (is_reserved) ON public.clubs
  TO arena_club_reservation_trigger;

DROP POLICY IF EXISTS "club reservation trigger reads players"
  ON public.players;
CREATE POLICY "club reservation trigger reads players"
  ON public.players
  FOR SELECT
  TO arena_club_reservation_trigger
  USING (true);

DROP POLICY IF EXISTS "club reservation trigger reads club ids"
  ON public.clubs;
CREATE POLICY "club reservation trigger reads club ids"
  ON public.clubs
  FOR SELECT
  TO arena_club_reservation_trigger
  USING (true);

DROP POLICY IF EXISTS "club reservation trigger updates reservation flag"
  ON public.clubs;
CREATE POLICY "club reservation trigger updates reservation flag"
  ON public.clubs
  FOR UPDATE
  TO arena_club_reservation_trigger
  USING (true)
  WITH CHECK (true);

CREATE OR REPLACE FUNCTION public.sync_club_reservation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.club_id IS NOT NULL THEN
      UPDATE public.clubs AS c
      SET is_reserved = EXISTS (
        SELECT 1
        FROM public.players AS p
        WHERE p.club_id = OLD.club_id
          AND p.status IN ('registered', 'active')
      )
      WHERE c.id = OLD.club_id;
    END IF;
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE'
     AND OLD.club_id IS NOT NULL
     AND OLD.club_id IS DISTINCT FROM NEW.club_id THEN
    UPDATE public.clubs AS c
    SET is_reserved = EXISTS (
      SELECT 1
      FROM public.players AS p
      WHERE p.club_id = OLD.club_id
        AND p.status IN ('registered', 'active')
    )
    WHERE c.id = OLD.club_id;
  END IF;

  IF NEW.club_id IS NOT NULL THEN
    UPDATE public.clubs AS c
    SET is_reserved = EXISTS (
      SELECT 1
      FROM public.players AS p
      WHERE p.club_id = NEW.club_id
        AND p.status IN ('registered', 'active')
    )
    WHERE c.id = NEW.club_id;
  END IF;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION public.sync_club_reservation() IS
  'Maintains club reservation state through a non-login, least-privilege definer role with column grants and role-scoped RLS policies.';

REVOKE ALL ON FUNCTION public.sync_club_reservation()
  FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

-- The migration executor must be able to SET ROLE to transfer ownership.
-- Remove the temporary membership immediately after the transfer.
GRANT arena_club_reservation_trigger TO CURRENT_USER;

ALTER FUNCTION public.sync_club_reservation()
  OWNER TO arena_club_reservation_trigger;

REVOKE arena_club_reservation_trigger FROM CURRENT_USER;



REVOKE CREATE ON SCHEMA public
  FROM arena_club_reservation_trigger;

