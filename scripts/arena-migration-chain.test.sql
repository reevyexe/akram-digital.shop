BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SELECT plan(28);

SELECT ok(
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='matches' AND column_name='no_show_reviewed_at'
  ),
  'matches has the durable no-show review marker'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='match_reports' AND column_name='ai_processing_consent_at'
  ),
  'match reports store the server-generated AI consent timestamp'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='match_reports' AND column_name='ai_processing_consent_version'
  ),
  'match reports store the consent version'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='match_reports' AND column_name='ai_review_started_at'
  ),
  'match reports store the AI review lease timestamp'
);

SELECT ok(
  to_regprocedure('public.is_active_auth_session(uuid,uuid)')::oid IS NOT NULL,
  'active-session verification function exists'
);

SELECT ok(
  NOT has_function_privilege('anon', to_regprocedure('public.is_active_auth_session(uuid,uuid)')::oid, 'EXECUTE')
  AND NOT has_function_privilege('authenticated', to_regprocedure('public.is_active_auth_session(uuid,uuid)')::oid, 'EXECUTE')
  AND has_function_privilege('service_role', to_regprocedure('public.is_active_auth_session(uuid,uuid)')::oid, 'EXECUTE'),
  'active-session verification is service-role only'
);

SELECT ok(
  to_regprocedure('public.is_recent_auth_session(uuid,uuid,integer)')::oid IS NOT NULL,
  'recent-session verification function exists'
);

SELECT ok(
  NOT has_function_privilege('anon', to_regprocedure('public.is_recent_auth_session(uuid,uuid,integer)')::oid, 'EXECUTE')
  AND NOT has_function_privilege('authenticated', to_regprocedure('public.is_recent_auth_session(uuid,uuid,integer)')::oid, 'EXECUTE')
  AND has_function_privilege('service_role', to_regprocedure('public.is_recent_auth_session(uuid,uuid,integer)')::oid, 'EXECUTE'),
  'recent-session verification is service-role only'
);

SELECT ok(
  to_regprocedure('private.has_active_session()')::oid IS NOT NULL
  AND NOT has_function_privilege('anon', to_regprocedure('private.has_active_session()')::oid, 'EXECUTE')
  AND has_function_privilege('authenticated', to_regprocedure('private.has_active_session()')::oid, 'EXECUTE'),
  'RLS session helper is available only to authenticated callers and service role'
);

SELECT ok(
  to_regprocedure('public.claim_arena_ai_review(uuid)')::oid IS NOT NULL,
  'AI review lease claim function exists'
);

SELECT ok(
  NOT has_function_privilege('anon', to_regprocedure('public.claim_arena_ai_review(uuid)')::oid, 'EXECUTE')
  AND NOT has_function_privilege('authenticated', to_regprocedure('public.claim_arena_ai_review(uuid)')::oid, 'EXECUTE')
  AND has_function_privilege('service_role', to_regprocedure('public.claim_arena_ai_review(uuid)')::oid, 'EXECUTE'),
  'AI review lease claim is service-role only'
);

SELECT ok(
  (SELECT relrowsecurity FROM pg_class WHERE oid='public.matches'::regclass)
  AND EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid='public.matches'::regclass
      AND polname='require_active_auth_session'
      AND NOT polpermissive
  ),
  'matches has the restrictive active-session RLS policy'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid='storage.objects'::regclass
      AND polname='require_active_auth_session_for_match_evidence'
      AND NOT polpermissive
  ),
  'match evidence storage has the restrictive active-session policy'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid='storage.objects'::regclass
      AND polname='uploader_remove_unlinked_evidence'
      AND polcmd='d'
      AND has_table_privilege('authenticated','storage.objects','DELETE')
      AND position('arena-match-evidence' in lower(pg_get_expr(polqual,polrelid))) > 0
      AND position('auth.uid' in lower(pg_get_expr(polqual,polrelid))) > 0
      AND position('private.has_active_session' in lower(pg_get_expr(polqual,polrelid))) > 0
      AND position('match_reports' in lower(pg_get_expr(polqual,polrelid))) > 0
  ),
  'evidence deletion is limited to the uploader and objects not linked to reports'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.match_reports'::regclass
      AND tgname='enforce_match_report_ai_consent'
      AND NOT tgisinternal
  ),
  'AI consent and submission timestamps are protected by a trigger'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid='public.match_reports'::regclass
      AND polname='match_report_ai_consent_choice'
      AND NOT polpermissive
  ),
  'match report inserts enforce the consent-or-manual-review choice'
);

SELECT ok(
  position('no_show_reviewed_at' in lower(pg_get_functiondef('private.advance_arena_bracket(uuid)'::regprocedure))) > 0,
  'bracket advancement checks the durable no-show review marker'
);

SELECT ok(
  position('no_show_reviewed_at' in lower(pg_get_functiondef('private.process_arena_schedule()'::regprocedure))) > 0,
  'scheduler checks the durable no-show review marker'
);

SELECT ok(
  position(
    'coalesce(m.player_1,m.player_1_archived_id)' in
    replace(lower(pg_get_functiondef('private.process_arena_schedule()'::regprocedure)), ' ', '')
  ) > 0,
  'scheduler recognizes archived player-one identities'
);

SELECT ok(
  position(
    'coalesce(m.player_2,m.player_2_archived_id)' in
    replace(lower(pg_get_functiondef('private.process_arena_schedule()'::regprocedure)), ' ', '')
  ) > 0,
  'scheduler recognizes archived player-two identities'
);

SELECT ok(
  position('for update skip locked' in lower(pg_get_functiondef('private.process_arena_schedule()'::regprocedure))) > 0,
  'scheduler uses row locks to prevent duplicate concurrent processing'
);

SELECT ok(
  position('no_show_reviewed_at' in lower(pg_get_functiondef('public.admin_transition_match(uuid,text,jsonb)'::regprocedure))) > 0,
  'owner fixture decisions stamp the durable no-show review marker'
);

SELECT ok(
  position('interval ''10 days''' in lower(pg_get_functiondef('private.close_registration_when_full()'::regprocedure))) > 0,
  'full registration schedules the tournament ten days after closure'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.players'::regclass
      AND tgname='players_close_registration_when_full'
      AND NOT tgisinternal
  ),
  'player registration invokes the full-capacity scheduling trigger'
);


SELECT ok(
  (SELECT p.prosecdef FROM pg_proc p WHERE p.oid = 'public.sync_club_reservation()'::regprocedure),
  'club reservation trigger runs with definer privileges'
);

SELECT ok(
  (
    SELECT p.proconfig @> ARRAY['search_path=""']
      AND position('public.clubs' in lower(pg_get_functiondef(p.oid))) > 0
      AND position('public.players' in lower(pg_get_functiondef(p.oid))) > 0
    FROM pg_proc p
    WHERE p.oid = 'public.sync_club_reservation()'::regprocedure
  ),
  'club reservation trigger uses an empty search_path and qualified table names'
);

SELECT ok(
  has_table_privilege(
    (SELECT pg_get_userbyid(p.proowner) FROM pg_proc p WHERE p.oid = 'public.sync_club_reservation()'::regprocedure),
    'public.clubs',
    'UPDATE'
  )
  AND has_table_privilege(
    (SELECT pg_get_userbyid(p.proowner) FROM pg_proc p WHERE p.oid = 'public.sync_club_reservation()'::regprocedure),
    'public.players',
    'SELECT'
  ),
  'trigger owner can read players and update club reservation state'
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
