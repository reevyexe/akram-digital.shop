BEGIN;
SELECT plan(4);

SELECT ok(
  (SELECT p.prosecdef FROM pg_proc p WHERE p.oid = 'public.sync_club_reservation()'::regprocedure),
  'club reservation trigger runs with definer privileges'
);

SELECT ok(
  (SELECT p.proconfig @> ARRAY['search_path=""'] FROM pg_proc p WHERE p.oid = 'public.sync_club_reservation()'::regprocedure),
  'club reservation trigger uses an empty search_path'
);

SELECT ok(
  has_table_privilege(
    (SELECT pg_get_userbyid(p.proowner) FROM pg_proc p WHERE p.oid = 'public.sync_club_reservation()'::regprocedure),
    'public.clubs',
    'UPDATE'
  ),
  'trigger owner can update club reservation state'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger t
    WHERE t.tgrelid = 'public.players'::regclass
      AND t.tgname = 'players_sync_club_reservation'
      AND NOT t.tgisinternal
  ),
  'player deletion/update still invokes the club reservation trigger'
);

SELECT * FROM finish();
ROLLBACK;
