-- LAB application confirmed by operator; behavioral tests pending.
BEGIN;
CREATE OR REPLACE function public.decline_friend_request(target_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 IF NOT public.is_account_active(auth.uid()) THEN raise exception 'Action unavailable'; end if;
 perform public.lock_friend_pair(auth.uid(),target_id);
 delete from public.music_friends where sender_id=target_id and receiver_id=auth.uid() and status='pending';
end; $$;

CREATE OR REPLACE function public.cancel_friend_request(target_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 IF NOT public.is_account_active(auth.uid()) THEN raise exception 'Action unavailable'; end if;
 perform public.lock_friend_pair(auth.uid(),target_id);
 delete from public.music_friends where sender_id=auth.uid() and receiver_id=target_id and status='pending';
end; $$;

CREATE OR REPLACE function public.remove_music_friend(target_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 IF NOT public.is_account_active(auth.uid()) THEN raise exception 'Action unavailable'; end if;
 perform public.lock_friend_pair(auth.uid(),target_id);
 delete from public.music_friends where status='accepted' and ((sender_id=auth.uid() and receiver_id=target_id) or (receiver_id=auth.uid() and sender_id=target_id));
end; $$;

CREATE OR REPLACE FUNCTION public.hide_music_message(target_message_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid(); peer uuid;
BEGIN
 IF NOT public.is_account_active(me) THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 SELECT CASE WHEN sender_id=me THEN receiver_id ELSE sender_id END INTO peer
 FROM public.music_messages WHERE id=target_message_id AND (sender_id=me OR receiver_id=me);
 IF peer IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,peer);
 UPDATE public.music_messages SET hidden_by_sender=hidden_by_sender OR sender_id=me,
 hidden_by_receiver=hidden_by_receiver OR receiver_id=me
 WHERE id=target_message_id AND (sender_id=me OR receiver_id=me);
END; $$;

CREATE OR REPLACE FUNCTION public.delete_music_message(target_message_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid(); peer uuid;
BEGIN
 IF NOT public.is_account_active(me) THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 SELECT receiver_id INTO peer FROM public.music_messages WHERE id=target_message_id AND sender_id=me;
 IF peer IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,peer);
 UPDATE public.music_messages SET body='[UNISON_DELETED]',deleted_at=now(),edited_at=NULL
 WHERE id=target_message_id AND sender_id=me AND deleted_at IS NULL;
END; $$;

CREATE OR REPLACE FUNCTION public.cancel_music_wave(target_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid();
BEGIN
 IF NOT public.is_account_active(me) THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 IF target_id IS NULL OR target_id=me THEN RETURN; END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 DELETE FROM public.music_waves WHERE sender_id=me AND receiver_id=target_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.cancel_music_greeting(target_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid();
BEGIN
 IF NOT public.is_account_active(me) OR target_id IS NULL OR me=target_id THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 UPDATE public.music_greetings SET withdrawn_at=clock_timestamp()
 WHERE sender_id=me AND receiver_id=target_id AND withdrawn_at IS NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.decline_friend_request(uuid), public.cancel_friend_request(uuid), public.remove_music_friend(uuid), public.hide_music_message(uuid), public.delete_music_message(uuid), public.cancel_music_wave(uuid), public.cancel_music_greeting(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.decline_friend_request(uuid), public.cancel_friend_request(uuid), public.remove_music_friend(uuid), public.hide_music_message(uuid), public.delete_music_message(uuid), public.cancel_music_wave(uuid), public.cancel_music_greeting(uuid) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
