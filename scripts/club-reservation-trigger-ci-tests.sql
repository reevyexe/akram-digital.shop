-- Recreate the exact trigger event definition read from the live project.
CREATE TRIGGER players_sync_club_reservation
AFTER INSERT OR DELETE OR UPDATE OF club_id, status
ON public.players
FOR EACH ROW
EXECUTE FUNCTION public.sync_club_reservation();

DO $assertions$
DECLARE
  function_oid oid := 'public.sync_club_reservation()'::regprocedure;
  role_oid oid;
BEGIN
  SELECT oid INTO role_oid
  FROM pg_roles
  WHERE rolname = 'arena_club_reservation_trigger';
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = function_oid
      AND p.prosecdef
      AND pg_get_userbyid(p.proowner) = 'arena_club_reservation_trigger'
      AND p.proconfig @> ARRAY['search_path=""']
      AND position('pg_advisory_xact_lock' IN lower(pg_get_functiondef(p.oid))) > 0
      AND position('club-reservation:' IN lower(pg_get_functiondef(p.oid))) > 0
      AND position('order by lock_key, c.id' IN lower(pg_get_functiondef(p.oid))) > 0
  ) THEN
    RAISE EXCEPTION 'Trigger function security, owner, search_path, or serialization lock is incorrect';
  END IF;

  IF has_function_privilege('anon', function_oid, 'EXECUTE')
     OR has_function_privilege('authenticated', function_oid, 'EXECUTE')
     OR has_function_privilege('service_role', function_oid, 'EXECUTE')
     OR has_function_privilege('supabase_auth_admin', function_oid, 'EXECUTE')
     OR has_function_privilege('arena_unexpected_executor', function_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'A client/service/custom role can directly execute the trigger function';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_roles r
    WHERE r.rolname = 'arena_club_reservation_trigger'
      AND NOT r.rolcanlogin
      AND NOT r.rolsuper
      AND NOT r.rolcreaterole
      AND NOT r.rolcreatedb
      AND NOT r.rolreplication
      AND NOT r.rolbypassrls
      AND NOT r.rolinherit
      AND NOT EXISTS (
        SELECT 1 FROM pg_auth_members m
        WHERE m.member = r.oid
           OR (
             m.roleid = r.oid
             AND (
               m.member <> (SELECT oid FROM pg_roles WHERE rolname = current_user)
               OR NOT m.admin_option
               OR m.inherit_option
               OR m.set_option
             )
           )
      )
  ) THEN
    RAISE EXCEPTION 'Trigger owner role has unsafe attributes or untrusted memberships';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_class c WHERE c.relowner = role_oid
  ) OR EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.proowner = role_oid AND p.oid <> function_oid
  ) OR EXISTS (
    SELECT 1 FROM pg_namespace n WHERE n.nspowner = role_oid
  ) OR EXISTS (
    SELECT 1 FROM pg_type t WHERE t.typowner = role_oid
  ) THEN
    RAISE EXCEPTION 'Trigger owner unexpectedly owns unrelated database objects';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_class c
    CROSS JOIN LATERAL aclexplode(c.relacl) acl
    WHERE acl.grantee = role_oid
  ) OR EXISTS (
    SELECT 1 FROM pg_attribute a
    JOIN pg_class c ON c.oid = a.attrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    CROSS JOIN LATERAL aclexplode(a.attacl) acl
    WHERE acl.grantee = role_oid
      AND NOT (
        n.nspname = 'public'
        AND (
          (c.relname = 'players' AND a.attname IN ('club_id', 'status')
            AND acl.privilege_type = 'SELECT')
          OR (c.relname = 'clubs' AND a.attname = 'id'
            AND acl.privilege_type = 'SELECT')
          OR (c.relname = 'clubs' AND a.attname = 'is_reserved'
            AND acl.privilege_type = 'UPDATE')
        )
      )
  ) OR EXISTS (
    SELECT 1 FROM pg_namespace n
    CROSS JOIN LATERAL aclexplode(n.nspacl) acl
    WHERE acl.grantee = role_oid
      AND NOT (n.nspname = 'public' AND acl.privilege_type = 'USAGE')
  ) OR EXISTS (
    SELECT 1 FROM pg_proc p
    CROSS JOIN LATERAL aclexplode(p.proacl) acl
    WHERE acl.grantee = role_oid
      AND NOT (p.oid = function_oid AND acl.privilege_type = 'EXECUTE')
  ) OR EXISTS (
    SELECT 1
    FROM pg_attribute a
    JOIN pg_class c ON c.oid = a.attrelid
    CROSS JOIN LATERAL aclexplode(a.attacl) acl
    WHERE acl.grantee = role_oid
      AND acl.is_grantable
  ) OR EXISTS (
    SELECT 1
    FROM pg_namespace n
    CROSS JOIN LATERAL aclexplode(n.nspacl) acl
    WHERE acl.grantee = role_oid
      AND acl.is_grantable
  ) OR EXISTS (
    SELECT 1
    FROM pg_shdepend d
    WHERE d.refclassid = 'pg_authid'::regclass
      AND d.refobjid = role_oid
      AND (
        (d.deptype = 'o'
          AND NOT (d.classid = 'pg_proc'::regclass AND d.objid = function_oid))
        OR d.deptype = 'i'
        OR (
          d.deptype = 'r'
          AND NOT (
            d.classid = 'pg_policy'::regclass
            AND d.objid IN (
              SELECT p.oid
              FROM pg_policy p
              WHERE p.polname IN (
                'club reservation trigger reads players',
                'club reservation trigger reads club ids',
                'club reservation trigger updates reservation flag'
              )
                AND p.polrelid IN ('public.players'::regclass, 'public.clubs'::regclass)
            )
          )
        )
        OR (
          d.deptype = 'a'
          AND NOT (
            (d.classid = 'pg_namespace'::regclass
              AND d.objid = 'public'::regnamespace AND d.objsubid = 0)
            OR (d.classid = 'pg_class'::regclass
              AND d.objid = 'public.players'::regclass
              AND d.objsubid IN (
                SELECT attnum FROM pg_attribute
                WHERE attrelid='public.players'::regclass
                  AND attname IN ('club_id','status') AND NOT attisdropped
              ))
            OR (d.classid = 'pg_class'::regclass
              AND d.objid = 'public.clubs'::regclass
              AND d.objsubid IN (
                SELECT attnum FROM pg_attribute
                WHERE attrelid='public.clubs'::regclass
                  AND attname IN ('id','is_reserved') AND NOT attisdropped
              ))
            OR (d.classid = 'pg_proc'::regclass
              AND d.objid = function_oid AND d.objsubid = 0)
          )
        )
      )
  ) THEN
    RAISE EXCEPTION 'Trigger owner has unrelated direct object privileges, grant options, or catalog dependencies';
  END IF;

  -- Reproduce the exact compound predicate from assertion 28 in the
  -- disposable PostgreSQL fixture, not just its individual subconditions.
  IF NOT (
    (
      SELECT p.prosecdef
        AND pg_get_userbyid(p.proowner) = 'arena_club_reservation_trigger'
        AND NOT has_function_privilege('anon', p.oid, 'EXECUTE')
        AND NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
        AND NOT has_function_privilege('service_role', p.oid, 'EXECUTE')
        AND NOT has_function_privilege('supabase_auth_admin', p.oid, 'EXECUTE')
      FROM pg_proc p
      WHERE p.oid = function_oid
    )
    AND EXISTS (
      SELECT 1 FROM pg_roles
      WHERE rolname = 'arena_club_reservation_trigger'
        AND NOT rolcanlogin
        AND NOT rolsuper
        AND NOT rolcreaterole
        AND NOT rolcreatedb
        AND NOT rolreplication
        AND NOT rolbypassrls
        AND NOT rolinherit
        AND NOT EXISTS (
          SELECT 1 FROM pg_auth_members m
          WHERE m.member = pg_roles.oid
             OR (
               m.roleid = pg_roles.oid
               AND (
                 m.member <> (SELECT oid FROM pg_roles WHERE rolname = current_user)
                 OR NOT m.admin_option
                 OR m.inherit_option
                 OR m.set_option
               )
             )
        )
    )
  ) THEN
    RAISE EXCEPTION 'Equivalent of Arena pgTAP assertion 28 failed in the isolated PostgreSQL fixture';
  END IF;

  IF NOT has_schema_privilege('arena_club_reservation_trigger', 'public', 'USAGE')
     OR has_schema_privilege('arena_club_reservation_trigger', 'public', 'CREATE')
     OR has_column_privilege('arena_club_reservation_trigger', 'public.players', 'club_id', 'SELECT') IS NOT TRUE
     OR has_column_privilege('arena_club_reservation_trigger', 'public.players', 'status', 'SELECT') IS NOT TRUE
     OR has_column_privilege('arena_club_reservation_trigger', 'public.clubs', 'id', 'SELECT') IS NOT TRUE
     OR has_column_privilege('arena_club_reservation_trigger', 'public.clubs', 'is_reserved', 'UPDATE') IS NOT TRUE
     OR has_table_privilege('arena_club_reservation_trigger', 'public.players', 'SELECT')
     OR has_table_privilege('arena_club_reservation_trigger', 'public.clubs', 'UPDATE') THEN
    RAISE EXCEPTION 'Trigger owner does not have the exact required schema/table-column privileges';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.players'::regclass
      AND polname = 'club reservation trigger reads players'
      AND polcmd = 'r'
      AND polroles @> ARRAY[(SELECT oid FROM pg_roles WHERE rolname='arena_club_reservation_trigger')]::oid[]
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.clubs'::regclass
      AND polname = 'club reservation trigger reads club ids'
      AND polcmd = 'r'
      AND polroles @> ARRAY[(SELECT oid FROM pg_roles WHERE rolname='arena_club_reservation_trigger')]::oid[]
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.clubs'::regclass
      AND polname = 'club reservation trigger updates reservation flag'
      AND polcmd = 'w'
      AND polroles @> ARRAY[(SELECT oid FROM pg_roles WHERE rolname='arena_club_reservation_trigger')]::oid[]
  ) THEN
    RAISE EXCEPTION 'Trigger owner RLS policies are missing or incorrectly scoped';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger t
    WHERE t.tgrelid = 'public.players'::regclass
      AND t.tgname = 'players_sync_club_reservation'
      AND NOT t.tgisinternal
      AND position('after insert or delete or update of club_id, status' IN lower(pg_get_triggerdef(t.oid, true))) > 0
  ) THEN
    RAISE EXCEPTION 'Player reservation trigger event definition is incorrect';
  END IF;
