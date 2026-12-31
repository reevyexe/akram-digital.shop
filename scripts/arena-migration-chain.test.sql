-- Executed by both the private local-baseline runner and the synthetic data-free CI baseline.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SELECT plan(147);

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
  ('00000000-0000-4000-8000-000000000112', 'arena-qa-instagram-target@example.invalid'),
  ('00000000-0000-4000-8000-000000000951', 'arena-waitlist-registered-1@example.invalid'),
  ('00000000-0000-4000-8000-000000000952', 'arena-waitlist-registered-2@example.invalid'),
  ('00000000-0000-4000-8000-000000000953', 'arena-waitlist-target@example.invalid');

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

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000109',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000109","session_id":"00000000-0000-4000-8000-000000000209"}',true);
SELECT ok(
  private.is_arena_admin() IS FALSE,
  'ordinary active player is not recognized as an Arena owner'
);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000108',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000108","session_id":"00000000-0000-4000-8000-000000000208"}',true);
SELECT ok(
  private.is_arena_admin() IS TRUE,
  'the designated owner account is recognized as the Arena owner'
);
SELECT set_config('request.jwt.claim.sub','',true);
SELECT set_config('request.jwt.claims','{}',true);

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

INSERT INTO public.matches (
  id, tournament_id, player_1, player_2, stage, match_number, status,
  preparation_started_at, result_deadline_at
)
VALUES (
  '00000000-0000-4000-8000-000000000115',
  '00000000-0000-4000-8000-000000000102',
  '00000000-0000-4000-8000-000000000109',
  '00000000-0000-4000-8000-000000000112',
  'group',
  99,
  'scheduled',
  statement_timestamp() - interval '13 hours',
  statement_timestamp() + interval '1 hour'
);

INSERT INTO public.match_reports (
  id, match_id, submitted_by, proposed_score_1, proposed_score_2, status
)
VALUES (
  '00000000-0000-4000-8000-000000000113',
  '00000000-0000-4000-8000-000000000115',
  '00000000-0000-4000-8000-000000000109',
  2,
  1,
  'rejected'
), (
  '00000000-0000-4000-8000-000000000114',
  '00000000-0000-4000-8000-000000000115',
  '00000000-0000-4000-8000-000000000109',
  2,
  1,
  'pending'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.match_reports'::regclass
      AND conname = 'match_reports_match_id_submitted_by_key'
  ),
  'permanent report uniqueness constraint is removed'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'match_reports'
      AND indexname = 'match_reports_one_pending_per_submitter_idx'
      AND indexdef ILIKE '%WHERE (status = ''pending''::text)%'
  ),
  'replacement uniqueness index applies only to pending reports'
);
SELECT is(
  (SELECT count(*)::integer FROM public.match_reports
   WHERE match_id = '00000000-0000-4000-8000-000000000115'
     AND submitted_by = '00000000-0000-4000-8000-000000000109'
     AND status = 'pending'),
  1,
  'player can resubmit after the previous report is rejected'
);
SELECT throws_ok(
  $resubmission$
    INSERT INTO public.match_reports (
      id, match_id, submitted_by, proposed_score_1, proposed_score_2, status
    )
    VALUES (
      '00000000-0000-4000-8000-000000000116',
      '00000000-0000-4000-8000-000000000115',
      '00000000-0000-4000-8000-000000000109',
      2, 1, 'pending'
    )
  $resubmission$,
  '23505',
  NULL,
  'second simultaneous pending report from the same player is blocked'
);

INSERT INTO public.player_tactical_profiles (user_id, is_public)
VALUES
  ('00000000-0000-4000-8000-000000000109', false),
  ('00000000-0000-4000-8000-000000000112', true);

CREATE TEMP TABLE tactical_visibility_probe (visible_rows integer);
GRANT INSERT ON tactical_visibility_probe TO anon, authenticated;

SET LOCAL ROLE anon;
INSERT INTO pg_temp.tactical_visibility_probe
SELECT count(*)::integer FROM public.player_tactical_profiles
WHERE user_id = '00000000-0000-4000-8000-000000000109';
RESET ROLE;
SELECT is(
  (SELECT visible_rows FROM pg_temp.tactical_visibility_probe),
  0,
  'anonymous visitors cannot read a hidden tactical profile'
);

TRUNCATE pg_temp.tactical_visibility_probe;
SET LOCAL ROLE anon;
INSERT INTO pg_temp.tactical_visibility_probe
SELECT count(*)::integer FROM public.player_tactical_profiles
WHERE user_id = '00000000-0000-4000-8000-000000000112';
RESET ROLE;
SELECT is(
  (SELECT visible_rows FROM pg_temp.tactical_visibility_probe),
  1,
  'anonymous visitors can still read a public tactical profile'
);

TRUNCATE pg_temp.tactical_visibility_probe;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000109',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000109","session_id":"00000000-0000-4000-8000-000000000209"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO pg_temp.tactical_visibility_probe
SELECT count(*)::integer FROM public.player_tactical_profiles
WHERE user_id = '00000000-0000-4000-8000-000000000109';
RESET ROLE;
SELECT is(
  (SELECT visible_rows FROM pg_temp.tactical_visibility_probe),
  1,
  'profile owner can read their own hidden tactical profile'
);

