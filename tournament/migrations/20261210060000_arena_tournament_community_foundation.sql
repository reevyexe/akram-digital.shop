-- Reevyexe Arena: additive tournament, player, notification and community foundation.
-- Safe to apply alongside the existing Season 1 data; no historical rows are deleted.

begin;

alter table public.players
  add column if not exists instagram_url text,
  add column if not exists availability_status text not null default 'available',
  add column if not exists rules_accepted_at timestamptz,
  add column if not exists rules_version text,
  add column if not exists warning_count smallint not null default 0,
  add column if not exists inactive_match_count smallint not null default 0,
  add column if not exists is_banned boolean not null default false,
  add column if not exists banned_at timestamptz,
  add column if not exists ban_reason text;

alter table public.players
  drop constraint if exists players_availability_status_check,
  add constraint players_availability_status_check
    check (availability_status in ('available','unavailable','busy')),
  drop constraint if exists players_warning_count_check,
  add constraint players_warning_count_check check (warning_count >= 0),
  drop constraint if exists players_inactive_match_count_check,
  add constraint players_inactive_match_count_check check (inactive_match_count >= 0),
  drop constraint if exists players_instagram_url_check,
  add constraint players_instagram_url_check
    check (instagram_url is null or instagram_url ~* '^https://(www\.)?instagram\.com/[A-Za-z0-9._]+/?$');

alter table public.tournaments
  alter column max_players set default 16,
  add column if not exists registration_closed_at timestamptz,
  add column if not exists draw_at timestamptz,
  add column if not exists scheduled_start_at timestamptz,
  add column if not exists completed_at timestamptz,
  add column if not exists champion_player_id_archived uuid,
  add column if not exists timezone text not null default 'Africa/Algiers',
  add column if not exists rules_version text not null default 'arena-season-1-v1';

-- Season 1 is the first 16-player tournament. Preserve registrations already made.
update public.tournaments
set max_players = 16
where name = 'Reevyexe Arena — Season 1'
  and status in ('draft','registration_open','registration_closed')
  and (select count(*) from public.players p
       where p.tournament_id = public.tournaments.id
         and p.status in ('registered','active')) <= 16;

alter table public.matches
  add column if not exists stage text not null default 'group',
  add column if not exists match_number integer,
  add column if not exists preparation_started_at timestamptz,
  add column if not exists result_deadline_at timestamptz,
  add column if not exists screenshot_submitted_at timestamptz,
  add column if not exists next_fixture_due_at timestamptz,
  add column if not exists reminder_sent_at timestamptz,
  add column if not exists no_show_checked_at timestamptz,
  add column if not exists winner_player_id uuid references public.players(id) on delete set null,
  add column if not exists player_1_archived_id uuid,
  add column if not exists player_2_archived_id uuid,
  add column if not exists winner_player_id_archived uuid,
  add column if not exists player_1_name_snapshot text,
  add column if not exists player_2_name_snapshot text,
  add column if not exists player_1_base_team_snapshot text,
  add column if not exists player_2_base_team_snapshot text,
  add column if not exists is_surrender boolean not null default false,
  add column if not exists no_show_resolution text;

alter table public.matches
  drop constraint if exists matches_stage_check,
  add constraint matches_stage_check
    check (stage in ('group','quarter_final','semi_final','final')),
  drop constraint if exists matches_no_show_resolution_check,
  add constraint matches_no_show_resolution_check
    check (no_show_resolution is null or no_show_resolution in
      ('player_1_surrender','player_2_surrender','both_absent','admin_decision'));

alter table public.match_reports
  add column if not exists proposed_winner_player_id uuid references public.players(id) on delete set null,
  add column if not exists screenshot_path text,
  add column if not exists submitted_at timestamptz not null default now(),
  add column if not exists ai_review_status text not null default 'not_configured',
  add column if not exists ai_review_notes text;

alter table public.match_reports
  drop constraint if exists match_reports_ai_review_status_check,
  add constraint match_reports_ai_review_status_check
    check (ai_review_status in ('not_configured','pending','clear','uncertain','flagged'));

-- Fact-card fields are retained for historical records but are no longer required at registration.
alter table public.player_profiles
  alter column favorite_player_name drop not null,
  alter column favorite_card_type drop not null;

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create or replace function private.is_arena_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.tournament_admins a
    where a.user_id = (select auth.uid())
      and a.role in ('owner','admin')
  );
$$;

create or replace function private.is_arena_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.tournament_admins a
    where a.user_id = (select auth.uid())
      and a.role in ('owner','admin','referee')
  );
$$;

create or replace function private.can_post()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.players p
    where p.id = (select auth.uid())
      and p.status in ('registered','active','waitlisted')
      and not p.is_banned
  );
$$;

revoke all on function private.is_arena_admin() from public;
revoke all on function private.is_arena_staff() from public;
grant execute on function private.is_arena_admin() to authenticated;
grant execute on function private.is_arena_staff() to authenticated;
revoke all on function private.can_post() from public;
grant execute on function private.can_post() to anon,authenticated;

-- Only public player fields are readable from the browser. Email and verification state remain private.
revoke select on public.players from anon, authenticated;
grant select (id,tournament_id,display_name,club_id,group_id,status,created_at,availability_status)
  on public.players to anon,authenticated;
revoke update on public.players from authenticated;
grant update (display_name,instagram_url,availability_status)
  on public.players to authenticated;

-- Serialize registration attempts and reject any registration after the 16th seat is taken.
create or replace function private.enforce_registration_capacity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  capacity integer;
  current_status text;
  registered_count integer;
begin
  if new.status not in ('registered','active') then
    return new;
  end if;

  select t.max_players,t.status into capacity,current_status
  from public.tournaments t
  where t.id=new.tournament_id
  for update;

  if capacity is null then
    raise exception using errcode='23514',message='Tournament not found.';
  end if;

  if tg_op='UPDATE' then
    if old.status in ('registered','active') then
      return new;
    end if;
  end if;

  if current_status<>'registration_open' then
    raise exception using errcode='23514',message='Registration is closed.';
  end if;

  select count(*) into registered_count
  from public.players p
  where p.tournament_id=new.tournament_id
    and p.status in ('registered','active')
    and (tg_op='INSERT' or p.id<>new.id);

  if registered_count>=capacity then
    raise exception using errcode='23514',message='The tournament has reached its player limit.';
  end if;

  return new;
