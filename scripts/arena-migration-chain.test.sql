-- Executed by both the private local-baseline runner and the synthetic data-free CI baseline.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SELECT plan(75);

-- Exercise the exact Auth cascade that previously failed. All fixtures are
-- synthetic and the surrounding test transaction rolls them back.
INSERT INTO auth.users (id, email)
VALUES
  ('00000000-0000-4000-8000-000000000101', 'arena-delete-trigger-test-1@example.invalid'),
  ('00000000-0000-4000-8000-000000000104', 'arena-delete-trigger-test-2@example.invalid'),
  ('00000000-0000-4000-8000-000000000108', 'arena-qa-owner@example.invalid'),
  ('00000000-0000-4000-8000-000000000109', 'arena-qa-active@example.invalid'),
  ('00000000-0000-4000-8000-000000000110', 'arena-qa-waitlisted@example.invalid'),
  ('00000000-0000-4000-8000-000000000111', 'arena-qa-banned@example.invalid'),
  ('00000000-0000-4000-8000-000000000112', 'arena-qa-instagram-target@example.invalid');

INSERT INTO auth.sessions (id, user_id, created_at, not_after)
VALUES
  ('00000000-0000-4000-8000-000000000201', '00000000-0000-4000-8000-000000000101', statement_timestamp() - interval '5 minutes', statement_timestamp() + interval '1 hour'),
  ('00000000-0000-4000-8000-000000000202', '00000000-0000-4000-8000-000000000101', statement_timestamp() - interval '11 minutes', statement_timestamp() + interval '1 hour'),
  ('00000000-0000-4000-8000-000000000203', '00000000-0000-4000-8000-000000000101', statement_timestamp() - interval '1 minute', statement_timestamp() - interval '1 second'),
  ('00000000-0000-4000-8000-000000000204', '00000000-0000-4000-8000-000000000104', statement_timestamp() - interval '1 minute', statement_timestamp() + interval '1 hour'),
  ('00000000-0000-4000-8000-000000000208', '00000000-0000-4000-8000-000000000108', statement_timestamp() - interval '1 minute', statement_timestamp() + interval '1 hour'),
  ('00000000-0000-4000-8000-000000000209', '00000000-0000-4000-8000-000000000109', statement_timestamp() - interval '1 minute', statement_timestamp() + interval '1 hour'),
  ('00000000-0000-4000-8000-000000000210', '00000000-0000-4000-8000-000000000110', statement_timestamp() - interval '1 minute', statement_timestamp() + interval '1 hour'),
  ('00000000-0000-4000-8000-000000000211', '00000000-0000-4000-8000-000000000111', statement_timestamp() - interval '1 minute', statement_timestamp() + interval '1 hour'),
  ('00000000-0000-4000-8000-000000000212', '00000000-0000-4000-8000-000000000112', statement_timestamp() - interval '1 minute', statement_timestamp() + interval '1 hour');

INSERT INTO public.tournaments (id, name, status, max_players)
VALUES (
  '00000000-0000-4000-8000-000000000102',
  'Arena deletion trigger test',
  'registration_open',
  16
);

INSERT INTO public.clubs (id, name, region, country, sort_order)
SELECT
  '00000000-0000-4000-8000-000000000103',
  'Arena deletion trigger test club',
  'Europe',
  'Test country',
  COALESCE(MAX(sort_order), 0) + 1000
FROM public.clubs;

