-- Reevyexe Arena community features: polls and news.
create table if not exists public.arena_polls (
  id uuid primary key default gen_random_uuid(),
  question text not null check (char_length(question) between 5 and 240),
  is_open boolean not null default false,
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at > starts_at)
);
create table if not exists public.arena_poll_options (
  id uuid primary key default gen_random_uuid(),
  poll_id uuid not null references public.arena_polls(id) on delete cascade,
  label text not null check (char_length(label) between 1 and 120),
  sort_order integer not null default 0,
  unique (poll_id, id)
);
create table if not exists public.arena_poll_votes (
  id uuid primary key default gen_random_uuid(),
  poll_id uuid not null references public.arena_polls(id) on delete cascade,
  option_id uuid not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (poll_id, user_id),
  foreign key (poll_id, option_id) references public.arena_poll_options(poll_id, id) on delete cascade
);
create table if not exists public.arena_news (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 5 and 180),
  slug text not null unique,
  summary text not null check (char_length(summary) between 10 and 400),
  body text not null,
  is_published boolean not null default false,
  published_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.arena_polls enable row level security;
alter table public.arena_poll_options enable row level security;
alter table public.arena_poll_votes enable row level security;
alter table public.arena_news enable row level security;
create policy "public can read open polls" on public.arena_polls
 for select to anon, authenticated using (is_open = true);
create policy "public can read options for open polls" on public.arena_poll_options
 for select to anon, authenticated using (
   exists (select 1 from public.arena_polls p where p.id = poll_id and p.is_open = true)
 );
create policy "players can read own poll vote" on public.arena_poll_votes\n for select to authenticated using (user_id = (select auth.uid()));\ncreate policy "public can read published news" on public.arena_news
 for select to anon, authenticated using (is_published = true);
revoke all on public.arena_polls, public.arena_poll_options, public.arena_poll_votes, public.arena_news from anon, authenticated;
grant select on public.arena_polls, public.arena_poll_options, public.arena_news to anon, authenticated;\ngrant select on public.arena_poll_votes to authenticated;
grant select, insert, update, delete on public.arena_polls, public.arena_poll_options, public.arena_news to service_role;
grant select, insert, update, delete on public.arena_poll_votes to service_role;

create or replace function public.cast_arena_poll_vote(p_poll_id uuid, p_option_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  voter uuid := auth.uid();
begin
  if voter is null then
    raise exception 'Sign in is required to vote' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.players p
    where p.id = voter and p.status = 'active'
  ) then
    raise exception 'Only active tournament players can vote' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.arena_polls p
    where p.id = p_poll_id and p.is_open = true
      and (p.starts_at is null or p.starts_at <= now())
      and (p.ends_at is null or p.ends_at > now())
  ) then
    raise exception 'This poll is not currently open' using errcode = '23514';
  end if;
  if not exists (
    select 1 from public.arena_poll_options o
    where o.id = p_option_id and o.poll_id = p_poll_id
  ) then
    raise exception 'Invalid poll option' using errcode = '23503';
  end if;
  insert into public.arena_poll_votes (poll_id, option_id, user_id)
  values (p_poll_id, p_option_id, voter);
exception
  when unique_violation then
    raise exception 'You have already voted in this poll' using errcode = '23505';
end;
$$;
revoke all on function public.cast_arena_poll_vote(uuid, uuid) from public, anon;
grant execute on function public.cast_arena_poll_vote(uuid, uuid) to authenticated;

create or replace function public.get_arena_poll_results(p_poll_id uuid)
returns table(option_id uuid, option_label text, vote_count bigint)
language sql
security definer
set search_path = ''
as $$
  select o.id, o.label, count(v.id)::bigint
  from public.arena_poll_options o
  join public.arena_polls p on p.id = o.poll_id
  left join public.arena_poll_votes v on v.option_id = o.id and v.poll_id = p.id
  where p.id = p_poll_id and p.is_open = true
  group by o.id, o.label, o.sort_order
  order by o.sort_order, o.label;
$$;
revoke all on function public.get_arena_poll_results(uuid) from public;
grant execute on function public.get_arena_poll_results(uuid) to anon, authenticated;

grant usage on schema public to anon, authenticated, service_role;
