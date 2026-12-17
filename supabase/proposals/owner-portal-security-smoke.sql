\set ON_ERROR_STOP on

-- Public readers must only see published rows and must not access owner-only data.
SET ROLE anon;
DO $owner_smoke$
BEGIN
  IF EXISTS (SELECT 1 FROM public.owner_partners WHERE status <> 'published') THEN
    RAISE EXCEPTION 'Anonymous role can read unpublished partners';
  END IF;
  IF EXISTS (SELECT 1 FROM public.owner_products WHERE status <> 'published') THEN
    RAISE EXCEPTION 'Anonymous role can read unpublished products';
  END IF;
  BEGIN
    PERFORM 1 FROM public.owner_partner_private;
    RAISE EXCEPTION 'Anonymous role can read private partner notes';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM 1 FROM public.owner_enquiries;
    RAISE EXCEPTION 'Anonymous role can read the enquiry inbox';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM 1 FROM public.owner_activity_log;
    RAISE EXCEPTION 'Anonymous role can read owner activity';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM 1 FROM public.owner_security_events;
    RAISE EXCEPTION 'Anonymous role can read security events';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.consume_owner_enquiry_rate_limit(repeat('a',64));
    RAISE EXCEPTION 'Anonymous role can call the private rate-limit function';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.owner_save_partner(NULL,'anon-test','Anonymous test','','',NULL,'','draft',999,NULL,NULL,'');
    RAISE EXCEPTION 'Anonymous role can call the owner partner save function';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$owner_smoke$;

-- Anonymous clients cannot write directly to the private inbox; only the validated Edge Function uses service_role.
DO $owner_insert_smoke$
BEGIN
  BEGIN
    INSERT INTO public.owner_enquiries(name,email,subject,message,source_path)
    VALUES('Anonymous Test','anon@example.com','Direct insert test','This direct insert must be denied.','/ci-smoke');
    RAISE EXCEPTION 'Anonymous role can write directly to the enquiry inbox';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$owner_insert_smoke$;

RESET ROLE;
SET ROLE service_role;

-- The server-side Edge Function role can write the enquiry and update protected tables.
INSERT INTO public.owner_enquiries(name,email,subject,message,source_path)
VALUES('Smoke Test','smoke@example.com','Schema smoke test','A test enquiry for the disposable CI database.','/ci-smoke');
SELECT public.consume_owner_enquiry_rate_limit(repeat('b',64));
SELECT public.owner_save_partner(
 NULL,'schema-smoke-partner','Schema Smoke Partner','Public description','وصف عام',
 'https://example.com','SMOKE','draft',999,
 'https://example.com/program','https://example.com/referral','private smoke note'
);

DO $owner_service_smoke$
DECLARE v_note text;
BEGIN
  SELECT commission_notes INTO v_note
  FROM public.owner_partner_private pp
  JOIN public.owner_partners p ON p.id=pp.partner_id
  WHERE p.slug='schema-smoke-partner';
  IF v_note <> 'private smoke note' THEN
    RAISE EXCEPTION 'Private partner note was not saved atomically';
  END IF;
END;
$owner_service_smoke$;

RESET ROLE;
SET ROLE anon;
DO $owner_public_smoke$
BEGIN
  IF EXISTS (SELECT 1 FROM public.owner_partners WHERE slug='schema-smoke-partner') THEN
    RAISE EXCEPTION 'Anonymous role can read a draft partner';
  END IF;
  IF EXISTS (SELECT 1 FROM public.owner_products WHERE slug='redotpay-referral') THEN
    RAISE EXCEPTION 'Anonymous role can read the draft RedotPay referral';
  END IF;
END;
$owner_public_smoke$;
RESET ROLE;