INSERT INTO public.players (
  id, tournament_id, email, email_verified, display_name, club_id, status, instagram_url
)
VALUES
  (
    '00000000-0000-4000-8000-000000000101',
    '00000000-0000-4000-8000-000000000102',
    'arena-delete-trigger-test-1@example.invalid',
    true,
    'Arena Deletion Trigger Test Player One',
    '00000000-0000-4000-8000-000000000103',
    'registered',
    NULL
  ),
  (
    '00000000-0000-4000-8000-000000000104',
    '00000000-0000-4000-8000-000000000102',
    'arena-delete-trigger-test-2@example.invalid',
    true,
    'Arena Deletion Trigger Test Player Two',
    '00000000-0000-4000-8000-000000000103',
    'registered',
    NULL
  ),
  ('00000000-0000-4000-8000-000000000108','00000000-0000-4000-8000-000000000102','arena-qa-owner@example.invalid',true,'Arena QA Owner',NULL,'registered','https://instagram.com/arena_qa_owner'),
  ('00000000-0000-4000-8000-000000000109','00000000-0000-4000-8000-000000000102','arena-qa-active@example.invalid',true,'Arena QA Active',NULL,'active','https://instagram.com/arena_qa_active'),
  ('00000000-0000-4000-8000-000000000110','00000000-0000-4000-8000-000000000102','arena-qa-waitlisted@example.invalid',true,'Arena QA Waitlisted',NULL,'waitlisted','https://instagram.com/arena_qa_waitlisted'),
  ('00000000-0000-4000-8000-000000000111','00000000-0000-4000-8000-000000000102','arena-qa-banned@example.invalid',true,'Arena QA Banned',NULL,'active','https://instagram.com/arena_qa_banned'),
  ('00000000-0000-4000-8000-000000000112','00000000-0000-4000-8000-000000000102','arena-qa-target@example.invalid',true,'Arena QA Instagram Target',NULL,'registered','https://instagram.com/arena_qa_target');
INSERT INTO public.tournament_admins (user_id,role)
VALUES ('00000000-0000-4000-8000-000000000108','owner');
UPDATE public.players SET is_banned=true WHERE id='00000000-0000-4000-8000-000000000111';

INSERT INTO public.matches (
  id, tournament_id, player_1, player_2, stage, match_number, status,
  preparation_started_at, result_deadline_at
)
VALUES (
  '00000000-0000-4000-8000-000000000105',
  '00000000-0000-4000-8000-000000000102',
  '00000000-0000-4000-8000-000000000101',
  '00000000-0000-4000-8000-000000000104',
  'group',
  1,
  'scheduled',
  statement_timestamp() - interval '13 hours',
  statement_timestamp() + interval '1 hour'
);

INSERT INTO public.match_reports (
  id, match_id, submitted_by, proposed_score_1, proposed_score_2, status,
  ai_processing_consent_version
)
VALUES (
  '00000000-0000-4000-8000-000000000106',
  '00000000-0000-4000-8000-000000000105',
  '00000000-0000-4000-8000-000000000101',
  2,
  1,
  'pending',
  '2026-12-10-v1'
), (
  '00000000-0000-4000-8000-000000000107',
  '00000000-0000-4000-8000-000000000105',
  '00000000-0000-4000-8000-000000000104',
  0,
  2,
  'pending',
  NULL
);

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
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'match_reports'
      AND policyname = 'match_report_winner_submits'
      AND permissive = 'RESTRICTIVE'
      AND cmd = 'INSERT'
      AND roles @> ARRAY['authenticated']::name[]
      AND position('proposed_score_1' in lower(with_check)) > 0
      AND position('proposed_score_2' in lower(with_check)) > 0
      AND position('proposed_winner_player_id' in lower(with_check)) > 0
      AND position('group' in lower(with_check)) > 0
      AND position('auth.uid' in lower(with_check)) > 0
  ),
  'RLS restricts screenshot submission to the winner, with either participant allowed for a group-stage draw'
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

SELECT is(
  public.is_active_auth_session(
    '00000000-0000-4000-8000-000000000201'::uuid,
    '00000000-0000-4000-8000-000000000101'::uuid
  ),
  true,
  'active-session verification accepts a live session belonging to its user'
);

SELECT ok(
  NOT public.is_active_auth_session(
    '00000000-0000-4000-8000-000000000203'::uuid,
    '00000000-0000-4000-8000-000000000101'::uuid
  ),
  'active-session verification rejects an expired session'
);

SELECT ok(
  NOT public.is_active_auth_session(
    '00000000-0000-4000-8000-000000000204'::uuid,
    '00000000-0000-4000-8000-000000000101'::uuid
  ),
  'active-session verification rejects a session owned by another user'
);

SELECT ok(
  to_regprocedure('public.is_recent_auth_session(uuid,uuid,integer)')::oid IS NOT NULL,
  'recent-session verification function exists'
);

SELECT is(
  public.is_recent_auth_session(
    '00000000-0000-4000-8000-000000000201'::uuid,
    '00000000-0000-4000-8000-000000000101'::uuid,
    600
  ),
  true,
  'recent-session verification accepts a fresh active session for its owner'
);

SELECT ok(
  NOT public.is_recent_auth_session(
    '00000000-0000-4000-8000-000000000202',
    '00000000-0000-4000-8000-000000000101',
    600
  ),
  'recent-session verification rejects a stale session'
);

