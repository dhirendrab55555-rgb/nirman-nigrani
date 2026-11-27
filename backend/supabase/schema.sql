-- Rajasthan Nirman Nigrani -- Supabase (Postgres) schema, spec Section 7.
-- Apply with:  supabase db push   (or paste into the Supabase SQL editor)
-- Every work and contractor row carries source_url (NOT NULL). No data is seeded here.

create extension if not exists pg_trgm;

-- ------------------------------------------------------------------ places (LGD)
create table if not exists district (
  id          bigserial primary key,
  lgd_code    text unique not null,
  name_en     text not null,
  name_hi     text,
  source_url  text not null default 'https://lgdirectory.gov.in/'
);

create table if not exists subdistrict (
  id          bigserial primary key,
  district_id bigint not null references district(id) on delete cascade,
  lgd_code    text unique not null,
  name_en     text not null,
  name_hi     text,
  type        text check (type in ('tehsil','block','subdivision')) default 'tehsil'
);

create table if not exists place (
  id             bigserial primary key,
  subdistrict_id bigint references subdistrict(id) on delete cascade,
  lgd_code       text unique not null,
  name_en        text not null,
  name_hi        text,
  type           text check (type in ('town','gp','village','ward','other')) default 'village'
);
create index if not exists place_name_trgm on place using gin (name_en gin_trgm_ops);

create table if not exists division (
  id          bigserial primary key,
  name        text unique not null,            -- e.g. 'EE PWD DN. KATHUMAR'
  circle      text,
  zone        text,
  district_id bigint references district(id)
);

-- ------------------------------------------------------------------ contractors
create table if not exists contractor (
  id               text primary key,             -- 'c_' + sha1(normalised_name)[:16]
  normalised_name  text unique not null,
  display_name     text not null,
  registration_no  text,
  class            text,
  district_id      bigint references district(id),
  debarred         boolean not null default false,
  debar_source_url text,
  source_url       text not null,
  updated_at       timestamptz not null default now()
);
-- NOTE (spec 10): no proprietor phone numbers or home addresses are ever stored.

-- ------------------------------------------------------------------ works
create table if not exists work (
  id                  text primary key,          -- 'w_' + sha1(tender_id or source|title|ref)[:16]
  source              text not null check (source in ('eproc','shpp','sppp','jansoochna','pwd_pdf','manual_saved_page')),
  source_url          text not null,
  extra_source_urls   text[] not null default '{}',
  tender_id           text,
  nit_ref             text,
  title               text not null,
  description         text,
  department          text default 'PWD',
  division_id         bigint references division(id),
  org_chain           text,
  place_id            bigint references place(id),
  place_confidence    real check (place_confidence between 0 and 1),
  category            text check (category in ('road','building','school','hospital','electrical','other')),
  estimated_value     numeric(16,2),
  awarded_value       numeric(16,2),
  revised_value       numeric(16,2),
  nit_date            date,
  bid_open_date       date,
  award_date          date,
  stipulated_end_date date,
  actual_end_date     date,
  status              text check (status in ('Tendered','Awarded','In progress','Completed','Cancelled','Re-tendered')),
  contractor_id       text references contractor(id),
  num_bids            int,
  last_seen_at        timestamptz,
  created_at          timestamptz not null default now()
);
create index if not exists work_place_idx on work(place_id);
create index if not exists work_division_idx on work(division_id);
create index if not exists work_contractor_idx on work(contractor_id);
create index if not exists work_tender_idx on work(tender_id);
create index if not exists work_title_trgm on work using gin (title gin_trgm_ops);

-- ------------------------------------------------------------------ flags (recomputed every refresh)
create table if not exists flag (
  id            text primary key,
  work_id       text references work(id) on delete cascade,
  contractor_id text references contractor(id) on delete cascade,
  code          text not null check (code in ('DELAYED','RETENDER_RISK_COST','REPEAT_CONTRACTOR','SINGLE_BID',
                                              'COST_ESCALATION','DEBARRED_CONTRACTOR','SPLIT_WORK','NO_DATA')),
  severity      text not null check (severity in ('low','medium','high')),
  reason_en     text not null check (reason_en like '%This is an indicator, not proof of wrongdoing.%'),
  reason_hi     text not null,
  computed_at   timestamptz not null default now()
);
create index if not exists flag_work_idx on flag(work_id);

-- ------------------------------------------------------------------ citizen reports (P6)
create table if not exists citizen_report (
  id          uuid primary key default gen_random_uuid(),
  work_id     text not null references work(id) on delete cascade,
  photo_url   text,
  lat         double precision,
  lng         double precision,
  taken_at    timestamptz,
  comment     text check (char_length(comment) <= 500),
  category    text check (category in ('poor_quality','work_stopped','not_started','other')),
  status      text not null default 'pending' check (status in ('pending','approved','rejected')),
  consent     boolean not null default false,
  device_hash text,                                   -- for the user's own deletion requests (DPDP Act)
  created_at  timestamptz not null default now()
);