TRUNCATE pg_temp.tactical_visibility_probe;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000112',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000112","session_id":"00000000-0000-4000-8000-000000000212"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO pg_temp.tactical_visibility_probe
SELECT count(*)::integer FROM public.player_tactical_profiles
WHERE user_id = '00000000-0000-4000-8000-000000000109';
RESET ROLE;
SELECT is(
  (SELECT visible_rows FROM pg_temp.tactical_visibility_probe),
  0,
  'another authenticated player cannot read a hidden tactical profile'
);


-- Full 16-player season simulation, including one account withdrawal after
-- all group fixtures are recorded. This proves the archived participant is
-- excluded from qualification while the remaining three players can advance.
INSERT INTO public.tournaments (id,name,status,max_players)
VALUES ('00000000-0000-4000-8000-000000000300','Arena 16-player bracket simulation','in_progress',16);

CREATE TEMP TABLE arena_sim_groups (
  group_name text PRIMARY KEY,
  group_id uuid NOT NULL UNIQUE
);
INSERT INTO arena_sim_groups VALUES
  ('Group A',gen_random_uuid()),
  ('Group B',gen_random_uuid()),
  ('Group C',gen_random_uuid()),
  ('Group D',gen_random_uuid());

INSERT INTO public.groups (id,tournament_id,name)
SELECT group_id,'00000000-0000-4000-8000-000000000300',group_name
FROM arena_sim_groups;

CREATE TEMP TABLE arena_sim_players (
  player_id uuid PRIMARY KEY,
  group_name text NOT NULL,
  seed integer NOT NULL CHECK (seed BETWEEN 1 AND 4),
  UNIQUE(group_name,seed)
);
INSERT INTO arena_sim_players
SELECT gen_random_uuid(),g.group_name,s.seed
FROM arena_sim_groups g
CROSS JOIN generate_series(1,4) AS s(seed);

INSERT INTO auth.users (id,email)
SELECT player_id,'arena-sim-'||replace(player_id::text,'-','')||'@example.invalid'
FROM arena_sim_players;

INSERT INTO public.players (
  id,tournament_id,email,email_verified,display_name,group_id,status,instagram_url
)
SELECT
  p.player_id,
  '00000000-0000-4000-8000-000000000300',
  'arena-sim-'||replace(p.player_id::text,'-','')||'@example.invalid',
  true,
  'Arena Simulation '||replace(p.group_name,'Group ','')||p.seed,
  g.group_id,
  'active',
  'https://instagram.com/arena_sim_'||substr(replace(p.player_id::text,'-',''),1,16)
FROM arena_sim_players p
JOIN arena_sim_groups g USING(group_name);

WITH pairings AS (
  SELECT
    p1.player_id AS player_1,
    p2.player_id AS player_2,
    g.group_id,
    row_number() OVER (PARTITION BY g.group_id ORDER BY p1.seed,p2.seed)::integer AS match_number,
    p1.seed AS seed_1,
    p2.seed AS seed_2
  FROM arena_sim_players p1
  JOIN arena_sim_players p2
    ON p2.group_name=p1.group_name AND p1.seed<p2.seed
  JOIN arena_sim_groups g ON g.group_name=p1.group_name
)
INSERT INTO public.matches (
  tournament_id,group_id,player_1,player_2,score_1,score_2,winner_player_id,
  status,confirmed_at,stage,match_number
)
SELECT
  '00000000-0000-4000-8000-000000000300',
  group_id,player_1,player_2,5-seed_1,5-seed_2,player_1,
  'confirmed',statement_timestamp(),'group',match_number
FROM pairings;

-- Remove Group D's fourth seed after the group results are recorded.
DELETE FROM auth.users
WHERE id=(SELECT player_id FROM arena_sim_players WHERE group_name='Group D' AND seed=4);

SELECT ok(
  EXISTS (
    SELECT 1 FROM public.archived_players a
    JOIN arena_sim_players p ON p.player_id=a.id
    WHERE p.group_name='Group D' AND p.seed=4 AND a.status='withdrawn'
  ),
  'withdrawn group-stage participant is preserved in the archive'
);
SELECT is(
  (SELECT count(*)::integer FROM public.arena_group_standings
   WHERE tournament_id='00000000-0000-4000-8000-000000000300'
     AND group_name='Group D' AND status IN ('registered','active','waitlisted')),
  3,
  'withdrawn participant is excluded while three eligible Group D players remain'
);
SELECT is(
  (SELECT count(*)::integer FROM public.matches
   WHERE tournament_id='00000000-0000-4000-8000-000000000300'
     AND stage='group' AND status='confirmed'),
  24,
  'simulation contains all 24 confirmed group-stage fixtures'
);

SELECT private.advance_arena_bracket('00000000-0000-4000-8000-000000000300');

SELECT is(
  (SELECT count(*)::integer FROM public.matches
   WHERE tournament_id='00000000-0000-4000-8000-000000000300' AND stage='quarter_final'),
  4,
  'all four quarter-finals are generated after group completion and withdrawal'
);
SELECT is(
  (SELECT count(*)::integer FROM public.matches m
   JOIN arena_sim_players p ON p.player_id IN (m.player_1,m.player_2)
   WHERE m.tournament_id='00000000-0000-4000-8000-000000000300'
     AND m.stage='quarter_final' AND p.group_name='Group D' AND p.seed IN (1,2)),
  2,
  'the two eligible Group D qualifiers are placed into quarter-final slots'
);
SELECT is(
  (SELECT count(*)::integer FROM public.matches m
   WHERE m.tournament_id='00000000-0000-4000-8000-000000000300'
     AND m.stage='quarter_final'
     AND (m.player_1_archived_id IS NOT NULL OR m.player_2_archived_id IS NOT NULL)),
  0,
  'withdrawn Group D participant is not inserted into an active quarter-final slot'
);