SELECT ok(
  NOT public.is_recent_auth_session(
    '00000000-0000-4000-8000-000000000203',
    '00000000-0000-4000-8000-000000000101',
    600
  ),
  'recent-session verification rejects an expired session'
);

SELECT ok(
  NOT public.is_recent_auth_session(
    '00000000-0000-4000-8000-000000000204',
    '00000000-0000-4000-8000-000000000101',
    600
  ),
  'recent-session verification rejects a session belonging to another user'
);

SELECT ok(
  NOT has_function_privilege('anon', to_regprocedure('public.is_recent_auth_session(uuid,uuid,integer)')::oid, 'EXECUTE')
  AND NOT has_function_privilege('authenticated', to_regprocedure('public.is_recent_auth_session(uuid,uuid,integer)')::oid, 'EXECUTE')
  AND has_function_privilege('service_role', to_regprocedure('public.is_recent_auth_session(uuid,uuid,integer)')::oid, 'EXECUTE'),
  'recent-session verification is service-role only'
);

SELECT ok(
  NOT has_function_privilege('anon', to_regprocedure('private.can_post()')::oid, 'EXECUTE')
  AND has_function_privilege('authenticated', to_regprocedure('private.can_post()')::oid, 'EXECUTE'),
  'can_post is not callable by anon and remains available to authenticated users'
);

SELECT ok(
  has_schema_privilege('anon', 'private', 'USAGE')
  AND has_function_privilege('anon', to_regprocedure('private.is_arena_admin()')::oid, 'EXECUTE')
  AND has_function_privilege('authenticated', to_regprocedure('private.is_arena_admin()')::oid, 'EXECUTE')
  AND private.is_arena_admin() IS FALSE,
  'anonymous callers can evaluate the owner helper but cannot become an owner'
);

SELECT ok(
  NOT has_function_privilege('anon', to_regprocedure('private.is_arena_staff()')::oid, 'EXECUTE')
  AND has_function_privilege('authenticated', to_regprocedure('private.is_arena_staff()')::oid, 'EXECUTE'),
  'is_arena_staff remains authenticated-only'
);

SELECT ok(
  NOT has_function_privilege('anon', to_regprocedure('private.visible_instagram_url(uuid)')::oid, 'EXECUTE')
  AND has_function_privilege('authenticated', to_regprocedure('private.visible_instagram_url(uuid)')::oid, 'EXECUTE'),
  'visible_instagram_url is not callable by anon and remains available to authenticated users'
);

-- Delete the synthetic Auth user as the test connection. The player-delete
-- trigger itself runs as its dedicated SECURITY DEFINER owner, matching the
-- privilege boundary exercised by a Supabase Auth cascade.
DELETE FROM auth.users
WHERE id = '00000000-0000-4000-8000-000000000101';

SELECT ok(
  NOT public.is_recent_auth_session(
    '00000000-0000-4000-8000-000000000201'::uuid,
    '00000000-0000-4000-8000-000000000101'::uuid,
    600
  ),
  'deleting an Auth user removes the session freshness record'
);

SELECT ok(
  NOT public.is_active_auth_session(
    '00000000-0000-4000-8000-000000000201'::uuid,
    '00000000-0000-4000-8000-000000000101'::uuid
  ),
  'deleting an Auth user revokes the exact active-session record'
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
  position('ai_processing_consent_version' in pg_get_functiondef('public.claim_arena_ai_review(uuid)'::regprocedure)) > 0
  AND position('ai_processing_consent_at' in pg_get_functiondef('public.claim_arena_ai_review(uuid)'::regprocedure)) > 0,
  'AI review lease claim requires the versioned consent record'
);

SELECT ok(
  NOT public.claim_arena_ai_review('00000000-0000-4000-8000-000000000107'::uuid),
  'AI review lease refuses a report without the consent attestation'
);

SELECT is(
  public.claim_arena_ai_review('00000000-0000-4000-8000-000000000106'::uuid),
  true,
  'AI review lease grants the first eligible claim'
);

SELECT ok(
  NOT public.claim_arena_ai_review('00000000-0000-4000-8000-000000000106'::uuid),
  'AI review lease rejects a concurrent claim while the first claim is fresh'
);

