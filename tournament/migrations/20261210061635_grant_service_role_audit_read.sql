-- Admin overview reads audit history through the service-role Edge Function client.
-- Keep the table inaccessible to anon/authenticated; only service_role gets SELECT.
GRANT SELECT ON TABLE public.admin_audit_log TO service_role;
