-- Isolated PostgreSQL integration test for the quota-based 48-hour start migration.
\set ON_ERROR_STOP on
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA private;
CREATE TABLE public.tournaments (
  id uuid PRIMARY KEY,
  status text NOT NULL,
  max_players integer,
  registration_closed_at timestamptz,
  scheduled_start_at timestamptz,
  timezone text,
  starts_on date
);
CREATE TABLE public.players (
  id uuid PRIMARY KEY,
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id),
  status text NOT NULL
);

\i tournament/migrations/20261214150413_20261214150000_schedule_tournament_48h_after_quota.sql

INSERT INTO public.tournaments(id,status,max_players,registration_closed_at,timezone)
VALUES
 ('00000000-0000-0000-0000-000000000001','registration_open',16,'2026-12-14 15:27:00+01','Africa/Algiers'),
 ('00000000-0000-0000-0000-000000000002','registration_open',16,NULL,'Africa/Algiers'),
 ('00000000-0000-0000-0000-000000000003','registration_open',16,'2026-12-14 15:27:00+01','Africa/Algiers');

INSERT INTO public.players(id,tournament_id,status)
SELECT
  ('10000000-0000-0000-0000-' || lpad(n::text,12,'0'))::uuid,
  '00000000-0000-0000-0000-000000000001'::uuid,
  'registered'
FROM generate_series(1,16) n;

INSERT INTO public.players(id,tournament_id,status)
SELECT
  ('20000000-0000-0000-0000-' || lpad(n::text,12,'0'))::uuid,
  '00000000-0000-0000-0000-000000000002'::uuid,
  'registered'
FROM generate_series(1,15) n;

-- Full quota: schedule exactly 48 elapsed hours after the recorded closure.
UPDATE public.tournaments
SET status='registration_closed'
WHERE id='00000000-0000-0000-0000-000000000001';

DO $assert_full$
DECLARE t public.tournaments%ROWTYPE;
BEGIN
  SELECT * INTO STRICT t FROM public.tournaments
  WHERE id='00000000-0000-0000-0000-000000000001';
  IF t.scheduled_start_at IS DISTINCT FROM t.registration_closed_at + interval '48 hours' THEN
    RAISE EXCEPTION 'Full quota did not schedule exactly 48 hours after closure';
  END IF;
  IF t.timezone IS DISTINCT FROM 'Africa/Algiers' THEN
    RAISE EXCEPTION 'Tournament timezone was not set to Africa/Algiers';
  END IF;
  IF t.starts_on IS DISTINCT FROM (t.scheduled_start_at AT TIME ZONE 'Africa/Algiers')::date THEN
    RAISE EXCEPTION 'starts_on does not match Algeria-local scheduled date';
  END IF;
END;
$assert_full$;

-- Early administrative closure: fewer than the configured quota must not auto-schedule.
UPDATE public.tournaments
SET status='registration_closed'
WHERE id='00000000-0000-0000-0000-000000000002';

DO $assert_early$
DECLARE t public.tournaments%ROWTYPE;
BEGIN
  SELECT * INTO STRICT t FROM public.tournaments
  WHERE id='00000000-0000-0000-0000-000000000002';
  IF t.scheduled_start_at IS NOT NULL OR t.registration_closed_at IS NOT NULL THEN
    RAISE EXCEPTION 'Early closure below quota unexpectedly scheduled a start';
  END IF;
END;
$assert_early$;

-- Non-quota status transitions must not schedule the tournament.
UPDATE public.tournaments
SET status='registration_open'
WHERE id='00000000-0000-0000-0000-000000000003';
DO $assert_unrelated$
DECLARE t public.tournaments%ROWTYPE;
BEGIN
  SELECT * INTO STRICT t FROM public.tournaments
  WHERE id='00000000-0000-0000-0000-000000000003';
  IF t.scheduled_start_at IS NOT NULL THEN
    RAISE EXCEPTION 'Unrelated status transition unexpectedly scheduled a start';
  END IF;
END;
$assert_unrelated$;

\echo 'PASS: full quota schedules exactly 48 hours later; early closure and unrelated transitions do not schedule.'