UPDATE public.match_reports
SET ai_review_started_at = statement_timestamp() - interval '6 minutes'
WHERE id = '00000000-0000-4000-8000-000000000106';

SELECT is(
  public.claim_arena_ai_review('00000000-0000-4000-8000-000000000106'::uuid),
  true,
  'AI review lease allows recovery after the five-minute claim timeout'
);

UPDATE public.match_reports
SET ai_review_status = 'clear'
WHERE id = '00000000-0000-4000-8000-000000000106';

SELECT ok(
  NOT public.claim_arena_ai_review('00000000-0000-4000-8000-000000000106'::uuid),
  'AI review lease refuses to reclaim a completed review'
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
  position('insert into public.matches' in lower(pg_get_functiondef('private.close_registration_when_full()'::regprocedure))) > 0
  AND position('scheduled_start_at' in lower(pg_get_functiondef('private.close_registration_when_full()'::regprocedure))) = 0,
  'full registration retains the existing group draw without overriding the owner-selected start date'
);
SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger t
    JOIN pg_proc p ON p.oid=t.tgfoid
    WHERE t.tgrelid='public.match_attendance'::regclass
      AND t.tgname='lock_match_attendance_window'
      AND p.proname='lock_match_attendance_window'
      AND NOT t.tgisinternal
  ),
  'check-in inserts are serialized with fixture deadline processing'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_trigger t
    JOIN pg_proc p ON p.oid=t.tgfoid
    WHERE t.tgrelid='public.match_reports'::regclass
      AND t.tgname='lock_match_report_submission_window'
      AND p.proname='lock_match_report_submission_window'
      AND NOT t.tgisinternal
  ),
  'screenshot submissions are serialized with fixture deadline processing'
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


-- Emit each assertion-28 input separately so a failed compound check is diagnosable.
SELECT diag(
  'club reservation trigger security: ' || jsonb_build_object(
    'security_definer', p.prosecdef,
    'owner', pg_get_userbyid(p.proowner),
    'anon_execute', has_function_privilege('anon', p.oid, 'EXECUTE'),
    'authenticated_execute', has_function_privilege('authenticated', p.oid, 'EXECUTE'),
    'service_role_execute', has_function_privilege('service_role', p.oid, 'EXECUTE'),
    'supabase_auth_admin_execute', has_function_privilege('supabase_auth_admin', p.oid, 'EXECUTE'),
    'role_exists', r.oid IS NOT NULL,
    'role_can_login', r.rolcanlogin,
    'role_superuser', r.rolsuper,
    'role_create_role', r.rolcreaterole,
    'role_create_db', r.rolcreatedb,
    'role_replication', r.rolreplication,
    'role_bypass_rls', r.rolbypassrls,
    'role_inherit', r.rolinherit,
    'members_of_trigger_role', (
      SELECT count(*) FROM pg_auth_members m WHERE m.roleid = r.oid
    ),
    'roles_trigger_role_belongs_to', (
      SELECT count(*) FROM pg_auth_members m WHERE m.member = r.oid
    )
  )::text
)
FROM pg_proc p
LEFT JOIN pg_roles r
  ON r.rolname = 'arena_club_reservation_trigger'
WHERE p.oid = 'public.sync_club_reservation()'::regprocedure;


SELECT ok(
  (
    SELECT p.prosecdef
      AND pg_get_userbyid(p.proowner) = 'arena_club_reservation_trigger'
      AND NOT has_function_privilege('anon', p.oid, 'EXECUTE')
      AND NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
      AND NOT has_function_privilege('service_role', p.oid, 'EXECUTE')
      AND NOT has_function_privilege('supabase_auth_admin', p.oid, 'EXECUTE')
    FROM pg_proc p
    WHERE p.oid = 'public.sync_club_reservation()'::regprocedure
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
      -- Only the trusted migration executor may retain the unavoidable
      -- creator ADMIN grant; it must not inherit or SET ROLE to this owner.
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
  AND NOT EXISTS (
    SELECT 1
    FROM pg_shdepend d
    WHERE d.refclassid = 'pg_authid'::regclass
      AND d.refobjid = (SELECT oid FROM pg_roles WHERE rolname='arena_club_reservation_trigger')
      AND (
        (d.deptype = 'o'
          AND NOT (d.classid = 'pg_proc'::regclass AND d.objid = 'public.sync_club_reservation()'::regprocedure))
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
              AND d.objid = 'public.sync_club_reservation()'::regprocedure
              AND d.objsubid = 0)
          )
        )
      )
  ),
  'club reservation trigger uses a non-login, non-bypass, non-inheriting owner with no client execute grant'
);