UPDATE public.matches
SET score_1=2,score_2=1,winner_player_id=player_1,status='confirmed',confirmed_at=statement_timestamp()
WHERE tournament_id='00000000-0000-4000-8000-000000000300' AND stage='quarter_final';
SELECT private.advance_arena_bracket('00000000-0000-4000-8000-000000000300');
SELECT is(
  (SELECT count(*)::integer FROM public.matches
   WHERE tournament_id='00000000-0000-4000-8000-000000000300' AND stage='semi_final'),
  2,
  'two semi-finals are generated from the four confirmed quarter-finals'
);

UPDATE public.matches
SET score_1=2,score_2=1,winner_player_id=player_1,status='confirmed',confirmed_at=statement_timestamp()
WHERE tournament_id='00000000-0000-4000-8000-000000000300' AND stage='semi_final';
SELECT private.advance_arena_bracket('00000000-0000-4000-8000-000000000300');
SELECT is(
  (SELECT count(*)::integer FROM public.matches
   WHERE tournament_id='00000000-0000-4000-8000-000000000300' AND stage='final'),
  1,
  'one final is generated from the two confirmed semi-finals'
);

UPDATE public.matches
SET score_1=2,score_2=1,winner_player_id=player_1,status='confirmed',confirmed_at=statement_timestamp()
WHERE tournament_id='00000000-0000-4000-8000-000000000300' AND stage='final';
SELECT private.advance_arena_bracket('00000000-0000-4000-8000-000000000300');
SELECT ok(
  EXISTS (
    SELECT 1 FROM public.tournaments t
    JOIN public.matches f ON f.tournament_id=t.id AND f.stage='final'
    WHERE t.id='00000000-0000-4000-8000-000000000300'
      AND t.status='completed'
      AND t.champion_player_id=f.player_1
      AND t.champion_player_id_archived IS NULL
  ),
  'champion and completed tournament state are recorded after the final'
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
  'anonymous visitors can read only aggregate poll results through the hardened helper'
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


-- A verified existing player can repair incomplete registration details before
-- the draw. The RPC derives the player from auth.uid() and checks the real
-- Auth confirmation plus the active session; clients cannot supply a user id.
INSERT INTO auth.users (id,email,email_confirmed_at)
VALUES (
  '00000000-0000-4000-8000-000000000901',
  'arena-registration-completion@example.invalid',
  statement_timestamp()
);
INSERT INTO auth.sessions (id,user_id,created_at,not_after)
VALUES (
  '00000000-0000-4000-8000-000000000902',
  '00000000-0000-4000-8000-000000000901',
  statement_timestamp() - interval '1 minute',
  statement_timestamp() + interval '1 hour'
);
INSERT INTO public.tournaments (id,name,status,max_players,rules_version)
VALUES (
  '00000000-0000-4000-8000-000000000900',
  'Registration completion regression',
  'registration_open',
  16,
  'arena-season-1-v1'
);
INSERT INTO public.clubs (id,name,region,country,sort_order)
SELECT
  '00000000-0000-4000-8000-000000000903',
  'Registration completion test club',
  'Test',
  'Test',
  coalesce(max(sort_order),0)+1001
FROM public.clubs;
INSERT INTO public.players (
  id,tournament_id,email,email_verified,display_name,club_id,status,instagram_url
) VALUES (
  '00000000-0000-4000-8000-000000000901',
  '00000000-0000-4000-8000-000000000900',
  'arena-registration-completion@example.invalid',
  false,
  'Arena Registration Completion',
  NULL,
  'registered',
  NULL
);

SELECT ok(
  has_function_privilege('authenticated','public.complete_arena_player_registration_details(uuid,text,boolean,text)','EXECUTE')
  AND NOT has_function_privilege('anon','public.complete_arena_player_registration_details(uuid,text,boolean,text)','EXECUTE')
  AND has_function_privilege('authenticated','private.complete_arena_player_registration_details(uuid,text,boolean,text)','EXECUTE')
  AND NOT has_function_privilege('anon','private.complete_arena_player_registration_details(uuid,text,boolean,text)','EXECUTE')
  AND has_function_privilege('authenticated','public.get_own_arena_registration_details()','EXECUTE')
  AND NOT has_function_privilege('anon','public.get_own_arena_registration_details()','EXECUTE')
  AND has_function_privilege('authenticated','private.get_own_arena_registration_details()','EXECUTE')
  AND NOT has_function_privilege('anon','private.get_own_arena_registration_details()','EXECUTE')
  AND has_schema_privilege('authenticated','private','USAGE')
  AND EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid='public.complete_arena_player_registration_details(uuid,text,boolean,text)'::regprocedure
      AND NOT prosecdef
      AND proconfig @> ARRAY['search_path=""']
  )
  AND EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid='private.complete_arena_player_registration_details(uuid,text,boolean,text)'::regprocedure
      AND prosecdef
      AND proconfig @> ARRAY['search_path=""']
  )
  AND EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid='public.get_own_arena_registration_details()'::regprocedure
      AND NOT prosecdef
      AND proconfig @> ARRAY['search_path=""']
  )
  AND EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid='private.get_own_arena_registration_details()'::regprocedure
      AND prosecdef
      AND proconfig @> ARRAY['search_path=""']
  ),
  'registration RPCs use authenticated invoker wrappers and private SECURITY DEFINER implementations with empty search paths'
);

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000901',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000901","session_id":"00000000-0000-4000-8000-000000000212"}',true);
SELECT throws_ok(
  'SELECT public.complete_arena_player_registration_details(''00000000-0000-4000-8000-000000000903''::uuid, ''https://www.instagram.com/arena_qa_completion/'', true, ''busy'')',
  '42501',
  'An active authenticated session is required.',
  'registration completion rejects a mismatched or stale auth session'
);

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000901","session_id":"00000000-0000-4000-8000-000000000902"}',true);
SELECT ok(
  (public.complete_arena_player_registration_details(
    '00000000-0000-4000-8000-000000000903'::uuid,
    'https://www.instagram.com/arena_qa_completion/',
    true,
    'busy'
  )->>'success')::boolean,
  'verified player can complete required registration details before the draw'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM public.players p
    JOIN public.player_profiles pp ON pp.user_id=p.id
    JOIN public.clubs c ON c.id=p.club_id
    WHERE p.id='00000000-0000-4000-8000-000000000901'
      AND p.email_verified IS TRUE
      AND p.club_id='00000000-0000-4000-8000-000000000903'
      AND p.instagram_url='https://www.instagram.com/arena_qa_completion/'
      AND p.rules_accepted_at IS NOT NULL
      AND p.rules_version='arena-season-1-v1'
      AND p.availability_status='busy'
      AND pp.preferred_club_id=p.club_id
      AND c.is_reserved IS TRUE
  ),
  'registration completion atomically saves base team, Instagram, rules acceptance, availability and preferred club'
);

