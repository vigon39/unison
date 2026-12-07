-- LAB execution confirmed by operator; tests pending.
BEGIN;
CREATE OR REPLACE FUNCTION public.get_music_friends() returns table(user_id uuid,display_name text,relationship text,requested_at timestamptz,friends_since timestamptz)
language sql stable security definer set search_path='' as $$
 select p.id,p.display_name,case when f.status='accepted' then 'friend' when f.sender_id=auth.uid() then 'outgoing' else 'incoming' end,f.created_at,f.accepted_at
 from public.music_friends f join public.profiles p on p.id=case when f.sender_id=auth.uid() then f.receiver_id else f.sender_id end
 where auth.uid() is not null and (f.sender_id=auth.uid() or f.receiver_id=auth.uid())
 AND public.is_account_active(auth.uid())
 AND public.is_account_active(p.id)
 AND NOT EXISTS(SELECT 1 FROM public.user_blocks b where (b.user_id=auth.uid() and b.blocked_user_id=p.id) or (b.user_id=p.id and b.blocked_user_id=auth.uid()))
 order by f.created_at desc;
$$;

CREATE OR REPLACE FUNCTION public.get_music_waves() returns table(user_id uuid,display_name text,is_mutual boolean,sent_at timestamptz)
language sql stable security definer set search_path='' as $$
 select p.id,p.display_name,exists(select 1 from public.music_waves reverse_wave where reverse_wave.sender_id=p.id and reverse_wave.receiver_id=auth.uid()),w.created_at
 from public.music_waves w join public.profiles p on p.id=w.receiver_id join public.profiles me on me.id=w.sender_id
 where auth.uid() is not null and w.sender_id=auth.uid() and p.is_discoverable=true and me.is_discoverable=true
 AND public.is_account_active(auth.uid())
 AND public.is_account_active(p.id)
 AND NOT EXISTS(SELECT 1 FROM public.user_blocks b where (b.user_id=auth.uid() and b.blocked_user_id=p.id) or (b.user_id=p.id and b.blocked_user_id=auth.uid()))
 order by w.created_at desc;
$$;

CREATE OR REPLACE FUNCTION public.get_music_greetings()
RETURNS TABLE(greeting_id uuid,user_id uuid,display_name text,direction text,sent_at timestamptz,is_seen boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT g.id,p.id,p.display_name,
 CASE WHEN g.sender_id=auth.uid() THEN 'outgoing' ELSE 'incoming' END,
 g.created_at,
 CASE WHEN g.receiver_id=auth.uid() THEN g.seen_at IS NOT NULL ELSE NULL::boolean END
 FROM public.music_greetings g
 JOIN public.profiles p ON p.id=CASE WHEN g.sender_id=auth.uid() THEN g.receiver_id ELSE g.sender_id END
 JOIN public.profiles me ON me.id=auth.uid()
 WHERE (g.sender_id=auth.uid() OR g.receiver_id=auth.uid())
 AND g.withdrawn_at IS NULL AND p.is_discoverable AND me.is_discoverable
 AND public.is_account_active(auth.uid())
 AND public.is_account_active(p.id)
 AND NOT EXISTS(SELECT 1 FROM public.user_blocks b WHERE
 (b.user_id=auth.uid() AND b.blocked_user_id=p.id) OR
 (b.user_id=p.id AND b.blocked_user_id=auth.uid()))
 ORDER BY g.created_at DESC;
$$;
REVOKE ALL ON FUNCTION public.get_music_friends(),public.get_music_waves(),public.get_music_greetings() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_music_friends(),public.get_music_waves(),public.get_music_greetings() TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