SELECT ok(
  (
    SELECT p.proconfig @> ARRAY['search_path=""']
      AND position('public.clubs' in lower(pg_get_functiondef(p.oid))) > 0
      AND position('public.players' in lower(pg_get_functiondef(p.oid))) > 0
      AND position('pg_advisory_xact_lock' in lower(pg_get_functiondef(p.oid))) > 0
      AND position('club-reservation:' in lower(pg_get_functiondef(p.oid))) > 0
      AND position('order by lock_key, c.id' in lower(pg_get_functiondef(p.oid))) > 0
    FROM pg_proc p
    WHERE p.oid = 'public.sync_club_reservation()'::regprocedure
  )
  AND has_schema_privilege('arena_club_reservation_trigger', 'public', 'USAGE')
  AND NOT has_schema_privilege('arena_club_reservation_trigger', 'public', 'CREATE'),
  'club reservation trigger uses an empty search_path and qualified table names'
);

SELECT ok(
  has_column_privilege('arena_club_reservation_trigger', 'public.players', 'club_id', 'SELECT')
  AND has_column_privilege('arena_club_reservation_trigger', 'public.players', 'status', 'SELECT')
  AND NOT has_table_privilege('arena_club_reservation_trigger', 'public.players', 'SELECT')
  AND has_column_privilege('arena_club_reservation_trigger', 'public.clubs', 'id', 'SELECT')
  AND has_column_privilege('arena_club_reservation_trigger', 'public.clubs', 'is_reserved', 'UPDATE')
  AND NOT has_table_privilege('arena_club_reservation_trigger', 'public.clubs', 'UPDATE')
  AND NOT EXISTS (
    SELECT 1
    FROM pg_attribute a
    JOIN pg_class c ON c.oid=a.attrelid
    CROSS JOIN LATERAL aclexplode(a.attacl) acl
    WHERE acl.grantee=(SELECT oid FROM pg_roles WHERE rolname='arena_club_reservation_trigger')
      AND acl.is_grantable
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_namespace n
    CROSS JOIN LATERAL aclexplode(n.nspacl) acl
    WHERE acl.grantee=(SELECT oid FROM pg_roles WHERE rolname='arena_club_reservation_trigger')
      AND acl.is_grantable
  )
  AND EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'players'
      AND policyname = 'club reservation trigger reads players'
      AND roles @> ARRAY['arena_club_reservation_trigger']::name[]
  )
  AND EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'clubs'
      AND policyname = 'club reservation trigger reads club ids'
      AND roles @> ARRAY['arena_club_reservation_trigger']::name[]
  )
  AND EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'clubs'
      AND policyname = 'club reservation trigger updates reservation flag'
      AND roles @> ARRAY['arena_club_reservation_trigger']::name[]
  )
  AND (
    SELECT count(*) = 4
    FROM information_schema.column_privileges
    WHERE grantee = 'arena_club_reservation_trigger'
      AND table_schema = 'public'
      AND table_name IN ('players', 'clubs')
  ),
  'trigger owner has only the required column grants and role-scoped RLS policies'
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



SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM auth.users
    WHERE id = '00000000-0000-4000-8000-000000000101'
  ),
  'first Auth user deletion completes and fires the protected player trigger'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM public.players
    WHERE id = '00000000-0000-4000-8000-000000000101'
  ),
  'first player row cascades out with the Auth user'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM public.archived_players
    WHERE id = '00000000-0000-4000-8000-000000000101'
      AND archive_reason = 'account_deleted'
  ),
  'first deleted player identity remains in the archive'
);

SELECT ok(
  (
    SELECT is_reserved = true
    FROM public.clubs
    WHERE id = '00000000-0000-4000-8000-000000000103'
  ),
  'club remains reserved while the second registered player remains'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM public.matches
    WHERE id = '00000000-0000-4000-8000-000000000105'
      AND player_1 IS NULL
      AND player_1_archived_id = '00000000-0000-4000-8000-000000000101'
      AND player_1_name_snapshot = 'Arena Deletion Trigger Test Player One'
      AND status = 'confirmed'
      AND score_1 = 0
      AND score_2 = 3
      AND winner_player_id = '00000000-0000-4000-8000-000000000104'
      AND is_surrender = true
      AND no_show_resolution = 'player_1_surrender'
  ),
  'scheduled match is preserved as a 3-0 surrender win when one player deletes their account'
);

