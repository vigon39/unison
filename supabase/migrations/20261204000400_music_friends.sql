-- Music Friends v0.7.4.5 — equivalent migration applied in LAB.
begin;
create table public.music_friends (
 sender_id uuid not null references public.profiles(id) on delete cascade,
 receiver_id uuid not null references public.profiles(id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','accepted')),
 created_at timestamptz not null default now(), accepted_at timestamptz,
 primary key(sender_id,receiver_id), check(sender_id<>receiver_id),
 check((status='pending' and accepted_at is null) or (status='accepted' and accepted_at is not null))
);
create unique index music_friends_unique_pair on public.music_friends(least(sender_id,receiver_id),greatest(sender_id,receiver_id));
create index music_friends_receiver_idx on public.music_friends(receiver_id);
alter table public.music_friends enable row level security;
revoke all on public.music_friends from public,anon,authenticated;
create function public.lock_friend_pair(a uuid,b uuid) returns void language sql set search_path='' as $$
 select pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('music-friends:'||least(a,b)::text||':'||greatest(a,b)::text,0));
$$;
create function public.friend_pair_allowed(a uuid,b uuid) returns boolean language sql security definer set search_path='' as $$
 select a is not null and b is not null and a<>b
 and exists(select 1 from public.profiles where id=a and is_discoverable=true)
 and exists(select 1 from public.profiles where id=b and is_discoverable=true)
 and not exists(select 1 from public.user_blocks where (user_id=a and blocked_user_id=b) or (user_id=b and blocked_user_id=a));
$$;
create function public.send_friend_request(target_id uuid) returns void language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid();
begin
 if me is null or target_id is null or me=target_id then raise exception 'Action unavailable'; end if;
 perform public.lock_friend_pair(me,target_id);
 if not public.friend_pair_allowed(me,target_id) then raise exception 'Action unavailable'; end if;
 insert into public.music_friends(sender_id,receiver_id) values(me,target_id) on conflict do nothing;
end; $$;
create function public.accept_friend_request(target_id uuid) returns void language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid();
begin
 if me is null or target_id is null or me=target_id then raise exception 'Action unavailable'; end if;
 perform public.lock_friend_pair(me,target_id);
 if not public.friend_pair_allowed(me,target_id) then raise exception 'Action unavailable'; end if;
 update public.music_friends set status='accepted',accepted_at=now() where sender_id=target_id and receiver_id=me and status='pending';
 if not found then raise exception 'Invitation unavailable'; end if;
end; $$;
create function public.decline_friend_request(target_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Action unavailable'; end if;
 perform public.lock_friend_pair(auth.uid(),target_id);
 delete from public.music_friends where sender_id=target_id and receiver_id=auth.uid() and status='pending';
end; $$;
create function public.cancel_friend_request(target_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Action unavailable'; end if;
 perform public.lock_friend_pair(auth.uid(),target_id);
 delete from public.music_friends where sender_id=auth.uid() and receiver_id=target_id and status='pending';
end; $$;
create function public.remove_music_friend(target_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Action unavailable'; end if;
 perform public.lock_friend_pair(auth.uid(),target_id);
 delete from public.music_friends where status='accepted' and ((sender_id=auth.uid() and receiver_id=target_id) or (receiver_id=auth.uid() and sender_id=target_id));
end; $$;
create function public.get_music_friends() returns table(user_id uuid,display_name text,relationship text,requested_at timestamptz,friends_since timestamptz)
language sql stable security definer set search_path='' as $$
 select p.id,p.display_name,case when f.status='accepted' then 'friend' when f.sender_id=auth.uid() then 'outgoing' else 'incoming' end,f.created_at,f.accepted_at
 from public.music_friends f join public.profiles p on p.id=case when f.sender_id=auth.uid() then f.receiver_id else f.sender_id end
 where auth.uid() is not null and (f.sender_id=auth.uid() or f.receiver_id=auth.uid())
 and not exists(select 1 from public.user_blocks b where (b.user_id=auth.uid() and b.blocked_user_id=p.id) or (b.user_id=p.id and b.blocked_user_id=auth.uid()))
 order by f.created_at desc;
$$;
create function public.lock_friend_block() returns trigger language plpgsql security definer set search_path='' as $$
begin perform public.lock_friend_pair(new.user_id,new.blocked_user_id); return new; end; $$;
create trigger music_friends_lock_block before insert on public.user_blocks for each row execute function public.lock_friend_block();
create function public.clear_blocked_friends() returns trigger language plpgsql security definer set search_path='' as $$
begin
 delete from public.music_friends where (sender_id=new.user_id and receiver_id=new.blocked_user_id) or (sender_id=new.blocked_user_id and receiver_id=new.user_id);
 return new;
end; $$;
create trigger music_shield_clear_friends after insert on public.user_blocks for each row execute function public.clear_blocked_friends();
revoke all on function public.lock_friend_pair(uuid,uuid),public.friend_pair_allowed(uuid,uuid),public.send_friend_request(uuid),public.accept_friend_request(uuid),public.decline_friend_request(uuid),public.cancel_friend_request(uuid),public.remove_music_friend(uuid),public.get_music_friends(),public.lock_friend_block(),public.clear_blocked_friends() from public,anon,authenticated;
grant execute on function public.send_friend_request(uuid),public.accept_friend_request(uuid),public.decline_friend_request(uuid),public.cancel_friend_request(uuid),public.remove_music_friend(uuid),public.get_music_friends() to authenticated;
commit;
