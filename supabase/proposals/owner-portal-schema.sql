-- Reference copy of the owner portal schema; production migration is tracked under supabase/migrations/20261217001419_owner_portal_foundation.sql.
-- Keep this file synchronized with the migration for disposable CI security smoke tests.
-- Owner writes are server-side and require the existing tournament_admins.role='owner'.
create table if not exists public.owner_partners (
 id uuid primary key default gen_random_uuid(), slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,59}$'),
 name text not null check (char_length(name) between 2 and 100), description_en text not null default '', description_ar text not null default '',
 website_url text, logo_text text not null default '',
 status text not null default 'draft' check (status in ('draft','published','archived')), sort_order integer not null default 100,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.owner_partner_private (
 partner_id uuid primary key references public.owner_partners(id) on delete cascade,
 program_url text, referral_url text, commission_notes text not null default '',
 updated_at timestamptz not null default now()
);
create or replace function public.owner_save_partner(
 p_id uuid,p_slug text,p_name text,p_description_en text,p_description_ar text,p_website_url text,
 p_logo_text text,p_status text,p_sort_order integer,p_program_url text,p_referral_url text,p_commission_notes text
) returns public.owner_partners
language plpgsql security invoker set search_path=''
as $owner$
declare v_partner public.owner_partners;
begin
 if p_program_url is not null and p_program_url !~ '^https://' then raise exception 'Program URL must use HTTPS'; end if;
 if p_referral_url is not null and p_referral_url !~ '^https://' then raise exception 'Referral URL must use HTTPS'; end if;
 if p_id is null then
  insert into public.owner_partners(slug,name,description_en,description_ar,website_url,logo_text,status,sort_order,updated_at)
  values(p_slug,p_name,p_description_en,p_description_ar,p_website_url,p_logo_text,p_status,p_sort_order,now())
  returning * into v_partner;
 else
  update public.owner_partners set slug=p_slug,name=p_name,description_en=p_description_en,description_ar=p_description_ar,
   website_url=p_website_url,logo_text=p_logo_text,status=p_status,sort_order=p_sort_order,updated_at=now()
  where id=p_id returning * into v_partner;
  if not found then raise exception 'Partner record not found'; end if;
 end if;
 insert into public.owner_partner_private(partner_id,program_url,referral_url,commission_notes,updated_at)
 values(v_partner.id,p_program_url,p_referral_url,coalesce(p_commission_notes,''),now())
 on conflict(partner_id) do update set program_url=excluded.program_url,referral_url=excluded.referral_url,
  commission_notes=excluded.commission_notes,updated_at=now();
 return v_partner;
end;
$owner$;
revoke all on function public.owner_save_partner(uuid,text,text,text,text,text,text,text,integer,text,text,text) from public,anon,authenticated;
grant execute on function public.owner_save_partner(uuid,text,text,text,text,text,text,text,integer,text,text,text) to service_role;

