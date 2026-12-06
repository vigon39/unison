-- LAB first. Operator reported successful execution on 2026-12-06.
-- Foundation only: not yet connected to existing RLS, RPC or Storage operations.
BEGIN;
CREATE TABLE public.account_deletion_locks (
    user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    locked_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.account_deletion_locks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.account_deletion_locks FROM PUBLIC, anon, authenticated, service_role;
CREATE FUNCTION public.is_account_active(account_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT account_id IS NOT NULL
        AND EXISTS (SELECT 1 FROM auth.users WHERE id = account_id)
        AND NOT EXISTS (SELECT 1 FROM public.account_deletion_locks WHERE user_id = account_id);
$$;
REVOKE ALL ON FUNCTION public.is_account_active(uuid) FROM PUBLIC, anon, authenticated, service_role;
CREATE FUNCTION public.current_account_active()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
    SELECT public.is_account_active(auth.uid());
$$;
REVOKE ALL ON FUNCTION public.current_account_active() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.current_account_active() TO authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
