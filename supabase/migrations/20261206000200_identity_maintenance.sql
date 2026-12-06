-- LAB first. Requires pg_cron already enabled and scheduler role with necessary privileges.
-- Operator screenshot confirmed schedule returned job ID 2 on 2026-12-06.
-- Actual scheduled execution remains to be verified.
BEGIN;
CREATE FUNCTION public.cleanup_identity_attempts()
RETURNS void
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
    DELETE FROM public.identity_attempts
    WHERE attempted_at <= clock_timestamp() - interval '15 minutes';
$$;
REVOKE ALL ON FUNCTION public.cleanup_identity_attempts()
    FROM PUBLIC, anon, authenticated, service_role;
SELECT cron.schedule(
    'unison-identity-maintenance',
    '5 3 * * *',
    'SELECT public.cleanup_identity_attempts();'
);
COMMIT;