DELETE FROM auth.users
WHERE id = '00000000-0000-4000-8000-000000000104';

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM auth.users
    WHERE id = '00000000-0000-4000-8000-000000000104'
  ),
  'second Auth user deletion completes and fires the protected player trigger'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM public.players
    WHERE id = '00000000-0000-4000-8000-000000000104'
  ),
  'second player row cascades out with the Auth user'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM public.archived_players
    WHERE id = '00000000-0000-4000-8000-000000000104'
      AND archive_reason = 'account_deleted'
  ),
  'second deleted player identity remains in the archive'
);

SELECT ok(
  (
    SELECT is_reserved = false
    FROM public.clubs
    WHERE id = '00000000-0000-4000-8000-000000000103'
  ),
  'club reservation is released after the last player is deleted'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM public.matches
    WHERE id = '00000000-0000-4000-8000-000000000105'
      AND player_2 IS NULL
      AND player_2_archived_id = '00000000-0000-4000-8000-000000000104'
      AND winner_player_id IS NULL
      AND winner_player_id_archived = '00000000-0000-4000-8000-000000000104'
      AND score_1 = 0
      AND score_2 = 3
      AND status = 'confirmed'
  ),
  'confirmed match score and archived winner survive deletion of the remaining player'
);

SELECT ok(
  NOT has_table_privilege('anon', 'public.player_profiles', 'SELECT')
  AND has_table_privilege('authenticated', 'public.player_profiles', 'SELECT'),
  'legacy player profile rows are no longer readable by anonymous clients'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public'
      AND tablename='player_profiles'
      AND policyname='Players can read own profile'
      AND cmd='SELECT'
      AND roles @> ARRAY['authenticated']::name[]
      AND position('auth.uid' in lower(qual)) > 0
  )
  AND NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public'
      AND tablename='player_profiles'
      AND policyname='Public can read player profiles'
  ),
  'legacy player profile SELECT policy is owner-scoped and public policy is absent'
);

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000108',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000108","session_id":"00000000-0000-4000-8000-000000000208"}',true);
SELECT ok(
  coalesce(private.visible_instagram_url('00000000-0000-4000-8000-000000000112')='https://instagram.com/arena_qa_target',false),
  'registered non-banned site owner can view another player Instagram link'
);

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000109',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000109","session_id":"00000000-0000-4000-8000-000000000209"}',true);
SELECT ok(
  coalesce(private.visible_instagram_url('00000000-0000-4000-8000-000000000112')='https://instagram.com/arena_qa_target',false),
  'active non-banned member can view another player Instagram link'
);

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000110',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000110","session_id":"00000000-0000-4000-8000-000000000210"}',true);
SELECT ok(
  private.visible_instagram_url('00000000-0000-4000-8000-000000000112') IS NULL,
  'waitlisted non-owner cannot view another player Instagram link'
);
SELECT ok(
  coalesce(private.visible_instagram_url('00000000-0000-4000-8000-000000000110')='https://instagram.com/arena_qa_waitlisted',false),
  'non-banned player can still view their own Instagram link'
);

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000111',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000111","session_id":"00000000-0000-4000-8000-000000000211"}',true);
SELECT ok(
  private.visible_instagram_url('00000000-0000-4000-8000-000000000112') IS NULL,
  'banned member cannot view another player Instagram link'
);

SELECT set_config('request.jwt.claim.sub','',true);
SELECT set_config('request.jwt.claims','{}',true);
SELECT ok(
  private.visible_instagram_url('00000000-0000-4000-8000-000000000112') IS NULL,
  'anonymous caller without an active Auth session cannot view Instagram links'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'private.is_arena_admin()'::regprocedure
      AND prosecdef
      AND proconfig @> ARRAY['search_path=""']
  ),
  'owner helper remains SECURITY DEFINER with an empty search_path'
);

SELECT ok(
  has_function_privilege('anon', 'private.community_poll_result_counts()', 'EXECUTE')
  AND EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'private.community_poll_result_counts()'::regprocedure
      AND prosecdef
      AND proconfig @> ARRAY['search_path=""']
  ),
  'anonymous visitors can read only the public aggregate poll-results view through its hardened helper'
);


