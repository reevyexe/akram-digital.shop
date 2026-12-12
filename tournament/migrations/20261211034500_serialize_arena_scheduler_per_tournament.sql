-- Prevent overlapping scheduler invocations from publishing multiple fixtures
-- for one tournament. This lock is shared with publish_next_arena_fixture(),
-- which already locks the tournament row before publishing.
CREATE OR REPLACE FUNCTION private.process_arena_schedule()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  fixture record;
  present_count integer;
  present_player uuid;
  absent_player uuid;
  system_admin uuid;
  next_fixture record;
  tournament record;
begin
  select user_id into system_admin
  from public.tournament_admins
  where role = 'owner'
  order by created_at
  limit 1;

  -- Six-hour reminders are sent only while no screenshot has been submitted.
  for fixture in
    select m.id,m.player_1,m.player_2
    from public.matches m
    where m.status = 'scheduled'
      and m.preparation_started_at is not null
      and m.screenshot_submitted_at is null
      and m.reminder_sent_at is null
      and m.preparation_started_at + interval '6 hours' <= now()
    for update skip locked
  loop
    insert into public.arena_notifications(user_id,event_type,title,body,href,reference_id)
    select participant_id,'fixture_reminder','Fixture reminder','Your Arena fixture is waiting. Submit the match screenshot after the match.','/tournament/fixtures.html',fixture.id
    from (values(fixture.player_1),(fixture.player_2)) as participants(participant_id)
    where participant_id is not null;
    update public.matches set reminder_sent_at = now() where id = fixture.id;
  end loop;

  -- At the end of the 12-hour preparation plus 24-hour match window, check attendance.
  for fixture in
    select m.id,m.tournament_id,m.player_1,m.player_2
    from public.matches m
    where m.status = 'scheduled'
      and m.preparation_started_at is not null
      and m.result_deadline_at is not null
      and m.result_deadline_at <= now()
      and m.no_show_checked_at is null
      and m.screenshot_submitted_at is null
    for update skip locked
  loop
    select count(*) into present_count
    from public.match_attendance a
    where a.match_id = fixture.id
      and a.player_id in (fixture.player_1,fixture.player_2);

    if present_count = 1 then
      select a.player_id into present_player
      from public.match_attendance a where a.match_id = fixture.id limit 1;
      absent_player := case when present_player = fixture.player_1 then fixture.player_2 else fixture.player_1 end;

      update public.matches
      set score_1 = case when present_player = coalesce(player_1,player_1_archived_id) then 3 else 0 end,
          score_2 = case when present_player = coalesce(player_2,player_2_archived_id) then 3 else 0 end,
          status = 'confirmed',
          confirmed_at = now(),
          winner_player_id = present_player,
          is_surrender = true,
          no_show_resolution = case when present_player = coalesce(player_1,player_1_archived_id) then 'player_2_surrender' else 'player_1_surrender' end,
          no_show_checked_at = now(),
          next_fixture_due_at = now() + interval '12 hours'
      where id = fixture.id;

      if system_admin is not null then
        insert into public.match_result_audit(match_id,admin_user_id,old_score_1,old_score_2,new_score_1,new_score_2,reason)
        values (fixture.id,system_admin,null,null,
          case when present_player = fixture.player_1 then 3 else 0 end,
          case when present_player = fixture.player_2 then 3 else 0 end,
          'Automatic 3–0 surrender: only one participant checked in before the deadline.');
      end if;
      perform private.record_player_inactivity(absent_player,fixture.id);
      insert into public.arena_notifications(user_id,event_type,title,body,href,reference_id)
      select participant_id,event_type,title,body,'/tournament/fixtures.html',fixture.id
      from (values
        (present_player,'surrender_win'::text,'3–0 surrender win'::text,'Your opponent did not check in before the match deadline. The fixture was recorded as a 3–0 win.'::text),
        (absent_player,'surrender_loss'::text,'Fixture recorded as a surrender loss'::text,'You did not check in before the match deadline. The fixture was recorded as a 3–0 surrender loss.'::text)
      ) as notifications(participant_id,event_type,title,body)
      where participant_id is not null;
    elsif present_count = 0 then
      update public.matches
      set score_1=0,score_2=0,status='confirmed',confirmed_at=now(),
          winner_player_id=null,no_show_resolution='both_absent',no_show_checked_at=now(),
          next_fixture_due_at=now()+interval '12 hours'
      where id = fixture.id;
      perform private.record_player_inactivity(fixture.player_1,fixture.id);
      perform private.record_player_inactivity(fixture.player_2,fixture.id);
      insert into public.admin_inbox(category,title,body,reference_id)
      values ('inactivity','Neither player checked in',
        'Neither participant checked in before the deadline. No score or points were assigned. An administrator must decide how to resolve this fixture.',
        fixture.id);
    else
      update public.matches set no_show_checked_at = now() where id = fixture.id;
      insert into public.admin_inbox(category,title,body,reference_id)
      values ('dispute','Both players checked in but no result was submitted',
        'Both players checked in, but no screenshot was submitted before the deadline. Review and decide the fixture.',
        fixture.id);
    end if;
  end loop;

  -- Publish one next fixture only after the prior result is reviewed and its 12-hour wait has elapsed.
  for tournament in
    select t.id,t.scheduled_start_at
    from public.tournaments t
    where t.status in ('registration_closed','in_progress')
      and t.scheduled_start_at is not null
      and t.scheduled_start_at <= now()
    order by t.id
  loop
    -- Serialize every scheduler run against the owner-only manual publish RPC.
    -- Without this lock, overlapping runs can SKIP LOCKED onto different fixtures
    -- while each still sees the other run's active-fixture update as uncommitted.
    perform 1
    from public.tournaments as locked_tournament
    where locked_tournament.id = tournament.id
    for update;

    if not found then
      continue;
    end if;

    -- Re-check the start gate after obtaining the row lock; another transaction
    -- may have changed tournament status or its scheduled start while we waited.
    if not exists (
      select 1
      from public.tournaments as current_tournament
      where current_tournament.id = tournament.id
        and current_tournament.status in ('registration_closed', 'in_progress')
        and current_tournament.scheduled_start_at is not null
        and current_tournament.scheduled_start_at <= now()
    ) then
      continue;
    end if;

    perform private.advance_arena_bracket(tournament.id);
    -- An inbox item being resolved is not a fixture decision. Require the
    -- owner-only resolve_fixture transition to stamp this durable marker.
    if exists (
      select 1 from public.matches m
      where m.tournament_id=tournament.id
        and m.no_show_resolution='both_absent'
        and m.no_show_reviewed_at is null
    ) then
      continue;
    end if;
    if exists (select 1 from public.matches m where m.tournament_id=tournament.id and m.status='reported') then
      continue;
    end if;
    if exists (select 1 from public.matches m where m.tournament_id=tournament.id
      and m.status='scheduled' and m.preparation_started_at is not null) then
      continue;
    end if;
    if exists (select 1 from public.admin_inbox i where i.status in ('open','in_review')
      and i.category in ('inactivity','dispute') and i.reference_id in
        (select m.id from public.matches m where m.tournament_id=tournament.id)) then
      continue;
    end if;
    if exists (select 1 from public.matches m where m.tournament_id=tournament.id
      and m.next_fixture_due_at is not null and m.next_fixture_due_at > now()) then
      continue;
    end if;

    select m.* into next_fixture
    from public.matches m
    where m.tournament_id=tournament.id and m.status='scheduled'
      and m.preparation_started_at is null
      and coalesce(m.player_1,m.player_1_archived_id) is not null
      and coalesce(m.player_2,m.player_2_archived_id) is not null
    order by case m.stage when 'group' then 1 when 'quarter_final' then 2 when 'semi_final' then 3 else 4 end,
             m.match_number nulls last,m.created_at
    limit 1
    for update skip locked;

    if next_fixture.id is not null then
      update public.matches
      set scheduled_at=now(),preparation_started_at=now(),
          result_deadline_at=now()+interval '36 hours',reminder_sent_at=null,no_show_checked_at=null,
          player_1_base_team_snapshot=coalesce(player_1_base_team_snapshot,
            (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=next_fixture.player_1)),
          player_2_base_team_snapshot=coalesce(player_2_base_team_snapshot,
            (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=next_fixture.player_2))
      where id=next_fixture.id and status='scheduled' and preparation_started_at is null;
      update public.tournaments set status='in_progress' where id=tournament.id;
      insert into public.arena_notifications(user_id,event_type,title,body,href,reference_id)
      select participant_id,'fixture_published','Your next Arena fixture is ready','Your 12-hour preparation period has started. Contact your opponent through the Instagram link on the fixture page.','/tournament/fixtures.html',next_fixture.id
      from (values(next_fixture.player_1),(next_fixture.player_2)) as participants(participant_id)
      where participant_id is not null;
    end if;
  end loop;