create table if not exists public.owner_products (
 id uuid primary key default gen_random_uuid(), slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,59}$'),
 partner_id uuid references public.owner_partners(id) on delete set null,
 name_en text not null check (char_length(name_en) between 2 and 120), name_ar text not null default '',
 description_en text not null default '', description_ar text not null default '',
 availability_en text not null default '', availability_ar text not null default '',
 eligibility_en text not null default '', eligibility_ar text not null default '',
 pricing_notes_en text not null default '', pricing_notes_ar text not null default '',
 category text not null default 'digital' check (category ~ '^[a-z0-9_-]{2,40}$'),
 product_type text not null default 'partner' check (product_type in ('partner','referral')),
 provider_url text, affiliate_url text, icon text not null default 'globe', display_price numeric(12,2),
 currency text not null default 'USD' check (currency ~ '^[A-Z]{3}$'), disclosure_en text not null default '', disclosure_ar text not null default '',
 status text not null default 'draft' check (status in ('draft','published','archived')), featured boolean not null default false,
 sort_order integer not null default 100, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check (status <> 'published' or provider_url is not null or affiliate_url is not null)
);
create table if not exists public.owner_campaigns (
 id uuid primary key default gen_random_uuid(), title_en text not null check (char_length(title_en) between 2 and 160), title_ar text not null default '',
 body_en text not null default '', body_ar text not null default '', cta_label_en text not null default '', cta_label_ar text not null default '',
 cta_url text, placement text not null default 'discover' check (placement in ('hero','announcement','discover','shop')),
 status text not null default 'draft' check (status in ('draft','published','archived')), starts_at timestamptz, ends_at timestamptz,
 sort_order integer not null default 100, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check (ends_at is null or starts_at is null or ends_at > starts_at)
);
create table if not exists public.owner_content (
 id uuid primary key default gen_random_uuid(), slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,99}$'),
 content_type text not null check (content_type in ('journal','homepage')), title_en text not null check (char_length(title_en) between 2 and 180),
 title_ar text not null default '', excerpt_en text not null default '', excerpt_ar text not null default '', body_en text not null default '', body_ar text not null default '',
 cover_label text not null default '', seo_description text not null default '', status text not null default 'draft' check (status in ('draft','published','archived')),
 published_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.owner_member_benefits (
 id uuid primary key default gen_random_uuid(), title_en text not null check (char_length(title_en) between 2 and 140), title_ar text not null default '',
 description_en text not null default '', description_ar text not null default '',
 benefit_type text not null default 'information' check (benefit_type in ('information','discount','early_access','support','reward')),
 cta_url text, status text not null default 'draft' check (status in ('draft','published','archived')), sort_order integer not null default 100,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.owner_enquiries (
 id uuid primary key default gen_random_uuid(), name text not null check (char_length(btrim(name)) between 2 and 100),
 email text not null check (char_length(email) between 5 and 254 and email ~* '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'),
 subject text not null check (char_length(btrim(subject)) between 2 and 160), message text not null check (char_length(btrim(message)) between 5 and 5000),
 source_path text not null default '/', status text not null default 'open' check (status in ('open','in_review','resolved','closed')),
 internal_note text, submitted_at timestamptz not null default now(), updated_at timestamptz not null default now(), resolved_at timestamptz
);
create table if not exists public.owner_site_settings (
 setting_key text primary key check (setting_key in ('hero_title_en','hero_title_ar','hero_body_en','hero_body_ar','announcement_text_en','announcement_text_ar','maintenance_mode')),
 setting_value jsonb not null default 'null'::jsonb, is_public boolean not null default true, updated_at timestamptz not null default now()
);
create table if not exists public.owner_activity_log (
 id uuid primary key default gen_random_uuid(), actor_id uuid not null, action text not null check (char_length(action) between 2 and 80),
 entity_type text not null check (char_length(entity_type) between 2 and 60), entity_id text, details jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);
create table if not exists public.owner_security_events (
 id uuid primary key default gen_random_uuid(), actor_id uuid not null,
 event_type text not null check (event_type in ('owner_access_denied','owner_operation_error')),
 details jsonb not null default '{}'::jsonb, created_at timestamptz not null default now()
);
create table if not exists public.owner_enquiry_rate_limits (
 ip_hash text primary key check (ip_hash ~ '^[a-f0-9]{64}$'), window_started_at timestamptz not null default now(),
 attempts smallint not null default 1 check (attempts between 1 and 32767)
);
create or replace function public.consume_owner_enquiry_rate_limit(p_ip_hash text)
returns boolean language plpgsql security invoker set search_path=''
as $$
declare v_attempts smallint;
begin
 if p_ip_hash !~ '^[a-f0-9]{64}$' then return false; end if;
 delete from public.owner_enquiry_rate_limits where window_started_at < now() - interval '2 days';
 insert into public.owner_enquiry_rate_limits(ip_hash,window_started_at,attempts) values(p_ip_hash,now(),1)
 on conflict(ip_hash) do update set
  attempts=case when public.owner_enquiry_rate_limits.window_started_at < now()-interval '1 hour' then 1 else least(public.owner_enquiry_rate_limits.attempts::integer+1,32767)::smallint end,
  window_started_at=case when public.owner_enquiry_rate_limits.window_started_at < now()-interval '1 hour' then now() else public.owner_enquiry_rate_limits.window_started_at end
 returning attempts into v_attempts;
 return v_attempts <= 5;
end;
$$;
create index if not exists owner_products_public_sort_idx on public.owner_products(status,sort_order,created_at);
create index if not exists owner_partners_public_sort_idx on public.owner_partners(status,sort_order,name);
create index if not exists owner_campaigns_public_idx on public.owner_campaigns(status,placement,starts_at,ends_at);
create index if not exists owner_content_public_idx on public.owner_content(content_type,status,published_at desc);
create index if not exists owner_benefits_public_idx on public.owner_member_benefits(status,sort_order);
create index if not exists owner_enquiries_inbox_idx on public.owner_enquiries(status,submitted_at desc);
create index if not exists owner_activity_recent_idx on public.owner_activity_log(created_at desc);
create index if not exists owner_security_recent_idx on public.owner_security_events(created_at desc);
alter table public.owner_partners enable row level security;
alter table public.owner_products enable row level security;
alter table public.owner_partner_private enable row level security;
alter table public.owner_campaigns enable row level security;
alter table public.owner_content enable row level security;
alter table public.owner_member_benefits enable row level security;
alter table public.owner_enquiries enable row level security;
alter table public.owner_site_settings enable row level security;
alter table public.owner_activity_log enable row level security;
alter table public.owner_enquiry_rate_limits enable row level security;
alter table public.owner_security_events enable row level security;
drop policy if exists "Public reads published Reevyexe partners" on public.owner_partners;
create policy "Public reads published Reevyexe partners" on public.owner_partners for select to anon,authenticated using(status='published');
drop policy if exists "Public reads published Reevyexe products" on public.owner_products;
create policy "Public reads published Reevyexe products" on public.owner_products for select to anon,authenticated using(status='published');
drop policy if exists "Public reads active Reevyexe campaigns" on public.owner_campaigns;
create policy "Public reads active Reevyexe campaigns" on public.owner_campaigns for select to anon,authenticated using(status='published' and (starts_at is null or starts_at<=now()) and (ends_at is null or ends_at>now()));
drop policy if exists "Public reads published Reevyexe content" on public.owner_content;
create policy "Public reads published Reevyexe content" on public.owner_content for select to anon,authenticated using(status='published' and published_at is not null and published_at<=now());
drop policy if exists "Public reads published Reevyexe benefits" on public.owner_member_benefits;
create policy "Public reads published Reevyexe benefits" on public.owner_member_benefits for select to anon,authenticated using(status='published');
drop policy if exists "Public reads public Reevyexe settings" on public.owner_site_settings;
create policy "Public reads public Reevyexe settings" on public.owner_site_settings for select to anon,authenticated using(is_public=true);
revoke all on public.owner_enquiries,public.owner_activity_log,public.owner_enquiry_rate_limits,public.owner_security_events,public.owner_partner_private from anon,authenticated;
grant select on public.owner_partners,public.owner_products,public.owner_campaigns,public.owner_content,public.owner_member_benefits,public.owner_site_settings to anon,authenticated;
grant all on public.owner_partners,public.owner_products,public.owner_campaigns,public.owner_content,public.owner_member_benefits,public.owner_enquiries,public.owner_site_settings,public.owner_activity_log,public.owner_enquiry_rate_limits,public.owner_security_events,public.owner_partner_private to service_role;
revoke all on function public.consume_owner_enquiry_rate_limit(text) from public,anon,authenticated;
grant execute on function public.consume_owner_enquiry_rate_limit(text) to service_role;
insert into public.owner_partners(slug,name,description_en,description_ar,website_url,logo_text,status,sort_order) values
('surfshark','Surfshark','Privacy and security services. Provider terms and eligibility apply.','خدمات الخصوصية والأمان. تطبق شروط المزود والأهلية.','https://surfshark.com','SURFSHARK','published',10),
('adguard','AdGuard','Ad blocking, VPN and DNS services. Provider terms apply.','خدمات حجب الإعلانات وVPN وDNS. تطبق شروط المزود.','https://adguard.com','ADGUARD','published',20),
('redotpay-referral','RedotPay referral','Referral listing only; not an approved affiliate partnership.','رابط إحالة فقط، وليس شراكة تسويق بالعمولة معتمدة.','https://www.redotpay.com','REDOTPAY','draft',90)
on conflict(slug) do nothing;

insert into public.owner_partner_private(partner_id,program_url,referral_url,commission_notes)
select p.id,v.program_url,v.referral_url,v.commission_notes
from (values
('surfshark',null::text,'https://get.surfshark.net/aff_c?offer_id=2065&aff_id=51782',''),
('adguard',null::text,'https://adguard.com?aid=138885',''),
('redotpay-referral',null::text,'https://url.hk/i/en/sm045','Referral link only; no approved affiliate partnership recorded.')
) as v(slug,program_url,referral_url,commission_notes)
join public.owner_partners p on p.slug=v.slug
on conflict(partner_id) do nothing;
insert into public.owner_products(slug,partner_id,name_en,name_ar,description_en,description_ar,category,product_type,provider_url,affiliate_url,icon,disclosure_en,disclosure_ar,status,featured,sort_order)
select v.slug,p.id,v.name_en,v.name_ar,v.description_en,v.description_ar,v.category,v.product_type,v.provider_url,v.affiliate_url,v.icon,v.disclosure_en,v.disclosure_ar,v.status,v.featured,v.sort_order
from (values
('vpn','surfshark','Surfshark VPN','Surfshark VPN','VPN protection for safer browsing, private connections and travel.','حماية VPN لتصفح أكثر أمانًا واتصالات أكثر خصوصية أثناء السفر والاستخدام اليومي.','security','partner','https://surfshark.com','https://get.surfshark.net/aff_c?offer_id=2065&aff_id=51782','shield','Affiliate link. Provider terms and availability apply.','رابط تسويق بالعمولة. تطبق شروط المزود والتوفر.','published',true,10),
('adblock','adguard','AdGuard Ad Blocker','AdGuard لحجب الإعلانات','Block ads and trackers for a cleaner browsing experience.','حجب الإعلانات وأدوات التتبع لتجربة تصفح أنظف.','security','partner','https://adguard.com','https://adguard.com?aid=138885','shield','Affiliate link. Provider terms and availability apply.','رابط تسويق بالعمولة. تطبق شروط المزود والتوفر.','published',true,20),
('advpn','adguard','AdGuard VPN','AdGuard VPN','A VPN service designed to help protect your privacy while browsing.','خدمة VPN للمساعدة في حماية خصوصيتك أثناء التصفح.','security','partner','https://adguard-vpn.com','https://adguard-vpn.com?aid=138885','shield','Affiliate link. Provider terms and availability apply.','رابط تسويق بالعمولة. تطبق شروط المزود والتوفر.','published',false,30),
('dns','adguard','AdGuard DNS','AdGuard DNS','DNS protection with options to block unwanted domains.','حماية DNS مع خيارات لحجب النطاقات غير المرغوبة.','security','partner','https://adguard-dns.io','https://adguard-dns.io?aid=138885','globe','Affiliate link. Provider terms and availability apply.','رابط تسويق بالعمولة. تطبق شروط المزود والتوفر.','published',false,40),
('redotpay-referral','redotpay-referral','RedotPay referral','إحالة RedotPay','Explore the provider referral. Eligibility, card issuance and fees are determined by RedotPay.','اكتشف رابط الإحالة. تحدد RedotPay الأهلية وإصدار البطاقة والرسوم.','payments','referral','https://www.redotpay.com','https://url.hk/i/en/sm045','wallet','Referral link, not an official partnership. Provider terms apply.','رابط إحالة وليس شراكة رسمية. تطبق شروط المزود.','draft',false,90)
) as v(slug,partner_slug,name_en,name_ar,description_en,description_ar,category,product_type,provider_url,affiliate_url,icon,disclosure_en,disclosure_ar,status,featured,sort_order)
join public.owner_partners p on p.slug=v.partner_slug on conflict(slug) do nothing;