INSERT INTO public.tournaments(id,name,status,max_players,rules_version)
VALUES ('00000000-0000-4000-8000-000000000501','Draw guard regression','registration_open',16,'arena-season-1-v1');

INSERT INTO auth.users(id,email)
SELECT
  ('00000000-0000-4000-8000-' || lpad((600 + n)::text,12,'0'))::uuid,
  'draw-guard-' || n || '@example.invalid'
FROM generate_series(1,16) AS gs(n);

INSERT INTO public.clubs(id,name,region,country,sort_order)
SELECT
  ('00000000-0000-4000-8000-' || lpad((700 + n)::text,12,'0'))::uuid,
  'Draw Guard Club ' || n,
  'Test',
  'Test',
  700 + n
FROM generate_series(1,16) AS gs(n);

INSERT INTO public.players(
  id,tournament_id,email,email_verified,display_name,club_id,status,
  instagram_url,rules_accepted_at,rules_version
)
SELECT
  ('00000000-0000-4000-8000-' || lpad((600 + n)::text,12,'0'))::uuid,
  '00000000-0000-4000-8000-000000000501',
  'draw-guard-' || n || '@example.invalid',
  true,
  'Draw Guard Player ' || n,
  CASE WHEN n = 1 THEN NULL
       ELSE ('00000000-0000-4000-8000-' || lpad((700 + n)::text,12,'0'))::uuid
  END,
  'registered',
  CASE WHEN n = 1 THEN NULL ELSE 'https://www.instagram.com/draw_guard_' || n || '/' END,
  CASE WHEN n = 1 THEN NULL ELSE now() END,
  CASE WHEN n = 1 THEN NULL ELSE 'arena-season-1-v1' END
FROM generate_series(1,15) AS gs(n);

SELECT throws_ok(
  'INSERT INTO public.players(
  id,tournament_id,email,email_verified,display_name,club_id,status,
  instagram_url,rules_accepted_at,rules_version
) VALUES (
  ''00000000-0000-4000-8000-000000000616'',
  ''00000000-0000-4000-8000-000000000501'',
  ''draw-guard-16@example.invalid'',
  true,
  ''Draw Guard Player 16'',
  ''00000000-0000-4000-8000-000000000716'',
  ''registered'',
  ''https://www.instagram.com/draw_guard_16/'',
  now(),
  ''arena-season-1-v1''
)',
  '23514',
  'Draw blocked: every registered participant must have a verified email, selected club, Instagram URL and current rules acceptance.',
  'full-capacity draw refuses an existing participant with incomplete required registration details'
);

SELECT ok(
  (SELECT status='registration_open' FROM public.tournaments WHERE id='00000000-0000-4000-8000-000000000501')
  AND (SELECT count(*)=15 FROM public.players WHERE tournament_id='00000000-0000-4000-8000-000000000501')
  AND (SELECT count(*)=0 FROM public.groups WHERE tournament_id='00000000-0000-4000-8000-000000000501')
  AND (SELECT count(*)=0 FROM public.matches WHERE tournament_id='00000000-0000-4000-8000-000000000501'),
  'blocked draw leaves registration open and creates no partial groups or fixtures'
);

UPDATE public.players
SET club_id='00000000-0000-4000-8000-000000000701',
    instagram_url='https://www.instagram.com/draw_guard_1/',
    rules_accepted_at=now(),
    rules_version='arena-season-1-v1'
WHERE id='00000000-0000-4000-8000-000000000601';

INSERT INTO public.players(
  id,tournament_id,email,email_verified,display_name,club_id,status,
  instagram_url,rules_accepted_at,rules_version
) VALUES (
  '00000000-0000-4000-8000-000000000616',
  '00000000-0000-4000-8000-000000000501',
  'draw-guard-16@example.invalid',
  true,
  'Draw Guard Player 16',
  '00000000-0000-4000-8000-000000000716',
  'registered',
  'https://www.instagram.com/draw_guard_16/',
  now(),
  'arena-season-1-v1'
);

SELECT ok(
  (SELECT status='registration_closed' FROM public.tournaments WHERE id='00000000-0000-4000-8000-000000000501')
  AND (SELECT count(*)=4 FROM public.groups WHERE tournament_id='00000000-0000-4000-8000-000000000501')
  AND (SELECT count(*)=24 FROM public.matches WHERE tournament_id='00000000-0000-4000-8000-000000000501'),
  'draw proceeds into four complete groups and 24 fixtures after every participant is eligible'
);



