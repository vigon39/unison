-- LAB first. Applied successfully by operator on 2026-12-06.
BEGIN;
CREATE TABLE public.identity_attempts (
    user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    attempted_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX identity_attempts_user_idx ON public.identity_attempts(user_id, attempted_at);
CREATE INDEX identity_attempts_time_idx ON public.identity_attempts(attempted_at);
ALTER TABLE public.identity_attempts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.identity_attempts FROM PUBLIC, anon, authenticated, service_role;
CREATE FUNCTION public.reserve_identity_attempt(account_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE attempt_time timestamptz;
BEGIN
    IF account_id IS NULL THEN RETURN false; END IF;
    PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('identity-lock:' || account_id::text, 0));
    IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = account_id) THEN RETURN false; END IF;
    attempt_time := clock_timestamp();
    DELETE FROM public.identity_attempts WHERE user_id = account_id AND attempted_at <= attempt_time - interval '15 minutes';
    IF (SELECT COUNT(*) FROM public.identity_attempts WHERE user_id = account_id) >= 5 THEN RETURN false; END IF;
    INSERT INTO public.identity_attempts(user_id, attempted_at) VALUES(account_id, attempt_time);
    RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION public.reserve_identity_attempt(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reserve_identity_attempt(uuid) TO service_role;
NOTIFY pgrst, 'reload schema';
COMMIT;