END;
$assertions$;

INSERT INTO auth.users (id) VALUES
  ('00000000-0000-4000-8000-000000002001'),
  ('00000000-0000-4000-8000-000000002002'),
  ('00000000-0000-4000-8000-000000002003');

INSERT INTO public.clubs (id) VALUES
  ('00000000-0000-4000-8000-000000001001'),
  ('00000000-0000-4000-8000-000000001002');

INSERT INTO public.players (id, club_id, status) VALUES
  ('00000000-0000-4000-8000-000000002001', '00000000-0000-4000-8000-000000001001', 'registered'),
  ('00000000-0000-4000-8000-000000002002', '00000000-0000-4000-8000-000000001001', 'active'),
  ('00000000-0000-4000-8000-000000002003', '00000000-0000-4000-8000-000000001002', 'registered');

DO $behavior$
BEGIN
  IF NOT (SELECT is_reserved FROM public.clubs WHERE id='00000000-0000-4000-8000-000000001001')
     OR NOT (SELECT is_reserved FROM public.clubs WHERE id='00000000-0000-4000-8000-000000001002') THEN
    RAISE EXCEPTION 'INSERT did not reserve clubs with registered/active players';
  END IF;
END;
$behavior$;

UPDATE public.players
SET club_id = '00000000-0000-4000-8000-000000001002'
WHERE id = '00000000-0000-4000-8000-000000002001';

