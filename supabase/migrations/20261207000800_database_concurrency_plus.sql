-- LAB execution confirmed by operator; behavioral tests pending.
BEGIN;
CREATE TRIGGER account_mutex_hidden_profiles
BEFORE INSERT OR UPDATE OR DELETE ON public.hidden_profiles
FOR EACH STATEMENT EXECUTE FUNCTION public.guard_account_write();
CREATE TRIGGER account_mutex_user_blocks
BEFORE INSERT OR UPDATE OR DELETE ON public.user_blocks
FOR EACH STATEMENT EXECUTE FUNCTION public.guard_account_write();
CREATE TRIGGER account_mutex_user_reports
BEFORE INSERT OR UPDATE OR DELETE ON public.user_reports
FOR EACH STATEMENT EXECUTE FUNCTION public.guard_account_write();
NOTIFY pgrst, 'reload schema';
COMMIT;
