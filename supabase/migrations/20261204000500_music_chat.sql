-- Music Chat v0.8.0 — equivalent reconstruction of LAB migration.
begin;
create table public.music_messages (
 id uuid primary key default gen_random_uuid(),
 sender_id uuid not null references public.profiles(id) on delete cascade,
 receiver_id uuid not null references public.profiles(id) on delete cascade,
 body text not null, created_at timestamptz not null default now(), read_at timestamptz,
 check(sender_id<>receiver_id), check(char_length(btrim(body)) between 1 and 2000)
);
create index music_messages_sender_idx on public.music_messages(sender_id,receiver_id,created_at desc);
create index music_messages_receiver_idx on public.music_messages(receiver_id,sender_id,created_at desc);
create index music_messages_unread_idx on public.music_messages(receiver_id,sender_id) where read_at is null;
alter table public.music_messages enable row level security;
revoke all on public.music_messages from public,anon,authenticated;
create function public.chat_pair_unblocked(a uuid,b uuid) returns boolean language sql security definer set search_path='' as $$
 select a is not null and b is not null and a<>b and not exists(select 1 from public.user_blocks where (user_id=a and blocked_user_id=b) or (user_id=b and blocked_user_id=a));
$$;
create function public.chat_pair_allowed(a uuid,b uuid) returns boolean language sql security definer set search_path='' as $$
 select public.chat_pair_unblocked(a,b) and exists(select 1 from public.music_friends where status='accepted' and ((sender_id=a and receiver_id=b) or (sender_id=b and receiver_id=a)));
$$;
create function public.send_music_message(target_id uuid,message_body text) returns uuid language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); new_id uuid;
begin
 if me is null or target_id is null or me=target_id then raise exception 'Action unavailable'; end if;
 if message_body is null or char_length(btrim(message_body)) not between 1 and 2000 then raise exception 'Invalid message'; end if;
 perform public.lock_friend_pair(me,target_id);
 if not public.chat_pair_allowed(me,target_id) then raise exception 'Chat unavailable'; end if;
 insert into public.music_messages(sender_id,receiver_id,body) values(me,target_id,btrim(message_body)) returning id into new_id;
 return new_id;
end; $$;
create function public.get_music_messages(target_id uuid) returns table(message_id uuid,sender_id uuid,body text,created_at timestamptz,read_at timestamptz) language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid();
begin
 if not public.chat_pair_unblocked(me,target_id) then raise exception 'Chat unavailable'; end if;
 return query select recent.id,recent.sender_id,recent.body,recent.created_at,recent.read_at from (
 select m.* from public.music_messages m where (m.sender_id=me and m.receiver_id=target_id) or (m.sender_id=target_id and m.receiver_id=me)
 order by m.created_at desc,m.id desc limit 100
 ) recent order by recent.created_at,recent.id;
end; $$;
create function public.mark_music_messages_read(target_id uuid) returns void language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid();
begin
 if not public.chat_pair_unblocked(me,target_id) then raise exception 'Chat unavailable'; end if;
 perform public.lock_friend_pair(me,target_id);
 if not public.chat_pair_unblocked(me,target_id) then raise exception 'Chat unavailable'; end if;
 update public.music_messages set read_at=now() where sender_id=target_id and receiver_id=me and read_at is null;
end; $$;
create function public.get_music_chats() returns table(user_id uuid,display_name text,last_message text,last_message_at timestamptz,unread_count bigint,can_send boolean) language sql stable security definer set search_path='' as $$
 with contacts as (
 select case when m.sender_id=auth.uid() then m.receiver_id else m.sender_id end as peer from public.music_messages m where m.sender_id=auth.uid() or m.receiver_id=auth.uid()
 union
 select case when f.sender_id=auth.uid() then f.receiver_id else f.sender_id end from public.music_friends f where f.status='accepted' and (f.sender_id=auth.uid() or f.receiver_id=auth.uid())
 )
 select p.id,p.display_name,latest.body,latest.created_at,
 (select count(*) from public.music_messages m where m.sender_id=p.id and m.receiver_id=auth.uid() and m.read_at is null),
 public.chat_pair_allowed(auth.uid(),p.id)
 from contacts c join public.profiles p on p.id=c.peer
 left join lateral (select m.body,m.created_at from public.music_messages m where (m.sender_id=auth.uid() and m.receiver_id=p.id) or (m.sender_id=p.id and m.receiver_id=auth.uid()) order by m.created_at desc,m.id desc limit 1) latest on true
 where auth.uid() is not null and public.chat_pair_unblocked(auth.uid(),p.id)
 order by latest.created_at desc nulls last,p.display_name;
$$;
revoke all on function public.chat_pair_unblocked(uuid,uuid),public.chat_pair_allowed(uuid,uuid),public.send_music_message(uuid,text),public.get_music_messages(uuid),public.mark_music_messages_read(uuid),public.get_music_chats() from public,anon,authenticated;
grant execute on function public.send_music_message(uuid,text),public.get_music_messages(uuid),public.mark_music_messages_read(uuid),public.get_music_chats() to authenticated;
commit;