WITH own AS (
  SELECT public.get_own_arena_registration_details() AS details
)
SELECT ok(
  details->>'club_id'='00000000-0000-4000-8000-000000000903'
  AND details->>'instagram_url'='https://www.instagram.com/arena_qa_completion/'
  AND details->>'email_verified'='true'
  AND details->>'is_banned'='false'
  AND details->>'rules_version'='arena-season-1-v1',
  'own-registration RPC returns the caller private registration details without exposing other player rows'
)
FROM own;

SELECT throws_ok(
  'SELECT public.complete_arena_player_registration_details(''00000000-0000-4000-8000-000000000903''::uuid, ''https://www.instagram.com/arena_qa_completion/'', false, ''busy'')',
  '23514',
  'Read and accept the current tournament rules before completing registration.',
  'registration completion requires explicit acceptance of current rules'
);

UPDATE public.players
SET is_banned=TRUE
WHERE id='00000000-0000-4000-8000-000000000901';

SELECT throws_ok(
  'SELECT public.complete_arena_player_registration_details(''00000000-0000-4000-8000-000000000903''::uuid, ''https://www.instagram.com/arena_qa_completion/'', true, ''busy'')',
  '23514',
  'Banned players cannot complete registration details.',
  'banned players cannot complete their registration details'
);

UPDATE public.players
SET is_banned=FALSE
WHERE id='00000000-0000-4000-8000-000000000901';

UPDATE public.tournaments
SET status='registration_closed'
WHERE id='00000000-0000-4000-8000-000000000900';

SELECT throws_ok(
  'SELECT public.complete_arena_player_registration_details(''00000000-0000-4000-8000-000000000903''::uuid, ''https://www.instagram.com/arena_qa_completion/'', true, ''busy'')',
  '23514',
  'Registration details can only be completed while registration is open and before the group draw.',
  'registration completion is locked once registration closes'
);

-- Exercise the actual post-quota waiting-list registration and owner promotion
-- in an isolated two-slot tournament. All records are synthetic and rolled back.
INSERT INTO public.tournaments (id,name,status,max_players)
VALUES ('00000000-0000-4000-8000-000000000954','Arena waitlist regression','registration_open',2);

INSERT INTO public.tournament_admins(user_id,role)
VALUES ('00000000-0000-4000-8000-000000000108','owner')
ON CONFLICT DO NOTHING;

INSERT INTO public.players (
  id,tournament_id,email,email_verified,display_name,club_id,instagram_url,
  rules_accepted_at,rules_version,status
)
VALUES
  ('00000000-0000-4000-8000-000000000951','00000000-0000-4000-8000-000000000954','arena-waitlist-registered-1@example.invalid',true,'Waitlist Regression Player One','00000000-0000-4000-8000-000000000103','https://instagram.com/waitlist_regression_one',now(),'arena-season-1-v1','registered'),
  ('00000000-0000-4000-8000-000000000952','00000000-0000-4000-8000-000000000954','arena-waitlist-registered-2@example.invalid',true,'Waitlist Regression Player Two','00000000-0000-4000-8000-000000000103','https://instagram.com/waitlist_regression_two',now(),'arena-season-1-v1','registered');

