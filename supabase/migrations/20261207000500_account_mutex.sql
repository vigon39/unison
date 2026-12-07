-- LAB execution confirmed by operator; behavioral tests pending.
BEGIN;
CREATE FUNCTION public.account_mutex_key(account_id uuid)
RETURNS bigint LANGUAGE sql IMMUTABLE STRICT SET search_path = ''
AS $$
 SELECT pg_catalog.hashtextextended('unison-account-mutex:' || account_id::text, 0);
$$;
CREATE FUNCTION public.lock_account_shared(account_id uuid)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
 IF account_id IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 IF current_setting('transaction_isolation') <> 'read committed' THEN
  RAISE EXCEPTION 'Unsupported transaction isolation';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock_shared(public.account_mutex_key(account_id));
 IF NOT public.is_account_active(account_id) THEN RAISE EXCEPTION 'Action unavailable'; END IF;
END;
$$;
CREATE FUNCTION public.lock_account_exclusive(account_id uuid)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
 IF account_id IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 IF current_setting('transaction_isolation') <> 'read committed' THEN
  RAISE EXCEPTION 'Unsupported transaction isolation';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(public.account_mutex_key(account_id));
 IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = account_id) THEN
  RAISE EXCEPTION 'Action unavailable';
 END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.account_mutex_key(uuid),
 public.lock_account_shared(uuid), public.lock_account_exclusive(uuid)
FROM PUBLIC, anon, authenticated, service_role;
NOTIFY pgrst, 'reload schema';
COMMIT;
