-- Music Wave: reconstruction of LAB migration 2026-12-04.
begin;
create table public.music_waves (
 sender_id uuid not null references public.profiles(id) on delete cascade,
 receiver_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(sender_id,receiver_id), check(sender_id<>receiver_id)
);
create index music_waves_receiver_idx on public.music_waves(receiver_id);
alter table public.music_waves enable row level security;
revoke all on public.music_waves from public,anon,authenticated;
create function public.send_music_wave(target_id uuid) returns boolean
language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid();
begin
 if me is null or target_id is null or me=target_id then raise exception 'Action unavailable'; end if;
 if not exists(select 1 from public.profiles where id=me and is_discoverable=true)
 or not exists(select 1 from public.profiles where id=target_id and is_discoverable=true) then raise exception 'Action unavailable'; end if;
 if exists(select 1 from public.user_blocks b where (b.user_id=me and b.blocked_user_id=target_id) or (b.user_id=target_id and b.blocked_user_id=me)) then raise exception 'Action unavailable'; end if;
 insert into public.music_waves(sender_id,receiver_id) values(me,target_id) on conflict do nothing;
 return exists(select 1 from public.music_waves w where w.sender_id=target_id and w.receiver_id=me);
end; $$;
create function public.cancel_music_wave(target_id uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Action unavailable'; end if;
 delete from public.music_waves where sender_id=auth.uid() and receiver_id=target_id;
end; $$;
create function public.get_music_waves() returns table(user_id uuid,display_name text,is_mutual boolean,sent_at timestamptz)
language sql stable security definer set search_path='' as $$
 select p.id,p.display_name,exists(select 1 from public.music_waves reverse_wave where reverse_wave.sender_id=p.id and reverse_wave.receiver_id=auth.uid()),w.created_at
 from public.music_waves w join public.profiles p on p.id=w.receiver_id join public.profiles me on me.id=w.sender_id
 where auth.uid() is not null and w.sender_id=auth.uid() and p.is_discoverable=true and me.is_discoverable=true
 and not exists(select 1 from public.user_blocks b where (b.user_id=auth.uid() and b.blocked_user_id=p.id) or (b.user_id=p.id and b.blocked_user_id=auth.uid()))
 order by w.created_at desc;
$$;
create function public.clear_blocked_waves() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 delete from public.music_waves w where (w.sender_id=new.user_id and w.receiver_id=new.blocked_user_id) or (w.sender_id=new.blocked_user_id and w.receiver_id=new.user_id);
 return new;
end; $$;
create trigger music_shield_clear_waves after insert on public.user_blocks for each row execute function public.clear_blocked_waves();
revoke all on function public.send_music_wave(uuid),public.cancel_music_wave(uuid),public.get_music_waves(),public.clear_blocked_waves() from public,anon,authenticated;
grant execute on function public.send_music_wave(uuid),public.cancel_music_wave(uuid),public.get_music_waves() to authenticated;
commit;