-- rti_draft is LOCAL ONLY by default (kept in Hive on the device). Optional opt-in backup table:
create table if not exists rti_draft_backup (
  id          uuid primary key default gen_random_uuid(),
  owner_uid   uuid,                                   -- auth.uid() of an opted-in user
  work_id     text references work(id),
  language    text check (language in ('hi','en')),
  questions   int[],
  text        text,
  status      text check (status in ('Drafted','Filed','Reply received','First appeal','Second appeal')),
  filed_on    date,
  reply_due   date,
  appeal_due  date,
  updated_at  timestamptz not null default now()
);

-- ------------------------------------------------------------------ pipeline + AI audit
create table if not exists source_log (
  id            bigserial primary key,
  url           text not null,
  fetched_at    timestamptz not null default now(),
  http_status   int,
  records_found int not null default 0,
  notes         text
);

create table if not exists ai_audit_log (              -- spec 8.3: log prompt, input hash and output
  id          bigserial primary key,
  function    text not null,
  model       text not null,
  prompt      text not null,
  input_hash  text not null,
  output      text,
  created_at  timestamptz not null default now()
);

create table if not exists refresh_meta (
  key   text primary key,
  value text,
  updated_at timestamptz not null default now()
);

-- ------------------------------------------------------------------ convenience views
create or replace view contractor_stats with (security_invoker = on) as
select c.id, c.display_name, c.class, c.debarred,
       count(w.id)                                                  as works_count,
       coalesce(sum(coalesce(w.awarded_value, w.estimated_value)),0) as total_value,
       count(*) filter (where w.actual_end_date is not null and w.actual_end_date <= w.stipulated_end_date) as on_time,
       count(*) filter (where (w.actual_end_date > w.stipulated_end_date)
                           or (w.actual_end_date is null and w.stipulated_end_date < current_date
                               and w.status not in ('Completed','Cancelled'))) as delayed,
       count(*) filter (where w.status = 'Cancelled')               as cancelled,
       count(*) filter (where w.title ilike '%risk and cost%' or w.title ilike '%remaining work%') as risk_cost_retenders
from contractor c left join work w on w.contractor_id = c.id
group by c.id;

create or replace view place_counts with (security_invoker = on) as
select p.id as place_id, count(w.id) as works,
       count(distinct f.work_id) as flagged,
       count(distinct f.work_id) filter (where f.code = 'DELAYED') as delayed
from place p left join work w on w.place_id = p.id left join flag f on f.work_id = w.id
group by p.id;

-- ------------------------------------------------------------------ Row Level Security
alter table district enable row level security;
alter table subdistrict enable row level security;
alter table place enable row level security;
alter table division enable row level security;
alter table contractor enable row level security;
alter table work enable row level security;
alter table flag enable row level security;
alter table citizen_report enable row level security;
alter table rti_draft_backup enable row level security;
alter table source_log enable row level security;
alter table ai_audit_log enable row level security;
alter table refresh_meta enable row level security;

-- Public (anon) read of public-source data. Writes only via service role (pipeline / functions).
do $$ declare t text; begin
  foreach t in array array['district','subdistrict','place','division','contractor','work','flag','refresh_meta'] loop
    execute format('drop policy if exists public_read on %I', t);
    execute format('create policy public_read on %I for select to anon, authenticated using (true)', t);
  end loop;
end $$;

-- Citizen reports: anyone may submit (pending, with consent); only approved ones are readable.
drop policy if exists report_insert on citizen_report;
create policy report_insert on citizen_report for insert to anon, authenticated
  with check (status = 'pending' and consent = true);
drop policy if exists report_read on citizen_report;
create policy report_read on citizen_report for select to anon, authenticated using (status = 'approved');

-- RTI backup: only the opted-in owner sees their rows.
drop policy if exists rti_owner on rti_draft_backup;
create policy rti_owner on rti_draft_backup for all to authenticated
  using (owner_uid = auth.uid()) with check (owner_uid = auth.uid());

-- ------------------------------------------------------------------ app-facing views (read by the Flutter app)
create or replace view work_public with (security_invoker = on) as
select w.*,
       p.name_en  as place_name,
       p.name_hi  as place_name_hi,
       p.subdistrict_id,
       coalesce(s.district_id, dv.district_id) as district_id,
       dv.name    as division_name,
       c.display_name as contractor_name
from work w
left join place p        on p.id = w.place_id
left join subdistrict s  on s.id = p.subdistrict_id
left join division dv    on dv.id = w.division_id
left join contractor c   on c.id = w.contractor_id;

create or replace view flag_public with (security_invoker = on) as
select f.*, wp.district_id from flag f join work_public wp on wp.id = f.work_id;

-- ------------------------------------------------------------------ explicit grants
-- Newer Supabase projects do not auto-grant table privileges to anon/authenticated.
-- Least privilege: RLS policies above decide rows; these grants decide verbs.
revoke all on all tables in schema public from anon, authenticated;
grant usage on schema public to anon, authenticated;
grant select on district, subdistrict, place, division, contractor, work, flag, refresh_meta,
  work_public, flag_public, contractor_stats, place_counts to anon, authenticated;
grant select, insert on citizen_report to anon, authenticated;
grant select, insert, update, delete on rti_draft_backup to authenticated;
