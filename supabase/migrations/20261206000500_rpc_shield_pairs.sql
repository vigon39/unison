-- LAB first. Operator reported successful execution; behavioral tests pending.
BEGIN;
CREATE OR REPLACE FUNCTION public.friend_pair_allowed(a uuid, b uuid)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path = ''
AS $$
 SELECT a IS NOT NULL AND b IS NOT NULL AND a <> b
 AND public.is_account_active(a)
 AND public.is_account_active(b)
 AND EXISTS (SELECT 1 FROM public.profiles WHERE id = a AND is_discoverable = true)
 AND EXISTS (SELECT 1 FROM public.profiles WHERE id = b AND is_discoverable = true)
 AND NOT EXISTS (SELECT 1 FROM public.user_blocks
 WHERE (user_id = a AND blocked_user_id = b) OR (user_id = b AND blocked_user_id = a));
$$;
CREATE OR REPLACE FUNCTION public.chat_pair_unblocked(a uuid, b uuid)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path = ''
AS $$
 SELECT a IS NOT NULL AND b IS NOT NULL AND a <> b
 AND public.is_account_active(a)
 AND public.is_account_active(b)
 AND NOT EXISTS (SELECT 1 FROM public.user_blocks
 WHERE (user_id = a AND blocked_user_id = b) OR (user_id = b AND blocked_user_id = a));
$$;
REVOKE ALL ON FUNCTION public.friend_pair_allowed(uuid, uuid), public.chat_pair_unblocked(uuid, uuid)
 FROM PUBLIC, anon, authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
