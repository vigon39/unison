-- LAB execution confirmed by operator; behavioral tests pending.
BEGIN;
CREATE FUNCTION public.guard_account_write()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    actor uuid := auth.uid();
BEGIN
    IF actor IS NOT NULL THEN
        PERFORM public.lock_account_shared(actor);
    END IF;
    RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.guard_account_write()
FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER account_mutex_profiles
BEFORE INSERT OR UPDATE OR DELETE ON public.profiles
FOR EACH STATEMENT EXECUTE FUNCTION public.guard_account_write();
CREATE TRIGGER account_mutex_music_dna
BEFORE INSERT OR UPDATE OR DELETE ON public.music_dna
FOR EACH STATEMENT EXECUTE FUNCTION public.guard_account_write();
CREATE TRIGGER account_mutex_favorite_artists
BEFORE INSERT OR UPDATE OR DELETE ON public.favorite_artists
FOR EACH STATEMENT EXECUTE FUNCTION public.guard_account_write();
NOTIFY pgrst, 'reload schema';
COMMIT;