SELECT ok(
  (SELECT status='registration_closed' FROM public.tournaments WHERE id='00000000-0000-4000-8000-000000000954'),
  'two complete registrations close the two-slot tournament'
);

SELECT ok(
  (SELECT count(*)=2 FROM public.players WHERE tournament_id='00000000-0000-4000-8000-000000000954' AND status IN ('registered','active')),
  'registered count remains at the configured capacity'
);

SELECT ok(
  (public.register_arena_player_atomic(
    '00000000-0000-4000-8000-000000000953'::uuid,
    '00000000-0000-4000-8000-000000000954'::uuid,
    'arena-waitlist-target@example.invalid',
    'Waitlist Regression Target',
    '00000000-0000-4000-8000-000000000103'::uuid,
    'https://instagram.com/waitlist_regression_target',
    'arena-season-1-v1'
  )->>'status')='waitlisted',
  'a new player is added to the waiting list after quota closes and before group draw'
);

SELECT ok(
  (SELECT status='waitlisted' FROM public.players WHERE id='00000000-0000-4000-8000-000000000953'),
  'waitlisted registration is stored with waitlisted status'
);

SELECT ok(
  (SELECT count(*)=2 FROM public.players WHERE tournament_id='00000000-0000-4000-8000-000000000954' AND status IN ('registered','active')),
  'waitlisted player does not exceed or inflate the registered quota'
);

SELECT throws_ok(
  'SELECT public.register_arena_player_atomic(''00000000-0000-4000-8000-000000000953''::uuid,''00000000-0000-4000-8000-000000000954''::uuid,''arena-waitlist-target@example.invalid'',''Waitlist Regression Target'',''00000000-0000-4000-8000-000000000103''::uuid,''https://instagram.com/waitlist_regression_target'',''arena-season-1-v1'')',
  '23505',
  'duplicate key value violates unique constraint "players_pkey"',
  'duplicate waitlist registration is rejected by the player primary key'
);

SELECT throws_ok(
  'SELECT public.admin_promote_waitlisted_player(''00000000-0000-4000-8000-000000000952''::uuid,''00000000-0000-4000-8000-000000000953''::uuid)',
  '42501',
  'Owner access required',
  'non-owner cannot promote a waitlisted player'
);

UPDATE public.players
SET status='withdrawn'
WHERE id='00000000-0000-4000-8000-000000000951';

SELECT ok(
  (public.admin_promote_waitlisted_player(
    '00000000-0000-4000-8000-000000000108'::uuid,
    '00000000-0000-4000-8000-000000000953'::uuid
  )->>'success')::boolean,
  'owner can promote a waitlisted player after a place opens'
);

SELECT ok(
  (SELECT status='registered' FROM public.players WHERE id='00000000-0000-4000-8000-000000000953'),
  'promoted player becomes registered'
);

SELECT ok(
  EXISTS(SELECT 1 FROM public.arena_notifications WHERE user_id='00000000-0000-4000-8000-000000000953' AND event_type='waitlist_promoted'),
  'waitlist promotion creates a player notification'
);

SELECT ok(
  EXISTS(SELECT 1 FROM public.admin_audit_log WHERE admin_user_id='00000000-0000-4000-8000-000000000108' AND action='promote_waitlisted_player' AND entity_id='00000000-0000-4000-8000-000000000953'),
  'waitlist promotion writes an owner audit record'
);


-- Friendly matches are isolated from official tournament fixtures and standings.
INSERT INTO auth.users (id,email,email_confirmed_at)
VALUES
  ('00000000-0000-4000-8000-000000000113','arena-friendly-player-1@example.invalid',statement_timestamp()),
  ('00000000-0000-4000-8000-000000000114','arena-friendly-player-2@example.invalid',statement_timestamp()),
  ('00000000-0000-4000-8000-000000000117','arena-friendly-player-3@example.invalid',statement_timestamp());

INSERT INTO public.tournaments (id,name,status,max_players,draw_at,scheduled_start_at)
VALUES ('00000000-0000-4000-8000-000000000115','Arena friendly-match test','registration_closed',16,
  statement_timestamp()-interval '1 hour',statement_timestamp()+interval '12 hours');

INSERT INTO public.players (
  id,tournament_id,email,email_verified,display_name,club_id,status,instagram_url,rules_accepted_at,rules_version
)
VALUES
  ('00000000-0000-4000-8000-000000000113','00000000-0000-4000-8000-000000000115','arena-friendly-player-1@example.invalid',true,'Friendly Test Player One','00000000-0000-4000-8000-000000000103','registered','https://instagram.com/friendly_test_one',statement_timestamp(),'arena-season-1-v1'),
  ('00000000-0000-4000-8000-000000000114','00000000-0000-4000-8000-000000000115','arena-friendly-player-2@example.invalid',true,'Friendly Test Player Two','00000000-0000-4000-8000-000000000103','registered','https://instagram.com/friendly_test_two',statement_timestamp(),'arena-season-1-v1'),
  ('00000000-0000-4000-8000-000000000117','00000000-0000-4000-8000-000000000115','arena-friendly-player-3@example.invalid',true,'Friendly Test Player Three','00000000-0000-4000-8000-000000000103','registered','https://instagram.com/friendly_test_three',statement_timestamp(),'arena-season-1-v1');

