-- Do not create knockout fixtures while a group-stage no-show decision is still open.
-- The scheduler records a both-absent fixture as a confirmed 0-0 placeholder so
-- it can stop the match timer, but the standings intentionally exclude its points.
-- Wait until the owner resolves/dismisses the related admin inbox item before
-- calculating qualifiers, otherwise provisional standings can lock in a bracket.

DO $guard$
DECLARE
  function_ddl text;
  old_fragment text := E'begin\n  select count(*),coalesce(bool_and(status=''confirmed''),false)';
  new_fragment text := E'begin\n  if exists (\n    select 1\n    from public.admin_inbox i\n    join public.matches m on m.id = i.reference_id\n    where m.tournament_id = p_tournament_id\n      and m.stage = ''group''\n      and m.no_show_resolution = ''both_absent''\n      and i.category = ''inactivity''\n      and i.status in (''open'', ''in_review'')\n  ) then\n    return;\n  end if;\n\n  select count(*),coalesce(bool_and(status=''confirmed''),false)';
BEGIN
  SELECT pg_get_functiondef('private.advance_arena_bracket(uuid)'::regprocedure)
    INTO function_ddl;

  IF strpos(function_ddl, old_fragment) = 0 THEN
    RAISE EXCEPTION 'advance_arena_bracket definition changed; refusing an unsafe patch';
  END IF;

  function_ddl := replace(function_ddl, old_fragment, new_fragment);
  EXECUTE function_ddl;
END;
$guard$;