UPDATE public.players
SET status = 'inactive'
WHERE id = '00000000-0000-4000-8000-000000002002';

DO $behavior$
BEGIN
  IF (SELECT is_reserved FROM public.clubs WHERE id='00000000-0000-4000-8000-000000001001')
     OR NOT (SELECT is_reserved FROM public.clubs WHERE id='00000000-0000-4000-8000-000000001002') THEN
    RAISE EXCEPTION 'UPDATE of club_id/status did not recalculate old and new clubs';
  END IF;
END;
$behavior$;

DELETE FROM public.players
WHERE id = '00000000-0000-4000-8000-000000002001';

DELETE FROM public.players
WHERE id = '00000000-0000-4000-8000-000000002003';

DO $behavior$
BEGIN
  IF (SELECT is_reserved FROM public.clubs WHERE id='00000000-0000-4000-8000-000000001001')
     OR (SELECT is_reserved FROM public.clubs WHERE id='00000000-0000-4000-8000-000000001002') THEN
    RAISE EXCEPTION 'DELETE did not release clubs after their last eligible player left';
  END IF;
END;
$behavior$;

-- Exercise the same Auth cascade actor used by Supabase Auth, without granting
-- it direct EXECUTE on the trigger function. The trigger must run as its definer.
INSERT INTO auth.users (id)
VALUES ('00000000-0000-4000-8000-000000005001');
INSERT INTO public.clubs (id)
VALUES ('00000000-0000-4000-8000-000000005002');
INSERT INTO public.players (id, club_id, status)
VALUES (
  '00000000-0000-4000-8000-000000005001',
  '00000000-0000-4000-8000-000000005002',
  'registered'
);

DO $behavior$
BEGIN
  IF NOT (SELECT is_reserved FROM public.clubs WHERE id='00000000-0000-4000-8000-000000005002') THEN
    RAISE EXCEPTION 'Auth-cascade fixture did not reserve the club before deletion';
  END IF;
END;
$behavior$;

SET ROLE supabase_auth_admin;
DELETE FROM auth.users
WHERE id = '00000000-0000-4000-8000-000000005001';
RESET ROLE;

DO $behavior$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.players
    WHERE id='00000000-0000-4000-8000-000000005001'
  ) THEN
    RAISE EXCEPTION 'Auth deletion actor did not cascade-delete the player';
  END IF;
  IF (SELECT is_reserved FROM public.clubs WHERE id='00000000-0000-4000-8000-000000005002') THEN
    RAISE EXCEPTION 'SECURITY DEFINER trigger did not release the club during Auth cascade';
  END IF;
END;
$behavior$;
