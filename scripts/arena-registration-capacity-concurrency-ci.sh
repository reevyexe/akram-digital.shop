#!/usr/bin/env bash
set -euo pipefail

: "${DATABASE_URL:?DATABASE_URL is required}"

tournament_id="dddddddd-dddd-4ddd-8ddd-dddddddddd01"
player_one="eeeeeeee-eeee-4eee-8eee-eeeeeeee0001"
player_two="eeeeeeee-eeee-4eee-8eee-eeeeeeee0002"
player_three="eeeeeeee-eeee-4eee-8eee-eeeeeeee0003"

psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<SQL
INSERT INTO auth.users (id,email) VALUES
  ('$player_one','capacity-one@example.invalid'),
  ('$player_two','capacity-two@example.invalid'),
  ('$player_three','capacity-three@example.invalid');
INSERT INTO public.tournaments (id,name,status,max_players)
VALUES ('$tournament_id','Registration capacity concurrency CI','registration_open',2);
SQL

# Hold the tournament row while all three RPC callers queue. With the fixed
# RPC they serialize before inserting; with the old RPC the AFTER INSERT
# trigger queues only after each player row has already been created.
PGAPPNAME=arena-registration-lock-holder psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 > /tmp/arena-registration-lock-holder.log 2>&1 <<SQL &
BEGIN;
SELECT id FROM public.tournaments WHERE id='$tournament_id' FOR UPDATE;
SELECT pg_sleep(30);
COMMIT;
SQL
lock_pid=$!

lock_ready=0
for _ in $(seq 1 100); do
  lock_ready=$(psql "$DATABASE_URL" -X -Atq -c "SELECT count(*) FROM pg_stat_activity WHERE application_name='arena-registration-lock-holder' AND query ILIKE '%pg_sleep(30)%'")
  if [ "$lock_ready" = "1" ]; then break; fi
  sleep 0.1
done
if [ "$lock_ready" != "1" ]; then
  cat /tmp/arena-registration-lock-holder.log
  echo "Registration capacity test could not establish the row-lock holder."
  exit 1
fi

start_registration() {
  local app="$1"
  local user_id="$2"
  local email="$3"
  local display_name="$4"
  local log_file="$5"
  PGAPPNAME="$app" psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 >"$log_file" 2>&1 <<SQL &
\set VERBOSITY verbose
SELECT public.register_arena_player_atomic(
  '$user_id',
  '$tournament_id',
  '$email',
  '$display_name',
  NULL,
  NULL,
  'arena-season-1-v1'
);
SQL
  REGISTRATION_PID=$!
}

start_registration arena-registration-one "$player_one" "capacity-one@example.invalid" "Capacity One" /tmp/arena-registration-one.log
pid_one=$REGISTRATION_PID
start_registration arena-registration-two "$player_two" "capacity-two@example.invalid" "Capacity Two" /tmp/arena-registration-two.log
pid_two=$REGISTRATION_PID
start_registration arena-registration-three "$player_three" "capacity-three@example.invalid" "Capacity Three" /tmp/arena-registration-three.log
pid_three=$REGISTRATION_PID

waiting=0
for _ in $(seq 1 100); do
  waiting=$(psql "$DATABASE_URL" -X -Atq -c "SELECT count(*) FROM pg_stat_activity WHERE application_name IN ('arena-registration-one','arena-registration-two','arena-registration-three') AND wait_event_type='Lock'")
  if [ "$waiting" = "3" ]; then break; fi
  sleep 0.1
done
if [ "$waiting" != "3" ]; then
  cat /tmp/arena-registration-one.log /tmp/arena-registration-two.log /tmp/arena-registration-three.log
  psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE application_name='arena-registration-lock-holder'" || true
  wait "$lock_pid" || true
  echo "All registration RPC callers did not queue on the tournament lock."
  exit 1
fi

psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE application_name='arena-registration-lock-holder'"
wait "$lock_pid" || true

if wait "$pid_one"; then status_one=0; else status_one=$?; fi
if wait "$pid_two"; then status_two=0; else status_two=$?; fi
if wait "$pid_three"; then status_three=0; else status_three=$?; fi

successes=$(( (status_one == 0) + (status_two == 0) + (status_three == 0) ))
failures=$(( (status_one != 0) + (status_two != 0) + (status_three != 0) ))
if [ "$successes" -ne 2 ] || [ "$failures" -ne 1 ]; then
  cat /tmp/arena-registration-one.log /tmp/arena-registration-two.log /tmp/arena-registration-three.log
  echo "Expected exactly two successful registrations and one capacity rejection; got $successes successes and $failures failures."
  exit 1
fi

if ! grep -Fq "23514" /tmp/arena-registration-one.log /tmp/arena-registration-two.log /tmp/arena-registration-three.log; then
  cat /tmp/arena-registration-one.log /tmp/arena-registration-two.log /tmp/arena-registration-three.log
  echo "The rejected registration did not return SQLSTATE 23514."
  exit 1
fi

psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<SQL
DO \$assert_capacity\$
DECLARE
  v_player_count integer;
  v_profile_count integer;
  v_tournament_status text;
BEGIN
  SELECT count(*) INTO v_player_count
  FROM public.players
  WHERE tournament_id='$tournament_id' AND status IN ('registered','active');

  SELECT count(*) INTO v_profile_count
  FROM public.player_profiles
  WHERE user_id IN ('$player_one','$player_two','$player_three');

  SELECT status INTO v_tournament_status
  FROM public.tournaments
  WHERE id='$tournament_id';

  IF v_player_count <> 2 THEN
    RAISE EXCEPTION 'Expected exactly two registered players; got %', v_player_count;
  END IF;
  IF v_profile_count <> 2 THEN
    RAISE EXCEPTION 'Expected exactly two profile rows; got %', v_profile_count;
  END IF;
  IF v_tournament_status <> 'registration_closed' THEN
    RAISE EXCEPTION 'Expected registration_closed status; got %', v_tournament_status;
  END IF;
END;
\$assert_capacity\$;
SQL

psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<SQL
DELETE FROM public.players WHERE id IN ('$player_one','$player_two','$player_three');
DELETE FROM public.player_profiles WHERE user_id IN ('$player_one','$player_two','$player_three');
DELETE FROM public.archived_players WHERE id IN ('$player_one','$player_two','$player_three');
DELETE FROM public.arena_notifications
WHERE user_id IN ('$player_one','$player_two','$player_three') OR reference_id='$tournament_id';
DELETE FROM auth.users WHERE id IN ('$player_one','$player_two','$player_three');
DELETE FROM public.tournaments WHERE id='$tournament_id';
SQL

echo "PASS: concurrent registrations respected the two-player capacity; one request was rejected with SQLSTATE 23514."
