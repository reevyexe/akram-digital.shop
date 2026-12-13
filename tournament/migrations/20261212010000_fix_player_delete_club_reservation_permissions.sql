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
    -- A non-superuser CREATEROLE executor is automatically granted ADMIN
    -- OPTION on roles it creates by the bootstrap superuser. Keep only that
    -- trusted executor membership, with neither INHERIT nor SET enabled.
    SELECT 1
    FROM pg_catalog.pg_auth_members m
    WHERE m.member = existing_role
       OR (
         m.roleid = existing_role
         AND (
           m.member <> (SELECT r.oid FROM pg_catalog.pg_roles r WHERE r.rolname = current_user)
           OR NOT m.admin_option
           OR m.inherit_option
           OR m.set_option
         )
       )
  ) OR EXISTS (
    -- Database ownership is broader than the trigger's required privileges.
    SELECT 1 FROM pg_catalog.pg_database d
    WHERE d.datdba = existing_role
  ) OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_class c
    WHERE c.relowner = existing_role
  ) OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc p
    WHERE p.proowner = existing_role
      AND p.oid IS DISTINCT FROM to_regprocedure('public.sync_club_reservation()')
  ) OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_namespace n
    WHERE n.nspowner = existing_role
  ) OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_type t
    WHERE t.typowner = existing_role
  ) OR EXISTS (
    -- Catch ownership of any catalog-tracked object class, including default
    -- ACLs, extensions, event triggers, publications, and other objects not
    -- covered by the explicit ownership checks above.
    SELECT 1
    FROM pg_catalog.pg_shdepend d
    WHERE d.refclassid = 'pg_catalog.pg_authid'::regclass
      AND d.refobjid = existing_role
      AND d.deptype = 'o'
      AND NOT (
        d.classid = 'pg_catalog.pg_proc'::regclass
        AND d.objid = to_regprocedure('public.sync_club_reservation()')
      )
  ) OR EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class c
    CROSS JOIN LATERAL aclexplode(c.relacl) acl
    WHERE acl.grantee = existing_role
  ) OR EXISTS (
    SELECT 1
    FROM pg_catalog.pg_attribute a
    JOIN pg_catalog.pg_class c ON c.oid = a.attrelid
    JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
    CROSS JOIN LATERAL aclexplode(a.attacl) acl
    WHERE acl.grantee = existing_role
      AND NOT (
        n.nspname = 'public'
        AND (
          (c.relname = 'players' AND a.attname IN ('club_id', 'status')
            AND acl.privilege_type = 'SELECT' AND NOT acl.is_grantable)
          OR (c.relname = 'clubs' AND a.attname = 'id'
            AND acl.privilege_type = 'SELECT' AND NOT acl.is_grantable)
          OR (c.relname = 'clubs' AND a.attname = 'is_reserved'
            AND acl.privilege_type = 'UPDATE' AND NOT acl.is_grantable)
        )
      )
  ) OR EXISTS (
    SELECT 1
    FROM pg_catalog.pg_namespace n
    CROSS JOIN LATERAL aclexplode(n.nspacl) acl
    WHERE acl.grantee = existing_role
      AND NOT (n.nspname = 'public' AND acl.privilege_type = 'USAGE' AND NOT acl.is_grantable)
  ) OR EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc p
    CROSS JOIN LATERAL aclexplode(p.proacl) acl
    WHERE acl.grantee = existing_role
      AND NOT (
        p.oid = to_regprocedure('public.sync_club_reservation()')
        AND p.proowner = existing_role
        AND acl.privilege_type = 'EXECUTE'
      )
  ) OR EXISTS (
    -- pg_shdepend catches direct ACLs outside the explicit schema, column,
    -- and function allowlist, including default and parameter ACLs.
    SELECT 1
    FROM pg_catalog.pg_shdepend d
    WHERE d.refclassid = 'pg_catalog.pg_authid'::regclass
      AND d.refobjid = existing_role
      AND (
        d.deptype = 'i'
        OR (
          d.deptype = 'a'
          AND NOT (
            (d.classid = 'pg_catalog.pg_namespace'::regclass
              AND d.objid = 'public'::regnamespace
              AND d.objsubid = 0)
            OR (
              d.classid = 'pg_catalog.pg_class'::regclass
              AND d.objid = 'public.players'::regclass
              AND d.objsubid IN (
                SELECT a.attnum
                FROM pg_catalog.pg_attribute a
                WHERE a.attrelid = 'public.players'::regclass
                  AND a.attname IN ('club_id', 'status')
                  AND NOT a.attisdropped
              )
            )
            OR (
              d.classid = 'pg_catalog.pg_class'::regclass
              AND d.objid = 'public.clubs'::regclass
              AND d.objsubid IN (
                SELECT a.attnum
                FROM pg_catalog.pg_attribute a
                WHERE a.attrelid = 'public.clubs'::regclass
                  AND a.attname IN ('id', 'is_reserved')
                  AND NOT a.attisdropped
              )
            )
            OR (
              d.classid = 'pg_catalog.pg_proc'::regclass
              AND d.objid = to_regprocedure('public.sync_club_reservation()')
              AND d.objsubid = 0
            )
          )
        )
      )
  ) OR EXISTS (
    -- Only the three reservation policies created below may name this role.
    SELECT 1
    FROM pg_catalog.pg_shdepend d
    WHERE d.refclassid = 'pg_catalog.pg_authid'::regclass
      AND d.refobjid = existing_role
      AND d.deptype = 'r'
      AND NOT (
        d.classid = 'pg_catalog.pg_policy'::regclass
        AND d.objid IN (
          SELECT p.oid
          FROM pg_catalog.pg_policy p
          WHERE p.polname IN (
            'club reservation trigger reads players',
            'club reservation trigger reads club ids',
            'club reservation trigger updates reservation flag'
          )
            AND p.polrelid IN (
              'public.players'::regclass,
              'public.clubs'::regclass
            )
        )
      )
  ) THEN
    RAISE EXCEPTION 'Existing arena_club_reservation_trigger role has unexpected attributes, memberships, ownership, or catalog-tracked ACLs outside the allowlist.';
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

