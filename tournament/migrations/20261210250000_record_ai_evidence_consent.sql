-- Record the player's affirmative consent for the specific evidence submission.
alter table public.match_reports
  add column ai_processing_consent_at timestamptz,
  add column ai_processing_consent_version text;

alter table public.match_reports
  add constraint match_reports_ai_consent_pair_check
  check (
    (ai_processing_consent_at is null and ai_processing_consent_version is null)
    or
    (ai_processing_consent_at is not null and ai_processing_consent_version is not null and ai_processing_consent_version = '2026-12-10-v1')
  );

grant insert (ai_processing_consent_at, ai_processing_consent_version)
  on public.match_reports to authenticated;

-- Existing permissive participant policy still controls who may submit.
-- This restrictive policy additionally requires explicit consent on every
-- newly submitted report, including submissions made outside the website UI.
create policy match_report_ai_consent_required
  on public.match_reports as restrictive
  for insert to authenticated
  with check (
    ai_processing_consent_at is not null
    and ai_processing_consent_version = '2026-12-10-v1'
  );
