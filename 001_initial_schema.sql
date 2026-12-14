-- Diario de Teyvat 0.1. Copia de referencia del SQL ya aplicado.
-- NO volver a ejecutar en el proyecto que ya tiene estas tablas.
begin;
create table public.profiles (
 user_id uuid primary key references auth.users(id) on delete cascade,
 nickname text not null default 'Viajero',
 adventure_rank integer check (adventure_rank between 1 and 60),
 world_level integer check (world_level between 0 and 9),
 server text check (server in ('america','europe','asia','tw_hk_mo')),
 language text not null default 'es',
 spoiler_mode boolean not null default true,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.characters (
 user_id uuid not null references auth.users(id) on delete cascade,
 character_id text not null,
 nickname text,
 level integer not null default 1 check (level between 1 and 100),
 ascension integer not null default 0 check (ascension between 0 and 6),
 constellation integer not null default 0 check (constellation between 0 and 6),
 friendship integer not null default 1 check (friendship between 1 and 10),
 element text,
 favorite boolean not null default false,
 notes text not null default '',
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 primary key (user_id,character_id)
);
create function public.set_updated_at() returns trigger language plpgsql security invoker set search_path = '' as $$ begin new.updated_at = now(); return new; end; $$;
create trigger profiles_updated_at before update on public.profiles for each row execute function public.set_updated_at();
create trigger characters_updated_at before update on public.characters for each row execute function public.set_updated_at();
revoke all on function public.set_updated_at() from public, anon, authenticated;
alter table public.profiles enable row level security;
alter table public.characters enable row level security;
revoke all on public.profiles from public, anon, authenticated;
revoke all on public.characters from public, anon, authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.characters to authenticated;
create policy "Users manage own profile" on public.profiles for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "Users manage own characters" on public.characters for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
commit;
