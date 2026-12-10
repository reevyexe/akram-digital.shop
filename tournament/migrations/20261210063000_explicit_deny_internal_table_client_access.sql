
-- Explicitly deny client-role access to internal operational tables.
-- Edge Functions use service_role, which bypasses RLS; anon/authenticated stay blocked.
DROP POLICY IF EXISTS "deny client access to admin audit log" ON public.admin_audit_log;
CREATE POLICY "deny client access to admin audit log" ON public.admin_audit_log
  AS RESTRICTIVE FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

DROP POLICY IF EXISTS "deny client access to function rate limits" ON public.function_rate_limits;
CREATE POLICY "deny client access to function rate limits" ON public.function_rate_limits
  AS RESTRICTIVE FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);

DROP POLICY IF EXISTS "deny client access to notification log" ON public.notification_log;
CREATE POLICY "deny client access to notification log" ON public.notification_log
  AS RESTRICTIVE FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);
