#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?DATABASE_URL is required}"
tid="dddddddd-dddd-4ddd-8ddd-dddddddddd01"
u1="eeeeeeee-eeee-4eee-8eee-eeeeeeee0001"
u2="eeeeeeee-eeee-4eee-8eee-eeeeeeee0002"
u3="eeeeeeee-eeee-4eee-8eee-eeeeeeee0003"
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<SQL
INSERT INTO auth.users(id,email) VALUES
 ('$u1','one@example.invalid'),('$u2','two@example.invalid'),('$u3','three@example.invalid');
INSERT INTO public.tournaments(id,name,status,max_players)
VALUES ('$tid','capacity concurrency','registration_open',2);
SQL
PGAPPNAME=arena-registration-lock-holder psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 >/tmp/registration-lock.log 2>&1 <<SQL &
BEGIN;
SELECT id FROM public.tournaments WHERE id='$tid' FOR UPDATE;
SELECT pg_sleep(15);
COMMIT;
SQL
lock_pid=$!
ready=0
for _ in $(seq 1 150); do
 ready=$(psql "$DATABASE_URL" -X -Atq -c "SELECT count(*) FROM pg_stat_activity WHERE application_name='arena-registration-lock-holder' AND query ILIKE '%pg_sleep(15)%'")
 [ "$ready" = "1" ] && break
 sleep .1
done
[ "$ready" = "1" ] || { cat /tmp/registration-lock.log; exit 1; }
start_one() {
 local app="$1" uid="$2" email="$3" name="$4" log="$5"
 PGAPPNAME="$app" psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 >"$log" 2>&1 <<SQL &
\set VERBOSITY verbose
SELECT public.register_arena_player_atomic('$uid','$tid','$email','$name',NULL,NULL,'arena-season-1-v1');
SQL
 REG_PID=$!
}
start_one arena-registration-one "$u1" one@example.invalid One /tmp/registration-one.log; p1=$REG_PID
start_one arena-registration-two "$u2" two@example.invalid Two /tmp/registration-two.log; p2=$REG_PID
start_one arena-registration-three "$u3" three@example.invalid Three /tmp/registration-three.log; p3=$REG_PID
waiting=0
for _ in $(seq 1 150); do
 waiting=$(psql "$DATABASE_URL" -X -Atq -c "SELECT count(*) FROM pg_stat_activity WHERE application_name IN ('arena-registration-one','arena-registration-two','arena-registration-three') AND wait_event_type='Lock'")
 [ "$waiting" = "3" ] && break
 sleep .1
done
if [ "$waiting" != "3" ]; then
 cat /tmp/registration-one.log /tmp/registration-two.log /tmp/registration-three.log
 psql "$DATABASE_URL" -X -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE application_name='arena-registration-lock-holder'" || true
 wait "$lock_pid" || true
 echo "FAIL: three callers did not queue on the tournament row lock"
 exit 1
fi
psql "$DATABASE_URL" -X -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE application_name='arena-registration-lock-holder'"
wait "$lock_pid" || true
if wait "$p1"; then s1=0; else s1=$?; fi
if wait "$p2"; then s2=0; else s2=$?; fi
if wait "$p3"; then s3=0; else s3=$?; fi
successes=$(( (s1 == 0) + (s2 == 0) + (s3 == 0) ))
failures=$(( (s1 != 0) + (s2 != 0) + (s3 != 0) ))
[ "$successes" = "2" ] && [ "$failures" = "1" ] || {
 cat /tmp/registration-one.log /tmp/registration-two.log /tmp/registration-three.log
 echo "FAIL: expected two successes and one rejection; got $successes/$failures"
 exit 1
}
grep -Fq "23514" /tmp/registration-one.log /tmp/registration-two.log /tmp/registration-three.log || {
 echo "FAIL: capacity rejection did not use SQLSTATE 23514"; exit 1;
}
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<SQL
DO \$check\$
BEGIN
 IF (SELECT count(*) FROM public.players WHERE tournament_id='$tid' AND status IN ('registered','active')) <> 2
 THEN RAISE EXCEPTION 'Expected exactly two player rows'; END IF;
 IF (SELECT count(*) FROM public.player_profiles WHERE user_id IN ('$u1','$u2','$u3')) <> 2
 THEN RAISE EXCEPTION 'Expected exactly two profile rows'; END IF;
 IF (SELECT status FROM public.tournaments WHERE id='$tid') <> 'registration_closed'
 THEN RAISE EXCEPTION 'Expected registration to close at quota'; END IF;
END;
\$check\$;
DELETE FROM public.players WHERE id IN ('$u1','$u2','$u3');
DELETE FROM public.player_profiles WHERE user_id IN ('$u1','$u2','$u3');
DELETE FROM auth.users WHERE id IN ('$u1','$u2','$u3');
DELETE FROM public.tournaments WHERE id='$tid';
SQL
echo "PASS: two registrations succeeded, the third was rejected, and capacity closed registration exactly at quota."