CREATE TEMP TABLE arena_friendly_round_result ON COMMIT DROP AS
SELECT public.generate_arena_friendly_round(
  '00000000-0000-4000-8000-000000000108'::uuid,
  '00000000-0000-4000-8000-000000000115'::uuid
) AS result;

SELECT ok(
  EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='friendly_matches')
  AND EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.friendly_matches'::regclass
    AND tgname='friendly_matches_validate_player_tournament' AND NOT tgisinternal),
  'friendly matches use a dedicated table and enforce same-tournament participants'
);
SELECT ok(
  (SELECT relrowsecurity FROM pg_class WHERE oid='public.friendly_matches'::regclass),
  'friendly matches have row-level security enabled'
);
SELECT ok(
  EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='friendly_match_reports'),
  'friendly screenshot reports use a dedicated report table'
);
SELECT ok(
  (SELECT relrowsecurity FROM pg_class WHERE oid='public.friendly_match_reports'::regclass),
  'friendly screenshot reports have row-level security enabled'
);
SELECT ok(
  NOT has_table_privilege('anon','public.friendly_matches','SELECT')
  AND NOT has_table_privilege('anon','public.friendly_match_reports','SELECT')
  AND NOT has_table_privilege('anon','public.friendly_match_reports','INSERT'),
  'anonymous visitors cannot read or submit friendly match data'
);
SELECT ok(
  to_regprocedure('public.generate_arena_friendly_round(uuid,uuid)') IS NOT NULL,
  'owner-only random friendly round generator exists'
);
SELECT ok(
  NOT has_function_privilege('anon',to_regprocedure('public.generate_arena_friendly_round(uuid,uuid)'),'EXECUTE')
  AND NOT has_function_privilege('authenticated',to_regprocedure('public.generate_arena_friendly_round(uuid,uuid)'),'EXECUTE')
  AND has_function_privilege('service_role',to_regprocedure('public.generate_arena_friendly_round(uuid,uuid)'),'EXECUTE'),
  'friendly round generation is callable only by the server service role'
);
SELECT ok(
  NOT has_function_privilege('anon',to_regprocedure('public.claim_arena_friendly_ai_review(uuid)'),'EXECUTE')
  AND NOT has_function_privilege('authenticated',to_regprocedure('public.claim_arena_friendly_ai_review(uuid)'),'EXECUTE')
  AND has_function_privilege('service_role',to_regprocedure('public.claim_arena_friendly_ai_review(uuid)'),'EXECUTE'),
  'friendly AI screenshot claims are service-role only'
);
SELECT ok(
  NOT has_function_privilege('anon',to_regprocedure('public.admin_review_friendly_match_report(uuid,uuid,text,integer,integer,text)'),'EXECUTE')
  AND NOT has_function_privilege('authenticated',to_regprocedure('public.admin_review_friendly_match_report(uuid,uuid,text,integer,integer,text)'),'EXECUTE')
  AND has_function_privilege('service_role',to_regprocedure('public.admin_review_friendly_match_report(uuid,uuid,text,integer,integer,text)'),'EXECUTE'),
  'friendly result approval is service-role only'
);
SELECT ok(
  EXISTS (SELECT 1 FROM storage.buckets WHERE id='arena-friendly-evidence' AND public IS FALSE AND file_size_limit=10485760),
  'friendly screenshots use a separate private 10 MB evidence bucket'
);
SELECT ok(
  EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='friendly_match_evidence_upload' AND cmd='INSERT'),
  'only eligible friendly participants can upload friendly screenshots'
);
SELECT ok(
  EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='friendly_match_reports' AND policyname='friendly_match_reports_participant_insert' AND cmd='INSERT'),
  'friendly screenshot reports require participant ownership and an eligible match'
);
SELECT ok(
  (SELECT (result->>'success')::boolean FROM arena_friendly_round_result),
  'the owner can generate a random friendly round after the draw while players wait for the scheduled tournament start'
);
SELECT ok(
  (SELECT result->>'eligible_players'='3' AND result->>'matches_created'='1' AND result->>'unpaired_player' IS NOT NULL FROM arena_friendly_round_result),
  'the friendly round pairs all eligible players exactly once'
);
SELECT ok(
  (SELECT count(*)=1 AND bool_and(player_1 IS NOT NULL AND player_2 IS NOT NULL AND player_1<>player_2)
   FROM public.friendly_matches WHERE tournament_id='00000000-0000-4000-8000-000000000115'),
  'the random round creates one distinct two-player friendly fixture'
);
SELECT ok(
  (SELECT bool_and(result_deadline_at=(SELECT scheduled_start_at FROM public.tournaments WHERE id='00000000-0000-4000-8000-000000000115'))
   FROM public.friendly_matches WHERE tournament_id='00000000-0000-4000-8000-000000000115'),
  'friendly match deadlines never extend beyond the official scheduled start'
);
SELECT ok(
  NOT EXISTS (SELECT 1 FROM public.matches WHERE tournament_id='00000000-0000-4000-8000-000000000115'),
  'friendly round generation never inserts or changes official tournament matches'
);
SELECT ok(
  (SELECT count(*)=2 FROM public.arena_notifications WHERE reference_id IN
    (SELECT id FROM public.friendly_matches WHERE tournament_id='00000000-0000-4000-8000-000000000115')
    AND event_type='friendly_match_ready')
  AND (SELECT count(*)=1 FROM public.arena_notifications n
    WHERE n.reference_id='00000000-0000-4000-8000-000000000115'
      AND n.event_type='friendly_match_waiting'
      AND n.user_id NOT IN (
        SELECT player_1 FROM public.friendly_matches WHERE tournament_id='00000000-0000-4000-8000-000000000115'
        UNION SELECT player_2 FROM public.friendly_matches WHERE tournament_id='00000000-0000-4000-8000-000000000115'
      )),
  'paired players and the odd unpaired player receive appropriate notifications'
);
SELECT ok(
  EXISTS (SELECT 1 FROM public.admin_audit_log WHERE admin_user_id='00000000-0000-4000-8000-000000000108'
    AND action='generate_friendly_round' AND entity_id='00000000-0000-4000-8000-000000000115'),
  'friendly round generation is recorded in the owner audit log'
);


