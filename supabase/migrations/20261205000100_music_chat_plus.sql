-- UNISON Music Chat Plus v0.8.1.3
-- Reconstruction of applied LAB migration.
BEGIN;
ALTER TABLE public.music_messages
 ADD COLUMN IF NOT EXISTS edited_at timestamptz,
 ADD COLUMN IF NOT EXISTS deleted_at timestamptz,
 ADD COLUMN IF NOT EXISTS hidden_by_sender boolean NOT NULL DEFAULT false,
 ADD COLUMN IF NOT EXISTS hidden_by_receiver boolean NOT NULL DEFAULT false;
CREATE OR REPLACE FUNCTION public.hide_music_message(target_message_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid(); peer uuid;
BEGIN
 IF me IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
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
 IF me IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 SELECT receiver_id INTO peer FROM public.music_messages WHERE id=target_message_id AND sender_id=me;
 IF peer IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,peer);
 UPDATE public.music_messages SET body='[UNISON_DELETED]',deleted_at=now(),edited_at=NULL
 WHERE id=target_message_id AND sender_id=me AND deleted_at IS NULL;
END; $$;
CREATE OR REPLACE FUNCTION public.edit_music_message(target_message_id uuid,new_body text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid(); peer uuid;
BEGIN
 IF me IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 IF new_body IS NULL OR new_body !~ '[^[:space:]]' OR char_length(btrim(new_body)) NOT BETWEEN 1 AND 2000
 OR left(btrim(new_body),16)='UNISON_SHARE_V1:' OR btrim(new_body)='[UNISON_DELETED]'
 THEN RAISE EXCEPTION 'Invalid message'; END IF;
 SELECT receiver_id INTO peer FROM public.music_messages WHERE id=target_message_id AND sender_id=me;
 IF peer IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,peer);
 IF NOT public.chat_pair_allowed(me,peer) THEN RAISE EXCEPTION 'Chat unavailable'; END IF;
 UPDATE public.music_messages SET body=btrim(new_body),edited_at=now()
 WHERE id=target_message_id AND sender_id=me AND deleted_at IS NULL AND hidden_by_sender=false
 AND left(body,16)<>'UNISON_SHARE_V1:';
 IF NOT FOUND THEN RAISE EXCEPTION 'Action unavailable'; END IF;
END; $$;
DROP FUNCTION public.get_music_messages(uuid);
CREATE FUNCTION public.get_music_messages(target_id uuid)
RETURNS TABLE(message_id uuid,sender_id uuid,body text,created_at timestamptz,read_at timestamptz,edited_at timestamptz,deleted_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid();
BEGIN
 IF NOT public.chat_pair_unblocked(me,target_id) THEN RAISE EXCEPTION 'Chat unavailable'; END IF;
 RETURN QUERY SELECT r.id,r.sender_id,r.body,r.created_at,r.read_at,r.edited_at,r.deleted_at FROM (
 SELECT m.* FROM public.music_messages m WHERE
 (m.sender_id=me AND m.receiver_id=target_id AND NOT m.hidden_by_sender)
 OR (m.sender_id=target_id AND m.receiver_id=me AND NOT m.hidden_by_receiver)
 ORDER BY m.created_at DESC,m.id DESC LIMIT 100) r ORDER BY r.created_at,r.id;
END; $$;
CREATE OR REPLACE FUNCTION public.mark_music_messages_read(target_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid();
BEGIN
 IF NOT public.chat_pair_unblocked(me,target_id) THEN RAISE EXCEPTION 'Chat unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 IF NOT public.chat_pair_unblocked(me,target_id) THEN RAISE EXCEPTION 'Chat unavailable'; END IF;
 UPDATE public.music_messages SET read_at=now() WHERE sender_id=target_id AND receiver_id=me
 AND read_at IS NULL AND deleted_at IS NULL AND NOT hidden_by_receiver;
END; $$;
CREATE OR REPLACE FUNCTION public.get_music_chats()
RETURNS TABLE(user_id uuid,display_name text,last_message text,last_message_at timestamptz,unread_count bigint,can_send boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 WITH contacts AS (
 SELECT CASE WHEN m.sender_id=auth.uid() THEN m.receiver_id ELSE m.sender_id END AS peer
 FROM public.music_messages m WHERE (m.sender_id=auth.uid() AND NOT m.hidden_by_sender)
 OR (m.receiver_id=auth.uid() AND NOT m.hidden_by_receiver)
 UNION
 SELECT CASE WHEN f.sender_id=auth.uid() THEN f.receiver_id ELSE f.sender_id END
 FROM public.music_friends f WHERE f.status='accepted' AND (f.sender_id=auth.uid() OR f.receiver_id=auth.uid())
 )
 SELECT p.id,p.display_name,latest.body,latest.created_at,
 (SELECT count(*) FROM public.music_messages m WHERE m.sender_id=p.id AND m.receiver_id=auth.uid()
 AND m.read_at IS NULL AND m.deleted_at IS NULL AND NOT m.hidden_by_receiver),
 public.chat_pair_allowed(auth.uid(),p.id)
 FROM contacts c JOIN public.profiles p ON p.id=c.peer
 LEFT JOIN LATERAL (
 SELECT m.body,m.created_at FROM public.music_messages m WHERE
 (m.sender_id=auth.uid() AND m.receiver_id=p.id AND NOT m.hidden_by_sender)
 OR (m.sender_id=p.id AND m.receiver_id=auth.uid() AND NOT m.hidden_by_receiver)
 ORDER BY m.created_at DESC,m.id DESC LIMIT 1
 ) latest ON true
 WHERE auth.uid() IS NOT NULL AND public.chat_pair_unblocked(auth.uid(),p.id)
 ORDER BY latest.created_at DESC NULLS LAST,p.display_name;
$$;
REVOKE ALL ON FUNCTION public.hide_music_message(uuid),public.delete_music_message(uuid),
 public.edit_music_message(uuid,text),public.get_music_messages(uuid),public.mark_music_messages_read(uuid),
 public.get_music_chats() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.hide_music_message(uuid),public.delete_music_message(uuid),
 public.edit_music_message(uuid,text),public.get_music_messages(uuid),public.mark_music_messages_read(uuid),
 public.get_music_chats() TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
