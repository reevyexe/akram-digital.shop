-- Remove stale rate-limit bookkeeping during normal RPC use.
-- The live caller uses a 600-second window; 24 hours leaves a wide safety margin.
CREATE OR REPLACE FUNCTION public.consume_function_rate_limit(
  p_user_id uuid,
  p_action text,
  p_max_requests integer,
  p_window_seconds integer
)
RETURNS boolean
LANGUAGE plpgsql
SET search_path TO 'public'
AS $function$
DECLARE
  resulting_count integer;
BEGIN
  DELETE FROM public.function_rate_limits
  WHERE window_started_at < now() - interval '24 hours';

  INSERT INTO public.function_rate_limits (user_id, action, window_started_at, request_count)
  VALUES (p_user_id, p_action, now(), 1)
  ON CONFLICT (user_id, action) DO UPDATE
  SET window_started_at = CASE
        WHEN now() - function_rate_limits.window_started_at >= make_interval(secs => p_window_seconds)
        THEN now() ELSE function_rate_limits.window_started_at END,
      request_count = CASE
        WHEN now() - function_rate_limits.window_started_at >= make_interval(secs => p_window_seconds)
        THEN 1 ELSE function_rate_limits.request_count + 1 END
  RETURNING request_count INTO resulting_count;

  RETURN resulting_count <= p_max_requests;
END;
$function$;