end;
$function$
;


-- Serialize participant check-ins and screenshot submissions with deadline
-- processing. RLS checks remain in place; these triggers close the race where a
-- request passes a statement-time policy just before the scheduler resolves the
-- fixture, then commits after the fixture has already been marked confirmed.
CREATE OR REPLACE FUNCTION private.lock_match_attendance_window()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  fixture public.matches%ROWTYPE;
  checked_at timestamptz;
BEGIN
  SELECT * INTO fixture
  FROM public.matches
  WHERE id = NEW.match_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'This fixture is no longer accepting check-ins.'
      USING ERRCODE = '23514';
  END IF;

  checked_at := clock_timestamp();
  IF fixture.status IS DISTINCT FROM 'scheduled'
     OR fixture.preparation_started_at IS NULL
     OR fixture.result_deadline_at IS NULL
     OR checked_at < fixture.preparation_started_at + interval '12 hours'
     OR checked_at >= fixture.result_deadline_at
     OR NEW.player_id IS DISTINCT FROM fixture.player_1
        AND NEW.player_id IS DISTINCT FROM fixture.player_2 THEN
    RAISE EXCEPTION 'This fixture is outside its check-in window.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.lock_match_attendance_window() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS lock_match_attendance_window ON public.match_attendance;
CREATE TRIGGER lock_match_attendance_window
BEFORE INSERT ON public.match_attendance
FOR EACH ROW
EXECUTE FUNCTION private.lock_match_attendance_window();

CREATE OR REPLACE FUNCTION private.lock_match_report_submission_window()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  fixture public.matches%ROWTYPE;
  submitted_at timestamptz;
BEGIN
  SELECT * INTO fixture
  FROM public.matches
  WHERE id = NEW.match_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'This fixture is no longer accepting match evidence.'
      USING ERRCODE = '23514';
  END IF;

  submitted_at := clock_timestamp();
  IF fixture.status IS DISTINCT FROM 'scheduled'
     OR fixture.preparation_started_at IS NULL
     OR fixture.result_deadline_at IS NULL
     OR submitted_at < fixture.preparation_started_at + interval '12 hours'
     OR submitted_at >= fixture.result_deadline_at
     OR NEW.submitted_by IS DISTINCT FROM fixture.player_1
        AND NEW.submitted_by IS DISTINCT FROM fixture.player_2 THEN
    RAISE EXCEPTION 'This fixture is outside its evidence-submission window.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.lock_match_report_submission_window() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS lock_match_report_submission_window ON public.match_reports;
CREATE TRIGGER lock_match_report_submission_window
BEFORE INSERT ON public.match_reports
FOR EACH ROW
EXECUTE FUNCTION private.lock_match_report_submission_window();