end;
$$;
revoke all on function private.enforce_registration_capacity() from public;

drop trigger if exists players_enforce_registration_capacity on public.players;
create trigger players_enforce_registration_capacity
before insert or update of status on public.players
for each row execute function private.enforce_registration_capacity();


create table if not exists public.match_result_audit (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  admin_user_id uuid not null references auth.users(id),
  old_score_1 integer,
  old_score_2 integer,
  new_score_1 integer not null check (new_score_1 >= 0),
  new_score_2 integer not null check (new_score_2 >= 0),
  reason text not null check (char_length(btrim(reason)) between 3 and 1000),
  created_at timestamptz not null default now()
);

create table if not exists public.arena_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  event_type text not null,
  title text not null,
  body text not null,
  href text,
  reference_id uuid,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists arena_notifications_user_created_idx
  on public.arena_notifications(user_id,created_at desc);

create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.players(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  is_pinned boolean not null default false,
  pinned_at timestamptz,
  pinned_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists community_posts_created_idx on public.community_posts(created_at desc);

create table if not exists public.community_replies (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.community_posts(id) on delete cascade,
  author_id uuid not null references public.players(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1200),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists community_replies_post_created_idx
  on public.community_replies(post_id,created_at);

create table if not exists public.community_polls (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references public.players(id) on delete cascade,
  question text not null check (char_length(btrim(question)) between 5 and 240),
  is_official boolean not null default false,
  is_closed boolean not null default false,
  closes_at timestamptz,
  published_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.community_poll_options (
  id uuid primary key default gen_random_uuid(),
  poll_id uuid not null references public.community_polls(id) on delete cascade,
  option_text text not null check (char_length(btrim(option_text)) between 1 and 120),
  sort_order smallint not null default 0,
  unique (poll_id,sort_order)
);

create table if not exists public.community_poll_votes (
  id uuid primary key default gen_random_uuid(),
  poll_id uuid not null references public.community_polls(id) on delete cascade,
  option_id uuid not null references public.community_poll_options(id) on delete cascade,
  voter_id uuid not null references public.players(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (poll_id,voter_id)
);

create table if not exists public.official_announcements (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references auth.users(id),
  title text not null check (char_length(btrim(title)) between 3 and 180),
  body text not null check (char_length(btrim(body)) between 1 and 8000),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.arena_newsletters (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references auth.users(id),
  title text not null check (char_length(btrim(title)) between 3 and 180),
  body text not null check (char_length(btrim(body)) between 1 and 12000),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.moderation_reports (
  id uuid primary key default gen_random_uuid(),
  content_type text not null check (content_type in ('post','reply','poll')),
  content_id uuid not null,
  reported_by uuid references auth.users(id) on delete set null,
  reason text not null,
  ai_status text not null default 'pending'
    check (ai_status in ('pending','reviewed','dismissed','actioned','not_configured')),
  ai_summary text,
  admin_decision text,
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.admin_inbox (
  id uuid primary key default gen_random_uuid(),
  category text not null check (category in
    ('screenshot_review','moderation','inactivity','dispute','system')),
  title text not null,
  body text not null,
  reference_id uuid,
  status text not null default 'open' check (status in ('open','in_review','resolved','dismissed')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz,
  resolved_by uuid references auth.users(id)
);
create index if not exists admin_inbox_open_idx on public.admin_inbox(status,created_at desc);

create table if not exists public.archived_players (
  id uuid primary key,
  tournament_id uuid,
  group_id uuid,
  display_name text not null,
  base_team_name text,
  status text not null default 'withdrawn',
  created_at timestamptz,
  archived_at timestamptz not null default now(),
  archive_reason text not null default 'account_deleted'
);
alter table public.archived_players enable row level security;

alter table public.match_result_audit enable row level security;
alter table public.arena_notifications enable row level security;
alter table public.community_posts enable row level security;
alter table public.community_replies enable row level security;
alter table public.community_polls enable row level security;
alter table public.community_poll_options enable row level security;
alter table public.community_poll_votes enable row level security;
alter table public.official_announcements enable row level security;
alter table public.arena_newsletters enable row level security;
alter table public.moderation_reports enable row level security;
alter table public.admin_inbox enable row level security;

-- Screenshot evidence is private to fixture participants and tournament staff.
drop policy if exists "staff can read match reports" on public.match_reports;
create policy "staff can read match reports" on public.match_reports
  for select to authenticated using (private.is_arena_staff());
drop policy if exists "participants can read match reports" on public.match_reports;
create policy "participants can read match reports" on public.match_reports
  for select to authenticated using (
    exists (
      select 1 from public.matches m
      where m.id = match_id
        and ((m.player_1 = (select auth.uid())) or (m.player_2 = (select auth.uid())))
    )
  );
drop policy if exists "participants can submit match reports" on public.match_reports;
create policy "participants can submit match reports" on public.match_reports
  for insert to authenticated with check (
    submitted_by = (select auth.uid())
    and status = 'pending'
    and screenshot_path is not null
    and exists (
      select 1 from public.matches m
      where m.id = match_id
        and m.status = 'scheduled'
        and ((m.player_1 = (select auth.uid())) or (m.player_2 = (select auth.uid())))
        and (
          (proposed_score_1 <> proposed_score_2 and proposed_winner_player_id is null)
          or (proposed_score_1 = proposed_score_2 and proposed_winner_player_id in (m.player_1,m.player_2))
        )
    )
  );
grant select,insert on public.match_reports to authenticated;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('arena-match-evidence','arena-match-evidence',false,10485760,array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "fixture participants upload evidence" on storage.objects;
create policy "fixture participants upload evidence" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'arena-match-evidence'
    and split_part(name,'/',2) = (select auth.uid())::text
    and exists (
      select 1 from public.matches m
      where m.id::text = split_part(name,'/',1)
        and m.status = 'scheduled'
        and (m.player_1 = (select auth.uid()) or m.player_2 = (select auth.uid()))
    )
  );

drop policy if exists "fixture participants and staff read evidence" on storage.objects;
create policy "fixture participants and staff read evidence" on storage.objects
  for select to authenticated using (
    bucket_id = 'arena-match-evidence'
    and (
      private.is_arena_staff()
      or (
        split_part(name,'/',2) = (select auth.uid())::text
        and exists (
          select 1 from public.matches m
          where m.id::text = split_part(name,'/',1)
            and (m.player_1 = (select auth.uid()) or m.player_2 = (select auth.uid()))
        )
      )
    )
  );

-- Result history and notifications are private to the relevant staff/player.
drop policy if exists "staff can read result audit" on public.match_result_audit;
create policy "staff can read result audit" on public.match_result_audit
  for select to authenticated using (private.is_arena_staff());
drop policy if exists "staff can insert result audit" on public.match_result_audit;
create policy "staff can insert result audit" on public.match_result_audit
  for insert to authenticated with check (private.is_arena_staff() and admin_user_id = (select auth.uid()));

drop policy if exists "players read own arena notifications" on public.arena_notifications;
create policy "players read own arena notifications" on public.arena_notifications
  for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "players mark own notifications read" on public.arena_notifications;
create policy "players mark own notifications read" on public.arena_notifications
  for update to authenticated using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- One simple public community feed.
drop policy if exists "public can read community posts" on public.community_posts;
create policy "public can read community posts" on public.community_posts
  for select to anon,authenticated using (true);
drop policy if exists "members can create community posts" on public.community_posts;
create policy "members can create community posts" on public.community_posts
  for insert to authenticated with check (
    author_id = (select auth.uid())
    and private.can_post()
  );
drop policy if exists "authors and admins can edit community posts" on public.community_posts;
create policy "authors and admins can edit community posts" on public.community_posts
  for update to authenticated using (author_id = (select auth.uid()) or private.is_arena_admin())
  with check (author_id = (select auth.uid()) or private.is_arena_admin());
drop policy if exists "authors and admins can delete community posts" on public.community_posts;
create policy "authors and admins can delete community posts" on public.community_posts
  for delete to authenticated using (author_id = (select auth.uid()) or private.is_arena_admin());

drop policy if exists "public can read community replies" on public.community_replies;
create policy "public can read community replies" on public.community_replies
  for select to anon,authenticated using (true);
drop policy if exists "members can create community replies" on public.community_replies;
create policy "members can create community replies" on public.community_replies
  for insert to authenticated with check (
    author_id = (select auth.uid())
    and not exists (select 1 from public.players p where p.id = author_id and p.is_banned)
  );
drop policy if exists "authors and admins can edit community replies" on public.community_replies;
create policy "authors and admins can edit community replies" on public.community_replies
  for update to authenticated using (author_id = (select auth.uid()) or private.is_arena_admin())
  with check (author_id = (select auth.uid()) or private.is_arena_admin());
drop policy if exists "authors and admins can delete community replies" on public.community_replies;
create policy "authors and admins can delete community replies" on public.community_replies
  for delete to authenticated using (author_id = (select auth.uid()) or private.is_arena_admin());

drop policy if exists "public can read community polls" on public.community_polls;
create policy "public can read community polls" on public.community_polls
  for select to anon,authenticated using (not is_official or published_at is not null or private.is_arena_admin());
drop policy if exists "members can create community polls" on public.community_polls;
create policy "members can create community polls" on public.community_polls
  for insert to authenticated with check (
    created_by = (select auth.uid()) and is_official = false
    and private.can_post()
  );
drop policy if exists "admins can create official polls" on public.community_polls;
create policy "admins can create official polls" on public.community_polls
  for insert to authenticated with check (private.is_arena_admin() and created_by = (select auth.uid()) and is_official = true);
drop policy if exists "poll owners and admins can update polls" on public.community_polls;
create policy "poll owners and admins can update polls" on public.community_polls
  for update to authenticated using (created_by = (select auth.uid()) or private.is_arena_admin())
  with check (created_by = (select auth.uid()) or private.is_arena_admin());
drop policy if exists "poll owners and admins can delete polls" on public.community_polls;
create policy "poll owners and admins can delete polls" on public.community_polls
  for delete to authenticated using (created_by = (select auth.uid()) or private.is_arena_admin());

drop policy if exists "public can read poll options" on public.community_poll_options;
create policy "public can read poll options" on public.community_poll_options
  for select to anon,authenticated using (true);
drop policy if exists "poll owners and admins manage options" on public.community_poll_options;
create policy "poll owners and admins manage options" on public.community_poll_options
  for all to authenticated using (
    private.is_arena_admin() or exists (
      select 1 from public.community_polls p
      where p.id = poll_id and p.created_by = (select auth.uid()) and not p.is_official
    )
  ) with check (
    private.is_arena_admin() or exists (
      select 1 from public.community_polls p
      where p.id = poll_id and p.created_by = (select auth.uid()) and not p.is_official
    )
  );

drop policy if exists "public can see poll vote totals" on public.community_poll_votes;
drop policy if exists "voters can see their own poll vote" on public.community_poll_votes;
create policy "voters can see their own poll vote" on public.community_poll_votes
  for select to authenticated using (voter_id = (select auth.uid()));
drop policy if exists "members can vote once per poll" on public.community_poll_votes;
create policy "members can vote once per poll" on public.community_poll_votes
  for insert to authenticated with check (
    voter_id = (select auth.uid())
    and exists (
      select 1 from public.community_polls p
      where p.id = poll_id and not p.is_closed
        and (p.closes_at is null or p.closes_at > now())
    )
    and exists (
      select 1 from public.community_poll_options o
      where o.id = option_id and o.poll_id = community_poll_votes.poll_id
    )
  );

-- Official content is read-only to the public and writable only by administrators.
drop policy if exists "public can read published announcements" on public.official_announcements;
create policy "public can read published announcements" on public.official_announcements
  for select to anon,authenticated using (published_at is not null or private.is_arena_admin());
drop policy if exists "admins manage announcements" on public.official_announcements;
create policy "admins manage announcements" on public.official_announcements
  for all to authenticated using (private.is_arena_admin())
  with check (private.is_arena_admin());

drop policy if exists "public can read published newsletters" on public.arena_newsletters;
create policy "public can read published newsletters" on public.arena_newsletters
  for select to anon,authenticated using (published_at is not null or private.is_arena_admin());
drop policy if exists "admins manage newsletters" on public.arena_newsletters;
create policy "admins manage newsletters" on public.arena_newsletters
  for all to authenticated using (private.is_arena_admin())
  with check (private.is_arena_admin());

drop policy if exists "admins read moderation reports" on public.moderation_reports;
create policy "admins read moderation reports" on public.moderation_reports
  for select to authenticated using (private.is_arena_admin());
drop policy if exists "members can report community content" on public.moderation_reports;
create policy "members can report community content" on public.moderation_reports
  for insert to authenticated with check (reported_by = (select auth.uid()));
drop policy if exists "admins manage moderation reports" on public.moderation_reports;
create policy "admins manage moderation reports" on public.moderation_reports
  for update to authenticated using (private.is_arena_admin())
  with check (private.is_arena_admin());

drop policy if exists "admins manage inbox" on public.admin_inbox;
create policy "admins manage inbox" on public.admin_inbox
  for all to authenticated using (private.is_arena_admin())
  with check (private.is_arena_admin());

-- Explicit grants; RLS remains the row-level security boundary.
grant select,insert,delete on public.community_posts to authenticated;
revoke update on public.community_posts from authenticated;
grant update (body) on public.community_posts to authenticated;
grant select on public.community_posts to anon;
grant select,insert,delete on public.community_replies to authenticated;
revoke update on public.community_replies from authenticated;
grant update (body) on public.community_replies to authenticated;
grant select on public.community_replies to anon;
grant select,insert,delete on public.community_polls to authenticated;
revoke update on public.community_polls from authenticated;
grant update (question,closes_at,is_closed) on public.community_polls to authenticated;
grant select on public.community_polls to anon;
grant select,insert,update,delete on public.community_poll_options to authenticated;
grant select on public.community_poll_options to anon;

-- Expose only aggregate poll totals; individual voter identities and choices stay private.
create or replace view public.community_poll_results
with (security_invoker = false)
as
select poll_id,option_id,count(*)::integer as vote_count
from public.community_poll_votes
group by poll_id,option_id;
grant select on public.community_poll_results to anon,authenticated;
grant select,insert on public.community_poll_votes to authenticated;
grant select,insert,update,delete on public.official_announcements to authenticated;
grant select on public.official_announcements to anon;
grant select,insert,update,delete on public.arena_newsletters to authenticated;
grant select on public.arena_newsletters to anon;
grant select,insert on public.moderation_reports to authenticated;
grant update on public.moderation_reports to authenticated;
grant select,insert,update,delete on public.admin_inbox to authenticated;
grant select,insert on public.match_result_audit to authenticated;
grant select,update on public.arena_notifications to authenticated;

-- Derive career totals from confirmed matches; penalty winners and both-absent fixtures are handled explicitly.
create or replace view public.player_tournament_stats
with (security_invoker = false)
as
with appearances as (
  select coalesce(m.player_1,m.player_1_archived_id) as player_id,m.tournament_id,
         m.score_1 as gf,m.score_2 as ga,
         coalesce(m.winner_player_id,m.winner_player_id_archived) as winner_id,m.no_show_resolution
  from public.matches m
  where m.status='confirmed' and coalesce(m.player_1,m.player_1_archived_id) is not null
  union all
  select coalesce(m.player_2,m.player_2_archived_id) as player_id,m.tournament_id,
         m.score_2 as gf,m.score_1 as ga,
         coalesce(m.winner_player_id,m.winner_player_id_archived) as winner_id,m.no_show_resolution
  from public.matches m
  where m.status='confirmed' and coalesce(m.player_2,m.player_2_archived_id) is not null
),
participants as (
  select p.id,p.display_name from public.players p
  union all
  select a.id,a.display_name from public.archived_players a
)
select p.id as player_id,p.display_name,
       count(a.player_id)::integer as matches_played,
       count(*) filter (where a.no_show_resolution is distinct from 'both_absent'
         and (a.winner_id=p.id or (a.winner_id is null and a.gf>a.ga)))::integer as wins,
       count(*) filter (where a.no_show_resolution is distinct from 'both_absent'
         and a.winner_id is null and a.gf=a.ga)::integer as draws,
       count(*) filter (where a.no_show_resolution is distinct from 'both_absent'
         and (a.winner_id is not null and a.winner_id<>p.id or a.winner_id is null and a.gf<a.ga))::integer as losses,
       coalesce(sum(a.gf),0)::integer as goals_scored,
       coalesce(sum(a.ga),0)::integer as goals_conceded,
       (coalesce(sum(a.gf),0)-coalesce(sum(a.ga),0))::integer as goal_difference
from participants p
left join appearances a on a.player_id=p.id
group by p.id,p.display_name;

create or replace view public.arena_player_directory
with (security_invoker = false)
as
select p.id,p.tournament_id,p.group_id,p.display_name,p.status,p.club_id,c.name as base_team_name,
       case when private.can_post() then p.instagram_url else null::text end as instagram_url,
       p.availability_status,false as is_archived
from public.players p
left join public.clubs c on c.id=p.club_id
union all
select a.id,a.tournament_id,a.group_id,a.display_name,a.status,null::uuid,a.base_team_name,null::text,'unavailable'::text,true
from public.archived_players a;
grant select on public.arena_player_directory to anon,authenticated;

grant select on public.player_tournament_stats to anon,authenticated;

create or replace view public.arena_leaderboards
with (security_invoker = true)
as
select s.*,
       rank() over (order by goals_scored desc) as goals_rank,
       rank() over (order by goals_conceded asc, matches_played desc) as defence_rank,
       rank() over (order by wins desc, goal_difference desc) as wins_rank,
       rank() over (order by losses desc, matches_played desc) as losses_rank
from public.player_tournament_stats s;

grant select on public.arena_leaderboards to anon,authenticated;

-- Close registration as soon as the configured capacity is reached.
create or replace function private.close_registration_when_full()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  capacity integer;
  current_status text;
  registered_count integer;
  player_ids uuid[];
  new_group_id uuid;
  group_index integer;
  player_index integer;
  group_names text[] := array['Group A','Group B','Group C','Group D'];
begin
  if new.status not in ('registered','active') then
    return new;
  end if;

  select t.max_players,t.status into capacity,current_status
  from public.tournaments t
  where t.id = new.tournament_id
  for update;

  if capacity is null or current_status <> 'registration_open' then
    return new;
  end if;

  select count(*) into registered_count
  from public.players p
  where p.tournament_id = new.tournament_id
    and p.status in ('registered','active');

  if registered_count < capacity then
    return new;
  end if;

  update public.tournaments
  set status = 'registration_closed',
      registration_closed_at = coalesce(registration_closed_at,now())
  where id = new.tournament_id and status = 'registration_open';

  -- The first Arena tournament is a 16-player competition: draw once, then lock groups.
  if capacity = 16
     and not exists (select 1 from public.groups g where g.tournament_id = new.tournament_id) then
    select array_agg(p.id order by random()) into player_ids
    from public.players p
    where p.tournament_id = new.tournament_id
      and p.status in ('registered','active');

    if coalesce(cardinality(player_ids),0) = 16 then
      for group_index in 1..4 loop
        insert into public.groups(tournament_id,name)
        values (new.tournament_id,group_names[group_index])
        returning id into new_group_id;

        for player_index in ((group_index - 1) * 4 + 1)..(group_index * 4) loop
          update public.players
          set group_id = new_group_id
          where id = player_ids[player_index];
        end loop;
      end loop;

      insert into public.matches(tournament_id,group_id,player_1,player_2,stage,match_number,status,
                                 player_1_base_team_snapshot,player_2_base_team_snapshot)
      select new.tournament_id,pairs.group_id,pairs.player_1,pairs.player_2,'group',pairs.match_number,'scheduled',
             c1.name,c2.name
      from (
        select g.id as group_id,p1.id as player_1,p2.id as player_2,
               row_number() over (partition by g.id order by random())::integer as match_number
        from public.groups g
        join public.players p1 on p1.group_id = g.id
        join public.players p2 on p2.group_id = g.id and p1.id < p2.id
        where g.tournament_id = new.tournament_id
      ) pairs
      join public.players p1 on p1.id=pairs.player_1
      join public.players p2 on p2.id=pairs.player_2
      left join public.clubs c1 on c1.id=p1.club_id
      left join public.clubs c2 on c2.id=p2.club_id;

      update public.tournaments
      set draw_at = coalesce(draw_at,now())
      where id = new.tournament_id;
    end if;
  end if;

  return new;
end;
$$;

revoke all on function private.close_registration_when_full() from public;

drop trigger if exists players_close_registration_when_full on public.players;
create trigger players_close_registration_when_full
after insert or update of status on public.players
for each row execute function private.close_registration_when_full();

-- Check-in records let the tournament distinguish a no-show from a match that is still being played.
create table if not exists public.match_attendance (
  match_id uuid not null references public.matches(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  checked_in_at timestamptz not null default now(),
  primary key (match_id,player_id)
);
alter table public.match_attendance enable row level security;
drop policy if exists "participants can check in" on public.match_attendance;
create policy "participants can check in" on public.match_attendance
  for insert to authenticated with check (
    player_id = (select auth.uid())
    and exists (
      select 1 from public.matches m
      where m.id = match_id and m.status = 'scheduled'
        and m.preparation_started_at is not null
        and (m.player_1 = (select auth.uid()) or m.player_2 = (select auth.uid()))
    )
  );
drop policy if exists "participants and staff can read checkins" on public.match_attendance;
create policy "participants and staff can read checkins" on public.match_attendance
  for select to authenticated using (
    private.is_arena_staff()
    or exists (
      select 1 from public.matches m
      where m.id = match_id
        and (m.player_1 = (select auth.uid()) or m.player_2 = (select auth.uid()))
    )
  );
grant select,insert on public.match_attendance to authenticated;

-- A submitted result also proves that the submitting player attended.
-- A submitted screenshot pauses the fixture countdown and creates an admin review item.
create unique index if not exists match_reports_one_pending_per_match
  on public.match_reports(match_id) where status = 'pending';

create or replace function private.on_match_report_submitted()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.match_attendance(match_id,player_id)
  values (new.match_id,new.submitted_by)
  on conflict (match_id,player_id) do nothing;

  update public.matches
  set status = 'reported',
      reported_by = new.submitted_by,
      screenshot_submitted_at = new.submitted_at,
      next_fixture_due_at = new.submitted_at + interval '12 hours'
  where id = new.match_id and status = 'scheduled';

  insert into public.admin_inbox(category,title,body,reference_id)
  values (
    'screenshot_review',
    'Match screenshot needs review',
    'A player submitted match evidence. Review the screenshot and accept or correct the result.',
    new.match_id
  );

  insert into public.arena_notifications(user_id,event_type,title,body,reference_id)
  select participant_id,'match_evidence_submitted','Screenshot submitted',
         'The match screenshot was submitted. The fixture countdown is paused while the result is reviewed.',
         new.match_id
  from (
    select m.player_1 as participant_id from public.matches m where m.id = new.match_id
    union
    select m.player_2 as participant_id from public.matches m where m.id = new.match_id
  ) participants
  where participant_id is not null;

  return new;
end;
$$;

revoke all on function private.on_match_report_submitted() from public;
drop trigger if exists match_reports_after_submit on public.match_reports;
create trigger match_reports_after_submit
after insert on public.match_reports
for each row execute function private.on_match_report_submitted();

-- Group tables use the verified winner (including penalties); both-absent fixtures award no points.
create or replace view public.arena_group_standings
with (security_invoker = false)
as
with sides as (
  select m.group_id,coalesce(m.player_1,m.player_1_archived_id) as player_id,
         m.score_1 as gf,m.score_2 as ga,
         coalesce(m.winner_player_id,m.winner_player_id_archived) as winner_id,m.no_show_resolution
  from public.matches m where m.stage='group' and m.status='confirmed' and m.group_id is not null
  union all
  select m.group_id,coalesce(m.player_2,m.player_2_archived_id) as player_id,
         m.score_2 as gf,m.score_1 as ga,
         coalesce(m.winner_player_id,m.winner_player_id_archived) as winner_id,m.no_show_resolution
  from public.matches m where m.stage='group' and m.status='confirmed' and m.group_id is not null
),
participants as (
  select p.tournament_id,p.group_id,p.id,p.display_name,p.status from public.players p
  union all
  select a.tournament_id,a.group_id,a.id,a.display_name,a.status from public.archived_players a
)
select p.tournament_id,p.group_id,g.name as group_name,p.id as player_id,p.display_name,p.status,
       count(s.player_id)::integer as played,
       count(*) filter (where s.no_show_resolution is distinct from 'both_absent'
         and (s.winner_id=p.id or (s.winner_id is null and s.gf>s.ga)))::integer as wins,
       count(*) filter (where s.no_show_resolution is distinct from 'both_absent'
         and s.winner_id is null and s.gf=s.ga)::integer as draws,
       count(*) filter (where s.no_show_resolution is distinct from 'both_absent'
         and (s.winner_id is not null and s.winner_id<>p.id or s.winner_id is null and s.gf<s.ga))::integer as losses,
       coalesce(sum(s.gf),0)::integer as goals_for,
       coalesce(sum(s.ga),0)::integer as goals_against,
       (coalesce(sum(s.gf),0)-coalesce(sum(s.ga),0))::integer as goal_difference,
       coalesce(sum(case
         when s.winner_id=p.id then 3
         when s.winner_id is null and s.no_show_resolution is distinct from 'both_absent' and s.gf=s.ga then 1
         when s.winner_id is null and s.no_show_resolution is distinct from 'both_absent' and s.gf>s.ga then 3
         else 0 end),0)::integer as points
from participants p
join public.groups g on g.id=p.group_id
left join sides s on s.player_id=p.id and s.group_id=p.group_id
group by p.tournament_id,p.group_id,g.name,p.id,p.display_name,p.status;

grant select on public.arena_group_standings to anon,authenticated;

create or replace function private.advance_arena_bracket(p_tournament_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  stage_count integer;
  all_confirmed boolean;
  group_size integer;
  tie_count integer;
  group_index integer;
  group_names text[] := array['Group A','Group B','Group C','Group D'];
  qualifiers jsonb := '{}'::jsonb;
  first_id uuid;
  second_id uuid;
  first_archived uuid;
  second_archived uuid;
begin
  select count(*),coalesce(bool_and(status='confirmed'),false)
    into stage_count,all_confirmed
  from public.matches
  where tournament_id=p_tournament_id and stage='group';

  if stage_count=24 and all_confirmed
     and not exists(select 1 from public.matches where tournament_id=p_tournament_id and stage='quarter_final') then
    for group_index in 1..4 loop
      select count(*) into group_size
      from public.arena_group_standings
      where tournament_id=p_tournament_id and group_name=group_names[group_index]
        and status in ('registered','active','waitlisted');

      select count(*) into tie_count
      from (
        select rank() over(order by points desc,goal_difference desc,goals_for desc) as qualification_rank,
               count(*) over(partition by points,goal_difference,goals_for) as tied_count
        from public.arena_group_standings
        where tournament_id=p_tournament_id and group_name=group_names[group_index]
          and status in ('registered','active','waitlisted')
      ) ranked
      where qualification_rank<=2 and tied_count>1;

      if group_size<2 or tie_count>0 then
        if not exists(select 1 from public.admin_inbox where category='system' and status='open'
          and reference_id=p_tournament_id and title='Group qualification needs review') then
          insert into public.admin_inbox(category,title,body,reference_id)
          values('system','Group qualification needs review',
            group_names[group_index]||' has too few eligible players or a tie affecting the top-two positions. Review the standings before creating the quarter-finals.',
            p_tournament_id);
        end if;
        return;
      end if;

      select player_id into first_id
      from public.arena_group_standings
      where tournament_id=p_tournament_id and group_name=group_names[group_index]
        and status in ('registered','active','waitlisted')
      order by points desc,goal_difference desc,goals_for desc,player_id limit 1;

      select player_id into second_id
      from public.arena_group_standings
      where tournament_id=p_tournament_id and group_name=group_names[group_index]
        and status in ('registered','active','waitlisted')
      order by points desc,goal_difference desc,goals_for desc,player_id offset 1 limit 1;

      qualifiers:=qualifiers||jsonb_build_object(group_names[group_index],
        jsonb_build_object('first',first_id,'second',second_id));
    end loop;

    insert into public.matches(tournament_id,player_1,player_2,stage,match_number,status,
      player_1_name_snapshot,player_2_name_snapshot,player_1_base_team_snapshot,player_2_base_team_snapshot)
    values
      (p_tournament_id,(qualifiers->'Group A'->>'first')::uuid,(qualifiers->'Group B'->>'second')::uuid,'quarter_final',1,'scheduled',
       (select p.display_name from public.players p where p.id=(qualifiers->'Group A'->>'first')::uuid),
       (select p.display_name from public.players p where p.id=(qualifiers->'Group B'->>'second')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group A'->>'first')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group B'->>'second')::uuid)),
      (p_tournament_id,(qualifiers->'Group B'->>'first')::uuid,(qualifiers->'Group A'->>'second')::uuid,'quarter_final',2,'scheduled',
       (select p.display_name from public.players p where p.id=(qualifiers->'Group B'->>'first')::uuid),
       (select p.display_name from public.players p where p.id=(qualifiers->'Group A'->>'second')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group B'->>'first')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group A'->>'second')::uuid)),
      (p_tournament_id,(qualifiers->'Group C'->>'first')::uuid,(qualifiers->'Group D'->>'second')::uuid,'quarter_final',3,'scheduled',
       (select p.display_name from public.players p where p.id=(qualifiers->'Group C'->>'first')::uuid),
       (select p.display_name from public.players p where p.id=(qualifiers->'Group D'->>'second')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group C'->>'first')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group D'->>'second')::uuid)),
      (p_tournament_id,(qualifiers->'Group D'->>'first')::uuid,(qualifiers->'Group C'->>'second')::uuid,'quarter_final',4,'scheduled',
       (select p.display_name from public.players p where p.id=(qualifiers->'Group D'->>'first')::uuid),
       (select p.display_name from public.players p where p.id=(qualifiers->'Group C'->>'second')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group D'->>'first')::uuid),
       (select c.name from public.players p left join public.clubs c on c.id=p.club_id where p.id=(qualifiers->'Group C'->>'second')::uuid));
  end if;

  select count(*),coalesce(bool_and(status='confirmed'
    and coalesce(winner_player_id,winner_player_id_archived) is not null),false)
    into stage_count,all_confirmed
  from public.matches where tournament_id=p_tournament_id and stage='quarter_final';

  if stage_count=4 and all_confirmed
     and not exists(select 1 from public.matches where tournament_id=p_tournament_id and stage='semi_final') then
    with pairs as (
      select 1 as match_number,a.winner_player_id as p1,b.winner_player_id as p2,
             a.winner_player_id_archived as a1,b.winner_player_id_archived as a2
      from public.matches a join public.matches b
        on b.tournament_id=a.tournament_id and b.stage='quarter_final' and b.match_number=2
      where a.tournament_id=p_tournament_id and a.stage='quarter_final' and a.match_number=1
      union all
      select 2,a.winner_player_id,b.winner_player_id,a.winner_player_id_archived,b.winner_player_id_archived
      from public.matches a join public.matches b
        on b.tournament_id=a.tournament_id and b.stage='quarter_final' and b.match_number=4
      where a.tournament_id=p_tournament_id and a.stage='quarter_final' and a.match_number=3
    )
    insert into public.matches(tournament_id,player_1,player_2,player_1_archived_id,player_2_archived_id,
      player_1_name_snapshot,player_2_name_snapshot,player_1_base_team_snapshot,player_2_base_team_snapshot,
      stage,match_number,status)
    select p_tournament_id,p.p1,p.p2,p.a1,p.a2,
      coalesce(active1.display_name,archived1.display_name),coalesce(active2.display_name,archived2.display_name),
      coalesce(club1.name,archived1.base_team_name),coalesce(club2.name,archived2.base_team_name),
      'semi_final',p.match_number,'scheduled'
    from pairs p
    left join public.players active1 on active1.id=p.p1
    left join public.archived_players archived1 on archived1.id=p.a1
    left join public.clubs club1 on club1.id=active1.club_id
    left join public.players active2 on active2.id=p.p2
    left join public.archived_players archived2 on archived2.id=p.a2
    left join public.clubs club2 on club2.id=active2.club_id;
  end if;

  select count(*),coalesce(bool_and(status='confirmed'
    and coalesce(winner_player_id,winner_player_id_archived) is not null),false)
    into stage_count,all_confirmed
  from public.matches where tournament_id=p_tournament_id and stage='semi_final';

  if stage_count=2 and all_confirmed
     and not exists(select 1 from public.matches where tournament_id=p_tournament_id and stage='final') then
    insert into public.matches(tournament_id,player_1,player_2,player_1_archived_id,player_2_archived_id,
      player_1_name_snapshot,player_2_name_snapshot,player_1_base_team_snapshot,player_2_base_team_snapshot,
      stage,match_number,status)
    select p_tournament_id,a.winner_player_id,b.winner_player_id,a.winner_player_id_archived,b.winner_player_id_archived,
      coalesce(active1.display_name,archived1.display_name),coalesce(active2.display_name,archived2.display_name),
      coalesce(club1.name,archived1.base_team_name),coalesce(club2.name,archived2.base_team_name),
      'final',1,'scheduled'
    from public.matches a join public.matches b
      on b.tournament_id=a.tournament_id and b.stage='semi_final' and b.match_number=2
    left join public.players active1 on active1.id=a.winner_player_id
    left join public.archived_players archived1 on archived1.id=a.winner_player_id_archived
    left join public.clubs club1 on club1.id=active1.club_id
    left join public.players active2 on active2.id=b.winner_player_id
    left join public.archived_players archived2 on archived2.id=b.winner_player_id_archived
    left join public.clubs club2 on club2.id=active2.club_id
    where a.tournament_id=p_tournament_id and a.stage='semi_final' and a.match_number=1;
  end if;

  select winner_player_id,winner_player_id_archived into first_id,second_archived
  from public.matches
  where tournament_id=p_tournament_id and stage='final' and status='confirmed'
    and coalesce(winner_player_id,winner_player_id_archived) is not null
  limit 1;

  if first_id is not null or second_archived is not null then
    update public.tournaments
    set status='completed',champion_player_id=first_id,champion_player_id_archived=second_archived,
        completed_at=coalesce(completed_at,now())
    where id=p_tournament_id;
  end if;
end;
$$;

revoke all on function private.advance_arena_bracket(uuid) from public;

-- Process reminders, match deadlines and the 12-hour next-fixture queue.
create or replace function private.record_player_inactivity(p_player_id uuid,p_match_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_count integer;
  player_label text;
begin
  update public.players
  set inactive_match_count = inactive_match_count + 1,
      warning_count = case when inactive_match_count = 0 then warning_count + 1 else warning_count end
  where id = p_player_id
  returning inactive_match_count,display_name into new_count,player_label;

  if new_count is null then return; end if;

  if new_count = 1 then
    insert into public.arena_notifications(user_id,event_type,title,body,href,reference_id)
    values (p_player_id,'automatic_first_warning','First inactivity warning',
      'You missed a scheduled Arena fixture. Please check your next fixture and contact your opponent.',
      '/tournament/fixtures.html',p_match_id);
  elsif new_count = 2 then
    insert into public.admin_inbox(category,title,body,reference_id)
    values ('inactivity','Second inactive match',
      player_label||' has missed a second fixture. Review the account and decide whether to issue a further warning.',
      p_match_id);
  else
    insert into public.admin_inbox(category,title,body,reference_id)
    values ('inactivity','Third inactive match — administrator decision',
      player_label||' has reached three inactive matches. Review the account and decide whether to warn, suspend or delete it. No account action is automatic.',
      p_match_id);
  end if;
end;
$$;
revoke all on function private.record_player_inactivity(uuid,uuid) from public;

create or replace function private.process_arena_schedule()
returns void
language plpgsql
security definer
set search_path = ''
as $$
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
  loop
    perform private.advance_arena_bracket(tournament.id);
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
      and m.player_1 is not null and m.player_2 is not null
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
$$;
revoke all on function private.process_arena_schedule() from public;

create extension if not exists pg_cron with schema pg_catalog;
select cron.unschedule(jobid) from cron.job where jobname = 'reevyexe-arena-scheduler';
select cron.schedule('reevyexe-arena-scheduler','* * * * *','select private.process_arena_schedule();');

-- Preserve player identity and historical match attribution when an auth account is deleted.
create or replace function private.archive_player_before_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  team_name text;
  system_admin uuid;
  affected record;
begin
  select c.name into team_name from public.clubs c where c.id=old.club_id;
  select user_id into system_admin from public.tournament_admins where role='owner' order by created_at limit 1;

  insert into public.archived_players(id,tournament_id,group_id,display_name,base_team_name,status,created_at,archive_reason)
  values(old.id,old.tournament_id,old.group_id,old.display_name,team_name,'withdrawn',old.created_at,'account_deleted')
  on conflict(id) do nothing;

  update public.tournaments set champion_player_id_archived=old.id where champion_player_id=old.id;

  update public.matches
  set player_1_archived_id=case when player_1=old.id then old.id else player_1_archived_id end,
      player_2_archived_id=case when player_2=old.id then old.id else player_2_archived_id end,
      winner_player_id_archived=case when winner_player_id=old.id then old.id else winner_player_id_archived end,
      player_1_name_snapshot=case when player_1=old.id then old.display_name else player_1_name_snapshot end,
      player_2_name_snapshot=case when player_2=old.id then old.display_name else player_2_name_snapshot end,
      player_1_base_team_snapshot=case when player_1=old.id then team_name else player_1_base_team_snapshot end,
      player_2_base_team_snapshot=case when player_2=old.id then team_name else player_2_base_team_snapshot end
  where player_1=old.id or player_2=old.id or winner_player_id=old.id;

  -- Once an administrator deletes a participant, their remaining scheduled fixtures become 3–0 surrender wins.
  for affected in
    select m.id,m.player_1,m.player_2
    from public.matches m
    where m.status='scheduled' and (m.player_1=old.id or m.player_2=old.id)
  loop
    if affected.player_1=old.id and affected.player_2 is not null then
      update public.matches set score_1=0,score_2=3,status='confirmed',confirmed_at=now(),
        winner_player_id=affected.player_2,is_surrender=true,no_show_resolution='player_1_surrender',
        no_show_checked_at=now(),next_fixture_due_at=now()+interval '12 hours'
      where id=affected.id;
      insert into public.arena_notifications(user_id,event_type,title,body,href,reference_id)
      values(affected.player_2,'surrender_win','3–0 surrender win','Your opponent account was removed by an administrator. This fixture was recorded as a 3–0 surrender win.','/tournament/fixtures.html',affected.id);
      if system_admin is not null then
        insert into public.match_result_audit(match_id,admin_user_id,new_score_1,new_score_2,reason)
        values(affected.id,system_admin,0,3,'Automatic 3–0 surrender after administrator-approved account deletion.');
      end if;
    elsif affected.player_2=old.id and affected.player_1 is not null then
      update public.matches set score_1=3,score_2=0,status='confirmed',confirmed_at=now(),
        winner_player_id=affected.player_1,is_surrender=true,no_show_resolution='player_2_surrender',
        no_show_checked_at=now(),next_fixture_due_at=now()+interval '12 hours'
      where id=affected.id;
      insert into public.arena_notifications(user_id,event_type,title,body,href,reference_id)
      values(affected.player_1,'surrender_win','3–0 surrender win','Your opponent account was removed by an administrator. This fixture was recorded as a 3–0 surrender win.','/tournament/fixtures.html',affected.id);
      if system_admin is not null then
        insert into public.match_result_audit(match_id,admin_user_id,new_score_1,new_score_2,reason)
        values(affected.id,system_admin,3,0,'Automatic 3–0 surrender after administrator-approved account deletion.');
      end if;
    else
      update public.matches set status='cancelled',no_show_resolution='both_absent',no_show_checked_at=now()
      where id=affected.id;
      insert into public.admin_inbox(category,title,body,reference_id)
      values('inactivity','Deleted player left an unresolved fixture','A participant account was deleted and the other participant is unavailable. Review this fixture manually.',affected.id);
    end if;
  end loop;
  return old;
end;
$$;

revoke all on function private.archive_player_before_delete() from public;
drop trigger if exists players_archive_before_delete on public.players;
create trigger players_archive_before_delete
before delete on public.players
for each row execute function private.archive_player_before_delete();

commit;
