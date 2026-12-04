-- Music Portrait: equivalent reconstruction of LAB policies.
-- Create private profile-photos bucket (1 MB, image/jpeg) via Storage first.
begin;
do $$ begin
 if not exists(select 1 from storage.buckets where id='profile-photos' and public=false) then raise exception 'Private profile-photos bucket required'; end if;
end; $$;
create function public.valid_portrait_path(object_path text) returns boolean language sql immutable set search_path='' as $$
 select object_path ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[1-5][.]jpg$';
$$;
create function public.owns_portrait(object_path text) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.valid_portrait_path(object_path) and split_part(object_path,'/',1)=auth.uid()::text and exists(select 1 from public.profiles p where p.id=auth.uid());
$$;
create function public.can_view_portrait(object_path text) returns boolean language plpgsql stable security definer set search_path='' as $$
declare viewer uuid:=auth.uid(); photo_owner uuid;
begin
 if viewer is null or not coalesce(public.valid_portrait_path(object_path),false) then return false; end if;
 photo_owner:=split_part(object_path,'/',1)::uuid;
 if viewer=photo_owner then return true; end if;
 if not exists(select 1 from public.profiles p where p.id=viewer) then return false; end if;
 if not exists(select 1 from public.profiles p where p.id=photo_owner and p.is_discoverable=true) then return false; end if;
 if exists(select 1 from public.user_blocks b where (b.user_id=viewer and b.blocked_user_id=photo_owner) or (b.user_id=photo_owner and b.blocked_user_id=viewer)) then return false; end if;
 return true;
end; $$;
revoke all on function public.valid_portrait_path(text),public.owns_portrait(text),public.can_view_portrait(text) from public,anon,authenticated;
grant execute on function public.valid_portrait_path(text),public.owns_portrait(text),public.can_view_portrait(text) to authenticated;
create policy "Portrait read guard" on storage.objects as restrictive for select to authenticated using(bucket_id<>'profile-photos' or public.can_view_portrait(name));
create policy "Portrait insert guard" on storage.objects as restrictive for insert to authenticated with check(bucket_id<>'profile-photos' or public.owns_portrait(name));
create policy "Portrait update guard" on storage.objects as restrictive for update to authenticated using(bucket_id<>'profile-photos' or public.owns_portrait(name)) with check(bucket_id<>'profile-photos' or public.owns_portrait(name));
create policy "Portrait delete guard" on storage.objects as restrictive for delete to authenticated using(bucket_id<>'profile-photos' or public.owns_portrait(name));
create policy "Portrait deny anonymous" on storage.objects as restrictive for all to anon using(bucket_id<>'profile-photos') with check(bucket_id<>'profile-photos');
create policy "Portrait view" on storage.objects for select to authenticated using(bucket_id='profile-photos' and public.can_view_portrait(name));
create policy "Portrait upload" on storage.objects for insert to authenticated with check(bucket_id='profile-photos' and public.owns_portrait(name));
create policy "Portrait replace" on storage.objects for update to authenticated using(bucket_id='profile-photos' and public.owns_portrait(name)) with check(bucket_id='profile-photos' and public.owns_portrait(name));
create policy "Portrait remove" on storage.objects for delete to authenticated using(bucket_id='profile-photos' and public.owns_portrait(name));
commit;