-- Exercise the authenticated friendly screenshot submission path with synthetic storage evidence.
CREATE TEMP TABLE arena_friendly_evidence_fixture ON COMMIT DROP AS
SELECT id,player_1,player_2
FROM public.friendly_matches
WHERE tournament_id='00000000-0000-4000-8000-000000000115'
LIMIT 1;
GRANT SELECT ON arena_friendly_evidence_fixture TO authenticated;

INSERT INTO auth.sessions (id,user_id,created_at,not_after)
VALUES
  ('00000000-0000-4000-8000-000000000213','00000000-0000-4000-8000-000000000113',statement_timestamp(),statement_timestamp()+interval '1 hour'),
  ('00000000-0000-4000-8000-000000000214','00000000-0000-4000-8000-000000000114',statement_timestamp(),statement_timestamp()+interval '1 hour'),
  ('00000000-0000-4000-8000-000000000217','00000000-0000-4000-8000-000000000117',statement_timestamp(),statement_timestamp()+interval '1 hour');

SELECT set_config('request.jwt.claim.sub',(SELECT player_1::text FROM arena_friendly_evidence_fixture),true);
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object(
  'sub',player_1::text,
  'session_id',CASE player_1::text
    WHEN '00000000-0000-4000-8000-000000000113' THEN '00000000-0000-4000-8000-000000000213'
    WHEN '00000000-0000-4000-8000-000000000114' THEN '00000000-0000-4000-8000-000000000214'
    ELSE '00000000-0000-4000-8000-000000000217'
  END
)::text FROM arena_friendly_evidence_fixture),true);
SET LOCAL ROLE authenticated;
INSERT INTO storage.objects(bucket_id,name)
SELECT 'arena-friendly-evidence',id::text||'/'||player_1::text||'/test.png'
FROM arena_friendly_evidence_fixture;
INSERT INTO storage.objects(bucket_id,name)
SELECT 'arena-friendly-evidence',f.id::text||'/'||f.player_1::text||'/test-'||n||'.png'
FROM arena_friendly_evidence_fixture f CROSS JOIN generate_series(2,3) n;
INSERT INTO public.friendly_match_reports (
  match_id,submitted_by,proposed_score_1,proposed_score_2,screenshot_path
)
SELECT id,player_1,1,1,id::text||'/'||player_1::text||'/test.png'
FROM arena_friendly_evidence_fixture;
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','',true);
SELECT set_config('request.jwt.claims','{}',true);

SELECT ok(
  (SELECT count(*)=1 AND bool_and(status='pending' AND ai_processing_consent_version IS NULL AND ai_processing_consent_at IS NULL)
   FROM public.friendly_match_reports r
   JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id),
  'submitting friendly evidence does not imply consent to AI processing'
);
SELECT ok(
  NOT private.can_upload_friendly_evidence(
    (SELECT id::text||'/'||player_1::text||'/fourth.png' FROM arena_friendly_evidence_fixture),
    (SELECT player_1 FROM arena_friendly_evidence_fixture)
  ),
  'friendly evidence uploads are capped at three objects per player and match'
);
SELECT ok(
  (SELECT status='reported' AND screenshot_submitted_at IS NOT NULL
   FROM public.friendly_matches m JOIN arena_friendly_evidence_fixture f ON f.id=m.id),
  'friendly screenshot submission moves only the friendly fixture into reported status'
);
SELECT ok(
  EXISTS (SELECT 1 FROM public.admin_inbox i JOIN arena_friendly_evidence_fixture f ON f.id=i.reference_id
    WHERE i.category='screenshot_review' AND i.title='Friendly match screenshot needs review'),
  'friendly screenshot submission creates a dedicated owner-review inbox item'
);
SELECT ok(
  (SELECT count(*)=2 FROM public.arena_notifications n JOIN arena_friendly_evidence_fixture f ON f.id=n.reference_id
   WHERE n.event_type='friendly_evidence_submitted'),
  'both friendly participants are notified when screenshot evidence is submitted'
);
SELECT set_config('request.jwt.claim.sub',(SELECT player_1::text FROM arena_friendly_evidence_fixture),true);
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object(
  'sub',player_1::text,
  'session_id',CASE player_1::text
    WHEN '00000000-0000-4000-8000-000000000113' THEN '00000000-0000-4000-8000-000000000213'
    WHEN '00000000-0000-4000-8000-000000000114' THEN '00000000-0000-4000-8000-000000000214'
    ELSE '00000000-0000-4000-8000-000000000217'
  END
)::text FROM arena_friendly_evidence_fixture),true);
SET LOCAL ROLE authenticated;
SELECT public.record_arena_friendly_ai_consent(r.id)
FROM public.friendly_match_reports r
JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id
WHERE r.status='pending';
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','',true);
SELECT set_config('request.jwt.claims','{}',true);
SELECT ok(
  (SELECT public.claim_arena_friendly_ai_review(r.id) IS FALSE
   FROM public.friendly_match_reports r JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id),
  'one player consent alone cannot authorize AI screenshot processing'
);

