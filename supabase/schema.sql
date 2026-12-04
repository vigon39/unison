-- Reconstructed baseline; not a database dump. Fresh Supabase only.
-- Use this file OR the ordered migrations, not both.
-- Initial UNISON schema, reconstructed from the SQL applied 2026-12-03.
-- Run only on a fresh Supabase project, not the live database.
begin;
create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null check (char_length(display_name) between 1 and 80),
 birth_date date not null check (birth_date <= (current_date - interval '18 years')::date),
 country text, city text, bio text,
 language text default 'en' check (language in ('ru','sr','en')),
 created_at timestamptz default now()
);
create table public.music_dna (
 user_id uuid primary key references public.profiles(id) on delete cascade,
 favorite_song text, favorite_album text, favorite_era text,
 favorite_genres text[] default '{}', listening_habits text[] default '{}',
 connection_goal text, live_artists text[] default '{}',
 updated_at timestamptz default now()
);
create table public.favorite_artists (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 artist_name text not null, musicbrainz_id uuid, genre text,
 created_at timestamptz default now(), unique (user_id, artist_name)
);
alter table public.profiles enable row level security;
alter table public.music_dna enable row level security;
alter table public.favorite_artists enable row level security;
revoke all on public.profiles, public.music_dna, public.favorite_artists from public, anon, authenticated;
grant select, insert, update, delete on public.profiles, public.music_dna, public.favorite_artists to authenticated;
create policy "Own profile" on public.profiles for all to authenticated using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
create policy "Own music DNA" on public.music_dna for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "Own favorite artists" on public.favorite_artists for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
commit;
-- Discovery migration, reconstructed and checked against Audit 01.
begin;
alter table public.profiles add column if not exists is_discoverable boolean not null default false;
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
 order by p.id limit 100;
$$;
revoke all on function public.discover_people() from public, anon, authenticated;
grant execute on function public.discover_people() to authenticated;
commit;
