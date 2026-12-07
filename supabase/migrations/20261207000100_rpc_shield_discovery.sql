-- LAB application confirmed by operator; behavioral tests pending.
begin;
create or replace function public.discover_people()
returns table (user_id uuid, display_name text, age integer, country text, city text, bio text, language text, favorite_song text, favorite_album text, favorite_era text, favorite_genres text[], listening_habits text[], connection_goal text, artists text[])
language sql stable security definer set search_path = ''
as $$
 select p.id, p.display_name, extract(year from age(p.birth_date))::integer,
 p.country, p.city, p.bio, p.language, m.favorite_song, m.favorite_album,
 m.favorite_era, m.favorite_genres, m.listening_habits, m.connection_goal,
 array(select f.artist_name from public.favorite_artists f where f.user_id = p.id order by f.artist_name)
 from public.profiles p join public.music_dna m on m.user_id = p.id
 where p.is_discoverable = true and auth.uid() is not null and p.id <> auth.uid()
 and public.is_account_active(auth.uid())
 and public.is_account_active(p.id)
 and not exists (select 1 from public.hidden_profiles h where h.user_id=auth.uid() and h.hidden_user_id=p.id)
 and not exists (select 1 from public.user_blocks b where (b.user_id=auth.uid() and b.blocked_user_id=p.id) or (b.user_id=p.id and b.blocked_user_id=auth.uid()))
 order by p.id limit 100;
$$;
revoke all on function public.discover_people() from public, anon, authenticated;
grant execute on function public.discover_people() to authenticated;
notify pgrst, 'reload schema';
commit;
