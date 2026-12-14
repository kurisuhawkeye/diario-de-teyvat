-- Diario de Teyvat 0.3. Ejecutar una vez en el SQL Editor.
-- Amplía la versión 0.2. No modifica ni elimina perfiles o personajes.
begin;

create table if not exists public.character_builds (
  user_id uuid not null references auth.users(id) on delete cascade,
  character_id text not null,
  variant text not null default 'default',
  normal_level integer check (normal_level between 1 and 15),
  skill_level integer check (skill_level between 1 and 15),
  burst_level integer check (burst_level between 1 and 15),
  variant_constellation integer check (variant_constellation between 0 and 6),
  stats jsonb not null default '{}'::jsonb check (jsonb_typeof(stats) = 'object'),
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, character_id, variant),
  foreign key (user_id, character_id) references public.characters(user_id,character_id) on delete cascade,
  check ((character_id = 'traveler' and variant in ('Anemo','Geo','Electro','Dendro','Hydro','Pyro','Cryo')) or (character_id <> 'traveler' and variant = 'default')),
  check (character_id = 'traveler' or variant_constellation is null)
);

create table if not exists public.equipment (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  character_id text,
  slot text not null check (slot in ('weapon','flower','plume','sands','goblet','circlet')),
  item_key text not null check (length(item_key) between 1 and 160),
  rarity integer not null check (rarity between 1 and 5),
  level integer not null,
  ascension integer,
  refinement integer,
  main_stat text,
  main_value numeric check (main_value >= 0),
  substats jsonb not null default '[]'::jsonb check (jsonb_typeof(substats) = 'array' and jsonb_array_length(substats) <= 4),
  weapon_base_atk numeric check (weapon_base_atk >= 0),
  weapon_secondary_value numeric check (weapon_secondary_value >= 0),
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (user_id,character_id) references public.characters(user_id,character_id) on delete set null (character_id),
  unique (user_id, character_id, slot),
  check ((slot = 'weapon' and level between 1 and 90 and ascension is not null and ascension between 0 and 6 and refinement is not null and refinement between 1 and 5 and main_stat is null and main_value is null and substats = '[]'::jsonb)
  or (slot <> 'weapon' and level between 0 and (case rarity when 1 then 4 when 2 then 4 when 3 then 12 when 4 then 16 when 5 then 20 end) and ascension is null and refinement is null and main_stat is not null and main_value is not null and weapon_base_atk is null and weapon_secondary_value is null))
);
create index if not exists equipment_owner_idx on public.equipment(user_id);

-- Reutilizamos el trigger de la versión 0.1 para detectar cambios simultáneos.
drop trigger if exists builds_updated_at on public.character_builds;
create trigger builds_updated_at before update on public.character_builds for each row execute function public.set_updated_at();
drop trigger if exists equipment_updated_at on public.equipment;
create trigger equipment_updated_at before update on public.equipment for each row execute function public.set_updated_at();

alter table public.character_builds enable row level security;
alter table public.equipment enable row level security;
revoke all on public.character_builds, public.equipment from public, anon, authenticated;
grant select, insert, update, delete on public.character_builds, public.equipment to authenticated;
drop policy if exists "Own builds" on public.character_builds;
create policy "Own builds" on public.character_builds for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
drop policy if exists "Own equipment" on public.equipment;
create policy "Own equipment" on public.equipment for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Conserva la constelación actual del Viajero, si ya estaba registrado.
insert into public.character_builds(user_id,character_id,variant,variant_constellation)
select user_id,character_id,element,constellation from public.characters
where character_id = 'traveler' and element in ('Anemo','Geo','Electro','Dendro','Hydro','Pyro','Cryo')
on conflict (user_id,character_id,variant) do nothing;
-- Los nuevos Viajeros también conservan la primera constelación registrada.
create or replace function public.seed_traveler_build()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if new.character_id = 'traveler' and new.element in ('Anemo','Geo','Electro','Dendro','Hydro','Pyro','Cryo') then
    insert into public.character_builds(user_id,character_id,variant,variant_constellation)
    values(new.user_id,new.character_id,new.element,new.constellation)
    on conflict (user_id,character_id,variant) do nothing;
  end if;
  return new;
end;
$$;
drop trigger if exists seed_traveler_build on public.characters;
create trigger seed_traveler_build after insert on public.characters for each row execute function public.seed_traveler_build();
revoke all on function public.seed_traveler_build() from public, anon, authenticated;
commit;

-- Comprobación: deben aparecer las dos tablas con RLS = true.
select tablename, rowsecurity as rls_enabled from pg_tables
where schemaname = 'public' and tablename in ('character_builds','equipment') order by tablename;