INSERT INTO public.matches(
  id,tournament_id,group_id,player_1,player_2,stage,match_number,status,
  preparation_started_at,result_deadline_at
)
SELECT
  '00000000-0000-4000-8000-000000000117',
  '00000000-0000-4000-8000-000000000501',
  p1.group_id,p1.id,p2.id,'group',99,'scheduled',
  statement_timestamp() - interval '13 hours',
  statement_timestamp() + interval '1 hour'
FROM public.players p1
JOIN public.players p2
  ON p2.group_id=p1.group_id AND p1.id<p2.id
WHERE p1.tournament_id='00000000-0000-4000-8000-000000000501'
ORDER BY p1.id,p2.id
LIMIT 1;

INSERT INTO public.match_reports(
  id,match_id,submitted_by,proposed_score_1,proposed_score_2,
  proposed_winner_player_id,status,screenshot_path
) VALUES (
  '00000000-0000-4000-8000-000000000118',
  '00000000-0000-4000-8000-000000000117',
  (SELECT player_1 FROM public.matches WHERE id='00000000-0000-4000-8000-000000000117'),
  2,1,
  (SELECT player_1 FROM public.matches WHERE id='00000000-0000-4000-8000-000000000117'),
  'pending',
  '00000000-0000-4000-8000-000000000117/' ||
  (SELECT player_1::text FROM public.matches WHERE id='00000000-0000-4000-8000-000000000117') ||
  '/original.png'
);

UPDATE public.match_reports
SET status='rejected'
WHERE id='00000000-0000-4000-8000-000000000118';

-- Clear the two earlier synthetic pending rows before recreating the production
-- one-pending-per-match partial unique index for this retry regression.
UPDATE public.match_reports
SET status='rejected'
WHERE match_id='00000000-0000-4000-8000-000000000105';

UPDATE public.matches
SET status='scheduled',
    screenshot_submitted_at=NULL,
    next_fixture_due_at=NULL,
    preparation_started_at=statement_timestamp() - interval '13 hours',
    result_deadline_at=statement_timestamp() + interval '1 hour'
WHERE id='00000000-0000-4000-8000-000000000117';

CREATE UNIQUE INDEX IF NOT EXISTS match_reports_one_pending_per_match
ON public.match_reports(match_id)
WHERE status='pending';

INSERT INTO public.match_reports(
  id,match_id,submitted_by,proposed_score_1,proposed_score_2,
  proposed_winner_player_id,status,screenshot_path
)
SELECT
  '00000000-0000-4000-8000-000000000119',
  m.id,m.player_1,2,1,m.player_1,'pending',
  m.id::text || '/' || m.player_1::text || '/retry-1.png'
FROM public.matches m
WHERE m.id='00000000-0000-4000-8000-000000000117';

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='public' AND indexname='match_reports_match_id_submitted_by_key'
  )
  AND EXISTS (
    SELECT 1 FROM public.match_reports
    WHERE id='00000000-0000-4000-8000-000000000119'
      AND match_id='00000000-0000-4000-8000-000000000117'
      AND status='pending'
  ),
  'the same player can resubmit after a rejected report'
);

UPDATE public.matches
SET status='scheduled',
    screenshot_submitted_at=NULL,
    next_fixture_due_at=NULL,
    preparation_started_at=statement_timestamp() - interval '13 hours',
    result_deadline_at=statement_timestamp() + interval '1 hour'
WHERE id='00000000-0000-4000-8000-000000000117';

SELECT throws_ok(
  'INSERT INTO public.match_reports(id,match_id,submitted_by,proposed_score_1,proposed_score_2,proposed_winner_player_id,status,screenshot_path) SELECT ''00000000-0000-4000-8000-000000000120'',m.id,m.player_1,2,1,m.player_1,''pending'',m.id::text || ''/'' || m.player_1::text || ''/retry-2.png'' FROM public.matches m WHERE m.id=''00000000-0000-4000-8000-000000000117''',
  '23505',
  NULL,
  'the pending-report uniqueness guard still prevents two simultaneous submissions for one match'
);


SELECT * FROM finish();
ROLLBACK;