-- Add a temporary SET-capable membership for ownership transfer and
-- replacement. The CREATEROLE creator's bootstrap ADMIN-only membership
-- remains separate and cannot be changed by that creator.
GRANT arena_club_reservation_trigger TO CURRENT_USER
  WITH INHERIT FALSE, SET TRUE;

-- On first application the executor owns the existing function and can
-- transfer it. On replay it is already owned by the dedicated role.
DO $transfer$
DECLARE
  existing_owner oid;
  executor_oid oid;
  trigger_owner_oid oid;
BEGIN
  SELECT p.proowner INTO existing_owner
  FROM pg_catalog.pg_proc p
  WHERE p.oid = 'public.sync_club_reservation()'::regprocedure;

  SELECT oid INTO executor_oid
  FROM pg_catalog.pg_roles
  WHERE rolname = current_user;

  SELECT oid INTO trigger_owner_oid
  FROM pg_catalog.pg_roles
  WHERE rolname = 'arena_club_reservation_trigger';

  IF existing_owner = executor_oid THEN
    EXECUTE 'ALTER FUNCTION public.sync_club_reservation() OWNER TO arena_club_reservation_trigger';
  ELSIF existing_owner IS DISTINCT FROM trigger_owner_oid THEN
    RAISE EXCEPTION 'sync_club_reservation() has an unexpected owner; refusing to replace it';
  END IF;
END;
$transfer$;

-- CREATE OR REPLACE and ACL maintenance must run as the function owner.
SET ROLE arena_club_reservation_trigger;

CREATE OR REPLACE FUNCTION public.sync_club_reservation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  old_club_id public.clubs.id%TYPE;
  new_club_id public.clubs.id%TYPE;
  club_lock record;
BEGIN
  IF TG_OP IN ('DELETE', 'UPDATE') THEN
    old_club_id := OLD.club_id;
  END IF;

  IF TG_OP IN ('INSERT', 'UPDATE') THEN
    new_club_id := NEW.club_id;
  END IF;

  -- Serialize recalculations with transaction-scoped advisory locks.
  -- Do not use FOR UPDATE on clubs here: concurrent player INSERTs already
  -- hold FK KEY SHARE locks on the parent club row, and upgrading multiple
  -- concurrent KEY SHARE locks to FOR UPDATE can deadlock.
  -- Acquire locks in stable advisory-key order, then UUID as a tie-breaker.
  -- Ordering by the actual key prevents deadlocks even if distinct club IDs
  -- collide to the same 64-bit advisory-lock key.
  FOR club_lock IN
    SELECT
      c.id,
      pg_catalog.hashtextextended('club-reservation:' || c.id::text, 0::bigint) AS lock_key
    FROM public.clubs AS c
    WHERE c.id IN (old_club_id, new_club_id)
    ORDER BY lock_key, c.id
  LOOP
    PERFORM pg_catalog.pg_advisory_xact_lock(club_lock.lock_key);
  END LOOP;

  IF TG_OP = 'DELETE' THEN
    IF old_club_id IS NOT NULL THEN
      UPDATE public.clubs AS c
      SET is_reserved = EXISTS (
        SELECT 1
        FROM public.players AS p
        WHERE p.club_id = old_club_id
          AND p.status IN ('registered', 'active')
      )
      WHERE c.id = old_club_id;
    END IF;
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE'
     AND old_club_id IS NOT NULL
     AND old_club_id IS DISTINCT FROM new_club_id THEN
    UPDATE public.clubs AS c
    SET is_reserved = EXISTS (
      SELECT 1
      FROM public.players AS p
      WHERE p.club_id = old_club_id
        AND p.status IN ('registered', 'active')
    )
    WHERE c.id = old_club_id;
  END IF;

  IF new_club_id IS NOT NULL THEN
    UPDATE public.clubs AS c
    SET is_reserved = EXISTS (
      SELECT 1
      FROM public.players AS p
      WHERE p.club_id = new_club_id
        AND p.status IN ('registered', 'active')
    )
    WHERE c.id = new_club_id;
  END IF;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION public.sync_club_reservation() IS
  'Maintains club reservation state through a non-login, least-privilege definer role with column grants, role-scoped RLS policies, and serialized per-club recalculation.';

REVOKE ALL ON FUNCTION public.sync_club_reservation()
  FROM PUBLIC, anon, authenticated, service_role, supabase_auth_admin;

DO $function_acl$
DECLARE
  grantee record;
BEGIN
  FOR grantee IN
    SELECT DISTINCT r.rolname
    FROM pg_catalog.pg_proc p
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(p.proacl, pg_catalog.acldefault('f', p.proowner))
    ) acl
    JOIN pg_catalog.pg_roles r ON r.oid = acl.grantee
    WHERE p.oid = 'public.sync_club_reservation()'::regprocedure
      AND acl.grantee <> p.proowner
  LOOP
    EXECUTE format(
      'REVOKE ALL PRIVILEGES ON FUNCTION public.sync_club_reservation() FROM %I',
      grantee.rolname
    );
  END LOOP;
END;
$function_acl$;

RESET ROLE;

-- Remove the temporary SET-capable grant. The trusted creator ADMIN-only
-- membership, if PostgreSQL created one, remains with SET and INHERIT false.
REVOKE arena_club_reservation_trigger FROM CURRENT_USER;

REVOKE CREATE ON SCHEMA public
  FROM arena_club_reservation_trigger;