SELECT set_config('request.jwt.claim.sub',(SELECT player_2::text FROM arena_friendly_evidence_fixture),true);
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object(
  'sub',player_2::text,
  'session_id',CASE player_2::text
    WHEN '00000000-0000-4000-8000-000000000113' THEN '00000000-0000-4000-8000-000000000213'
    WHEN '00000000-0000-4000-8000-000000000114' THEN '00000000-0000-4000-8000-000000000214'
    ELSE '00000000-0000-4000-8000-000000000217'
  END
)::text FROM arena_friendly_evidence_fixture),true);
SET LOCAL ROLE authenticated;
SELECT public.record_arena_friendly_ai_consent(r.id)
FROM public.friendly_match_reports r
JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id
WHERE r.status='pending';
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','',true);
SELECT set_config('request.jwt.claims','{}',true);
SELECT ok(
  (SELECT count(*)=2 FROM public.friendly_match_ai_consents c
   JOIN public.friendly_match_reports r ON r.id=c.report_id
   JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id
   WHERE r.status='pending'),
  'both friendly participants must record separate AI-processing consent'
);
SELECT ok(
  (SELECT public.claim_arena_friendly_ai_review(r.id) IS TRUE
   FROM public.friendly_match_reports r JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id),
  'the friendly screenshot bot can atomically claim a report after both players consent'
);

SELECT ok(
  (SELECT (public.admin_review_friendly_match_report(
    '00000000-0000-4000-8000-000000000108'::uuid,r.id,'reject',NULL,NULL,'Synthetic resubmission test'
  )->>'success')::boolean
   FROM public.friendly_match_reports r JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id
   WHERE r.status='pending'),
  'rejecting a friendly screenshot reopens the match for a replacement submission'
);
INSERT INTO public.friendly_match_reports (
  match_id,submitted_by,proposed_score_1,proposed_score_2,screenshot_path
)
SELECT f.id,f.player_1,1,1,f.id::text||'/'||f.player_1::text||'/test.png'
FROM arena_friendly_evidence_fixture f;
SELECT ok(
  (SELECT count(*)=0 FROM public.friendly_match_ai_consents c
   JOIN public.friendly_match_reports r ON r.id=c.report_id
   JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id
   WHERE r.status='pending'),
  'a replacement screenshot starts with no inherited AI consents'
);
SELECT ok(
  (SELECT public.claim_arena_friendly_ai_review(r.id) IS FALSE
   FROM public.friendly_match_reports r JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id
   WHERE r.status='pending'),
  'a replacement screenshot cannot reuse consent from the rejected report'
);


CREATE TEMP TABLE arena_friendly_review_result ON COMMIT DROP AS
SELECT public.admin_review_friendly_match_report(
  '00000000-0000-4000-8000-000000000108'::uuid,
  r.id,'approve',NULL,NULL,'Synthetic friendly screenshot review'
) AS result
FROM public.friendly_match_reports r
JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id
WHERE r.status='pending';

SELECT ok(
  (SELECT (result->>'success')::boolean FROM arena_friendly_review_result),
  'the Arena owner can approve a friendly screenshot result'
);
SELECT ok(
  (SELECT status='confirmed' AND score_1=1 AND score_2=1
   FROM public.friendly_matches m JOIN arena_friendly_evidence_fixture f ON f.id=m.id),
  'owner approval confirms the friendly result without creating an official fixture'
);
SELECT ok(
  (SELECT status='approved' AND reviewed_by='00000000-0000-4000-8000-000000000108'::uuid
   FROM public.friendly_match_reports r JOIN arena_friendly_evidence_fixture f ON f.id=r.match_id
   WHERE r.status='approved'),
  'friendly screenshot report records the owner review decision'
);
SELECT ok(
  EXISTS (SELECT 1 FROM public.admin_audit_log a JOIN arena_friendly_evidence_fixture f ON f.id=a.entity_id
    WHERE a.admin_user_id='00000000-0000-4000-8000-000000000108' AND a.action='approve_friendly_result'),
  'friendly result approval is written to the owner audit log'
);
SELECT ok(
  (SELECT count(*)=2 FROM public.arena_notifications n JOIN arena_friendly_evidence_fixture f ON f.id=n.reference_id
   WHERE n.event_type='friendly_result_confirmed'),
  'both players are notified after a friendly result is approved'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='friendly_match_ai_consents'
      AND policyname='friendly_match_ai_consents_active_session'
      AND permissive='RESTRICTIVE' AND cmd='ALL'
  ),
  'AI consent records require an active authenticated session'
);

SELECT * FROM finish();
ROLLBACK;
