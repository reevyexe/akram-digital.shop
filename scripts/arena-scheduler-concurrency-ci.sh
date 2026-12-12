#!/usr/bin/env bash
set -euo pipefail

: "${DATABASE_URL:?DATABASE_URL is required}"

tournament_id="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa01"
player_one="bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbb001"
player_two="bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbb002"
match_id="cccccccc-cccc-4ccc-8ccc-cccccccccc01"

psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<SQL
INSERT INTO auth.users (id,email) VALUES
  ('$player_one','scheduler-one@example.invalid'),
  ('$player_two','scheduler-two@example.invalid');
INSERT INTO public.tournaments (id,name,status,max_players,registration_closed_at,scheduled_start_at)
VALUES ('$tournament_id','Scheduler concurrency CI','registration_closed',16,now()-interval '11 days',now()-interval '1 day');
INSERT INTO public.players (id,tournament_id,email,email_verified,display_name,status) VALUES
  ('$player_one','$tournament_id','scheduler-one@example.invalid',true,'Scheduler One','active'),
  ('$player_two','$tournament_id','scheduler-two@example.invalid',true,'Scheduler Two','active');
INSERT INTO public.matches (id,tournament_id,player_1,player_2,stage,match_number,status)
VALUES ('$match_id','$tournament_id','$player_one','$player_two','group',1,'scheduled');
SQL

# Hold the tournament row so both scheduler invocations queue on the same
# serialization point. Release it only after both invocations are waiting.
PGAPPNAME=arena-scheduler-lock-holder psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 > /tmp/arena-scheduler-lock-holder.log 2>&1 <<SQL &
BEGIN;
SELECT id FROM public.tournaments WHERE id='$tournament_id' FOR UPDATE;
SELECT pg_sleep(30);
COMMIT;
SQL
lock_pid=$!

lock_ready=0
for _ in $(seq 1 100); do
  lock_ready=$(psql "$DATABASE_URL" -X -Atq -c "SELECT count(*) FROM pg_stat_activity WHERE application_name='arena-scheduler-lock-holder' AND query ILIKE '%pg_sleep(30)%'")
  if [ "$lock_ready" = "1" ]; then break; fi
  sleep 0.1
done
if [ "$lock_ready" != "1" ]; then
  cat /tmp/arena-scheduler-lock-holder.log
  echo "Scheduler concurrency test could not establish the row-lock holder."
  exit 1
fi

PGAPPNAME=arena-scheduler-one psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -c "SELECT private.process_arena_schedule()" > /tmp/arena-scheduler-one.log 2>&1 &
scheduler_one_pid=$!
PGAPPNAME=arena-scheduler-two psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -c "SELECT private.process_arena_schedule()" > /tmp/arena-scheduler-two.log 2>&1 &
scheduler_two_pid=$!

waiting=0
for _ in $(seq 1 100); do
  waiting=$(psql "$DATABASE_URL" -X -Atq -c "SELECT count(*) FROM pg_stat_activity WHERE application_name IN ('arena-scheduler-one','arena-scheduler-two') AND wait_event_type='Lock'")
  if [ "$waiting" = "2" ]; then break; fi
  sleep 0.1
done
if [ "$waiting" != "2" ]; then
  cat /tmp/arena-scheduler-one.log /tmp/arena-scheduler-two.log
  psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE application_name='arena-scheduler-lock-holder'" || true
  wait "$lock_pid" || true
  echo "Both scheduler invocations did not queue on the tournament row."
  exit 1
fi

psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE application_name='arena-scheduler-lock-holder'"
wait "$lock_pid" || true
wait "$scheduler_one_pid"
wait "$scheduler_two_pid"
cat /tmp/arena-scheduler-one.log /tmp/arena-scheduler-two.log

psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<SQL
DO \$assert_scheduler\$
DECLARE
  v_prepared integer;
  v_notifications integer;
BEGIN
  SELECT count(*) INTO v_prepared
  FROM public.matches
  WHERE id='$match_id' AND preparation_started_at IS NOT NULL;

  SELECT count(*) INTO v_notifications
  FROM public.arena_notifications
  WHERE reference_id='$match_id' AND event_type='fixture_published';

  IF v_prepared <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one prepared fixture; got %', v_prepared;
  END IF;
  IF v_notifications <> 2 THEN
    RAISE EXCEPTION 'Expected exactly two participant notifications; got %', v_notifications;
  END IF;
END;
\$assert_scheduler\$;
SQL

psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<SQL
DELETE FROM public.arena_notifications WHERE reference_id='$match_id';
DELETE FROM public.matches WHERE id='$match_id';
DELETE FROM public.players WHERE id IN ('$player_one','$player_two');
DELETE FROM auth.users WHERE id IN ('$player_one','$player_two');
DELETE FROM public.tournaments WHERE id='$tournament_id';
SQL

echo "PASS: overlapping scheduler invocations published one fixture and sent exactly two notifications."
