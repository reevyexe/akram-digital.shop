-- Require an explicit administrator fixture decision before a both-absent
-- placeholder can be used for bracket progression or next-fixture scheduling.
ALTER TABLE public.matches
  ADD COLUMN IF NOT EXISTS no_show_reviewed_at timestamptz;

COMMENT ON COLUMN public.matches.no_show_reviewed_at IS
  'Server timestamp when an administrator explicitly resolved a fixture after a no-show review.';

DO $guard$
DECLARE
  item record;
  function_ddl text;
BEGIN
  FOR item IN
    SELECT *
    FROM (VALUES
      (
        'public.admin_transition_match(uuid,text,jsonb)'::regprocedure,
        E'no_show_resolution=coalesce(no_show,''admin_decision''),\n   next_fixture_due_at=t+interval ''12 hours'' WHERE id=m.id;',
        E'no_show_resolution=coalesce(no_show,''admin_decision''),\n   no_show_reviewed_at=t,\n   next_fixture_due_at=t+interval ''12 hours'' WHERE id=m.id;'
      ),
      (
        'private.advance_arena_bracket(uuid)'::regprocedure,
        E'begin\n  select count(*),coalesce(bool_and(status=''confirmed''),false)',
        E'begin\n  if exists (\n    select 1\n    from public.matches m\n    where m.tournament_id = p_tournament_id\n      and m.no_show_resolution = ''both_absent''\n      and m.no_show_reviewed_at is null\n  ) then\n    return;\n  end if;\n\n  select count(*),coalesce(bool_and(status=''confirmed''),false)'
      ),
      (
        'private.process_arena_schedule()'::regprocedure,
        E'    perform private.advance_arena_bracket(tournament.id);\n    if exists (select 1 from public.matches m where m.tournament_id=tournament.id and m.status=''reported'') then',
        E'    perform private.advance_arena_bracket(tournament.id);\n    if exists (\n      select 1 from public.matches m\n      where m.tournament_id=tournament.id\n        and m.no_show_resolution=''both_absent''\n        and m.no_show_reviewed_at is null\n    ) then\n      continue;\n    end if;\n    if exists (select 1 from public.matches m where m.tournament_id=tournament.id and m.status=''reported'') then'
      )
    ) AS patches(function_oid, old_fragment, new_fragment)
  LOOP
    SELECT pg_get_functiondef(item.function_oid) INTO function_ddl;

    IF strpos(function_ddl, item.old_fragment) = 0 THEN
      RAISE EXCEPTION 'Unexpected function definition for %; refusing an unsafe patch', item.function_oid;
    END IF;

    EXECUTE replace(function_ddl, item.old_fragment, item.new_fragment);
  END LOOP;
END;
$guard$;
