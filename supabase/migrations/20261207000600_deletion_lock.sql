-- LAB execution confirmed by operator; behavioral tests pending.
BEGIN;
CREATE FUNCTION public.begin_account_lock(account_id uuid)
RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
    PERFORM public.lock_account_exclusive(account_id);
    INSERT INTO public.account_deletion_locks(user_id)
    VALUES (account_id)
    ON CONFLICT (user_id) DO NOTHING;
    RETURN NOT public.is_account_active(account_id);
END;
$$;
CREATE FUNCTION public.release_account_lock(account_id uuid)
RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
    PERFORM public.lock_account_exclusive(account_id);
    DELETE FROM public.account_deletion_locks
    WHERE user_id = account_id;
    RETURN public.is_account_active(account_id);
END;
$$;
REVOKE ALL ON FUNCTION public.begin_account_lock(uuid),
    public.release_account_lock(uuid)
FROM PUBLIC, anon, authenticated, service_role;
NOTIFY pgrst, 'reload schema';
COMMIT;
