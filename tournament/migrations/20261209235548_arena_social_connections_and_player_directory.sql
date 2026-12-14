
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  user_low uuid not null references public.players(id) on delete cascade,
  user_high uuid not null references public.players(id) on delete cascade,
  requested_by uuid not null references public.players(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint friendships_distinct_users check (user_low < user_high),
  constraint friendships_requester_in_pair check (requested_by in (user_low,user_high)),
  constraint friendships_pair_unique unique (user_low,user_high)
);
create index if not exists friendships_user_low_status_idx on public.friendships(user_low,status);
create index if not exists friendships_user_high_status_idx on public.friendships(user_high,status);
alter table public.friendships enable row level security;
revoke all on public.friendships from anon, authenticated;
grant select, insert, delete on public.friendships to authenticated;
grant update (status) on public.friendships to authenticated;

create policy "Users can view their own friendships" on public.friendships
for select to authenticated using ((select auth.uid()) in (user_low,user_high));
create policy "Registered users can send friend requests" on public.friendships
for insert to authenticated with check (
 requested_by = (select auth.uid())
 and (select auth.uid()) in (user_low,user_high)
 and exists (select 1 from public.players p where p.id=user_low and p.status in ('registered','active'))
 and exists (select 1 from public.players p where p.id=user_high and p.status in ('registered','active'))
);
create policy "Recipients can respond to friend requests" on public.friendships
for update to authenticated
using ((select auth.uid()) = case when requested_by=user_low then user_high else user_low end and status='pending')
with check ((select auth.uid()) = case when requested_by=user_low then user_high else user_low end and status in ('accepted','declined'));
create policy "Users can remove friendships or cancel requests" on public.friendships
for delete to authenticated using (
 (select auth.uid()) in (user_low,user_high)
 and (status='accepted' or (status='pending' and requested_by=(select auth.uid())) or (status='declined' and requested_by<>(select auth.uid())))
);

create table if not exists public.rivalries (
 id uuid primary key default gen_random_uuid(),
 user_low uuid not null references public.players(id) on delete cascade,
 user_high uuid not null references public.players(id) on delete cascade,
 created_by uuid not null references public.players(id) on delete cascade,
 created_at timestamptz not null default now(),
 constraint rivalries_distinct_users check (user_low < user_high),
 constraint rivalries_creator_in_pair check (created_by in (user_low,user_high)),
 constraint rivalries_pair_unique unique (user_low,user_high)
);
create index if not exists rivalries_user_low_idx on public.rivalries(user_low);
create index if not exists rivalries_user_high_idx on public.rivalries(user_high);
alter table public.rivalries enable row level security;
revoke all on public.rivalries from anon, authenticated;
grant select, insert, delete on public.rivalries to authenticated;
create policy "Rivals can view their rivalries" on public.rivalries
for select to authenticated using ((select auth.uid()) in (user_low,user_high));
create policy "Friends can create rivalries" on public.rivalries
for insert to authenticated with check (
 created_by=(select auth.uid())
 and (select auth.uid()) in (user_low,user_high)
 and exists (
  select 1 from public.friendships f
  where f.user_low=user_low and f.user_high=user_high and f.status='accepted'
 )
);
create policy "Rivals can end a rivalry" on public.rivalries
for delete to authenticated using ((select auth.uid()) in (user_low,user_high));

revoke select on public.players from anon, authenticated;
grant select (id, display_name, status, club_id, tournament_id, created_at) on public.players to anon, authenticated;
