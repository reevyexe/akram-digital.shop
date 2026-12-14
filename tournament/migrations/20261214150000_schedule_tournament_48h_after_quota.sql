-- Schedule the tournament exactly 48 hours after the 16-player quota closes registration.
-- The timestamp is anchored to registration_closed_at (set by close_registration_when_full),
-- and all displayed calendar dates remain in Algeria time.

create or replace function private.set_tournament_start_after_quota()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  capacity integer;
  registered_count integer;
  closed_at timestamptz;
begin
  if old.status is distinct from 'registration_open'
     or new.status is distinct from 'registration_closed' then
    return new;
  end if;

  select t.max_players
    into capacity
  from public.tournaments t
  where t.id = new.id;

  select count(*)::integer
    into registered_count
  from public.players p
  where p.tournament_id = new.id
    and p.status in ('registered','active');

  -- Do not schedule an administrative early closure as if the quota were reached.
  if capacity is null or registered_count < capacity then
    return new;
  end if;

  closed_at := coalesce(new.registration_closed_at, clock_timestamp());
  new.registration_closed_at := closed_at;
  new.scheduled_start_at := closed_at + interval '48 hours';
  new.timezone := 'Africa/Algiers';
  new.starts_on := (new.scheduled_start_at at time zone 'Africa/Algiers')::date;

  return new;
end;
$function$;

revoke all on function private.set_tournament_start_after_quota() from public, anon, authenticated;

drop trigger if exists tournaments_schedule_start_after_quota on public.tournaments;

create trigger tournaments_schedule_start_after_quota
before update of status on public.tournaments
for each row
when (old.status is distinct from new.status)
execute function private.set_tournament_start_after_quota();

comment on function private.set_tournament_start_after_quota() is
  'When registration closes because the configured player quota is reached, schedules the tournament exactly 48 hours after registration_closed_at in Africa/Algiers time.';
