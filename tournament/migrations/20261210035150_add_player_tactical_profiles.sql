-- Add a public, per-player tactical identity without changing existing profile details.
create table if not exists public.player_tactical_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  formation text not null default '4-1-2-3',
  positions jsonb not null default '[
    {"role":"GK","x":50,"y":91},
    {"role":"LB","x":17,"y":75},
    {"role":"CB","x":39,"y":78},
    {"role":"CB","x":61,"y":78},
    {"role":"RB","x":83,"y":75},
    {"role":"DMF","x":50,"y":60},
    {"role":"CMF","x":36,"y":47},
    {"role":"AMF","x":64,"y":44},
    {"role":"LWF","x":18,"y":24},
    {"role":"CF","x":50,"y":17},
    {"role":"RWF","x":82,"y":24}
  ]'::jsonb,
  tactics jsonb not null default '{
    "attacking_style":"Possession Game",
    "build_up":"Short Pass",
    "attacking_area":"Wide",
    "defensive_style":"Frontline Pressure",
    "pressing":"Aggressive",
    "defensive_line":50,
    "compactness":60,
    "support_range":45,
    "attacking_support":"Balanced"
  }'::jsonb,
  updated_at timestamptz not null default now(),
  constraint player_tactical_profiles_formation_check check (formation in ('4-1-2-3','4-2-1-3','4-2-3-1','4-3-3','4-4-2','3-4-3','3-5-2','5-3-2'))
);

alter table public.player_tactical_profiles enable row level security;

drop policy if exists "Public can read player tactical profiles" on public.player_tactical_profiles;
create policy "Public can read player tactical profiles"
  on public.player_tactical_profiles for select using (true);

drop policy if exists "Players can insert own tactical profile" on public.player_tactical_profiles;
create policy "Players can insert own tactical profile"
  on public.player_tactical_profiles for insert with check ((select auth.uid()) = user_id);

drop policy if exists "Players can update own tactical profile" on public.player_tactical_profiles;
create policy "Players can update own tactical profile"
  on public.player_tactical_profiles for update
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

grant select, insert, update on public.player_tactical_profiles to authenticated;
grant select on public.player_tactical_profiles to anon;
