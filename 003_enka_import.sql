-- Diario de Teyvat v0.3.2. Ejecutar una vez, después de 002_equipment.sql.
-- No modifica datos existentes al instalar. La importación es una sola transacción.
begin;
create or replace function public.import_enka_showcase(p_plan jsonb)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  u uuid := auth.uid(); x jsonb; z jsonb; g jsonb; pp jsonb;
  c public.characters%rowtype; b public.character_builds%rowtype;
  e public.equipment%rowtype; candidate public.equipment%rowtype; pr public.profiles%rowtype;
  cid text; v text; n int := 0; ne int := 0; matches int; candidate_id uuid;
  same_model boolean; identical boolean;
begin
  if u is null then raise exception 'Inicia sesión'; end if;
  if jsonb_typeof(p_plan->'characters') is distinct from 'array' or jsonb_array_length(p_plan->'characters') > 20 then raise exception 'Lista de importación inválida'; end if;
  pp := p_plan->'profile';
  if pp is not null and pp <> 'null'::jsonb then
    select * into pr from public.profiles where user_id=u for update;
    if pr.updated_at is distinct from (pp->>'version')::timestamptz then raise exception 'El perfil cambió. Vuelve a preparar la vista previa.'; end if;
    if pr.user_id is null then
      insert into public.profiles(user_id,adventure_rank,world_level) values(u,(pp->>'adventure_rank')::int,(pp->>'world_level')::int);
    else
      update public.profiles set adventure_rank=coalesce((pp->>'adventure_rank')::int,adventure_rank),world_level=coalesce((pp->>'world_level')::int,world_level) where user_id=u;
    end if;
  end if;
  for x in select value from jsonb_array_elements(p_plan->'characters') loop
    cid := x->>'id'; v := x->>'variant';
    if cid is null or length(cid)>160 or v is null then raise exception 'Personaje inválido'; end if;
    select * into c from public.characters where user_id=u and character_id=cid for update;
    if c.updated_at is distinct from (x->>'version')::timestamptz then raise exception 'La ficha de % cambió. Vuelve a preparar la vista previa.',cid; end if;
    select * into b from public.character_builds where user_id=u and character_id=cid and variant=v for update;
    if b.updated_at is distinct from (x->>'build_version')::timestamptz then raise exception 'Los talentos de % cambiaron. Vuelve a preparar la vista previa.',cid; end if;
    if c.user_id is null then
      insert into public.characters(user_id,character_id,nickname,level,ascension,constellation,friendship,element)
      values(u,cid,case when cid='traveler' then 'Haru' else null end,(x->>'level')::int,(x->>'ascension')::int,(x->>'constellation')::int,coalesce((x->>'friendship')::int,1),x->>'element');
    else
      update public.characters set level=(x->>'level')::int,ascension=(x->>'ascension')::int,constellation=(x->>'constellation')::int,friendship=coalesce((x->>'friendship')::int,friendship),element=x->>'element' where user_id=u and character_id=cid;
    end if;
    -- El trigger de 002 puede haber creado la variante de Haru al insertar al personaje.
    insert into public.character_builds as cb(user_id,character_id,variant,normal_level,skill_level,burst_level,variant_constellation,stats)
    values(u,cid,v,(x->>'normal_level')::int,(x->>'skill_level')::int,(x->>'burst_level')::int,case when cid='traveler' then (x->>'constellation')::int else null end,coalesce(x->'stats','{}'::jsonb))
    on conflict(user_id,character_id,variant) do update set
      normal_level=coalesce(excluded.normal_level,cb.normal_level),skill_level=coalesce(excluded.skill_level,cb.skill_level),burst_level=coalesce(excluded.burst_level,cb.burst_level),variant_constellation=excluded.variant_constellation,stats=cb.stats || excluded.stats;
    n:=n+1;
    for z in select value from jsonb_array_elements(coalesce(x->'equipment','[]'::jsonb)) loop
      g:=z->'data';
      select * into e from public.equipment where user_id=u and character_id=cid and slot=g->>'slot' for update;
      if e.id is distinct from (z->>'expected_id')::uuid or e.updated_at is distinct from (z->>'expected_version')::timestamptz then raise exception 'El equipamiento de % cambió. Vuelve a preparar la vista previa.',cid; end if;
      identical:= e.id is not null and ((to_jsonb(e) - ARRAY['id','user_id','character_id','notes','created_at','updated_at','substats']) = (g - 'substats') and e.substats @> (g->'substats') and e.substats <@ (g->'substats'));
      same_model:= e.id is not null and e.item_key=g->>'item_key' and e.rarity=(g->>'rarity')::int and (e.main_stat is not distinct from (g->>'main_stat'));
      if identical then continue; end if;
      if same_model and coalesce((z->>'update_current')::boolean,false) then
        update public.equipment set level=(g->>'level')::int,ascension=(g->>'ascension')::int,refinement=(g->>'refinement')::int,main_value=(g->>'main_value')::numeric,substats=g->'substats',weapon_base_atk=(g->>'weapon_base_atk')::numeric,weapon_secondary_value=(g->>'weapon_secondary_value')::numeric where id=e.id and user_id=u;
      else
        if e.id is not null then update public.equipment set character_id=null where id=e.id and user_id=u; end if;
        -- Reutilizar una pieza idéntica sin equipar solamente si hay una coincidencia inequívoca.
        select count(*)::int, min(q.id::text)::uuid into matches,candidate_id from public.equipment q where q.user_id=u and q.character_id is null and ((to_jsonb(q) - ARRAY['id','user_id','character_id','notes','created_at','updated_at','substats']) = (g - 'substats') and q.substats @> (g->'substats') and q.substats <@ (g->'substats'));
        if matches=1 then
          select * into candidate from public.equipment where user_id=u and id=candidate_id and character_id is null for update;
          if candidate.id is null or not (((to_jsonb(candidate) - ARRAY['id','user_id','character_id','notes','created_at','updated_at','substats']) = (g - 'substats') and candidate.substats @> (g->'substats') and candidate.substats <@ (g->'substats'))) then raise exception 'Una pieza cambió. Vuelve a preparar la vista previa.'; end if;
          update public.equipment set character_id=cid where id=candidate.id and user_id=u;
        else
          insert into public.equipment(user_id,character_id,slot,item_key,rarity,level,ascension,refinement,main_stat,main_value,substats,weapon_base_atk,weapon_secondary_value)
          values(u,cid,g->>'slot',g->>'item_key',(g->>'rarity')::int,(g->>'level')::int,(g->>'ascension')::int,(g->>'refinement')::int,g->>'main_stat',(g->>'main_value')::numeric,g->'substats',(g->>'weapon_base_atk')::numeric,(g->>'weapon_secondary_value')::numeric);
        end if;
      end if;
      ne:=ne+1;
    end loop;
  end loop;
  return jsonb_build_object('characters',n,'equipment_changes',ne);
end;
$$;
revoke all on function public.import_enka_showcase(jsonb) from public,anon,authenticated;
grant execute on function public.import_enka_showcase(jsonb) to authenticated;

-- Límite de solicitudes de la función Edge opcional. No guarda UID ni respuesta.
create table if not exists public.enka_request_limits (
  user_id uuid primary key references auth.users(id) on delete cascade,
  requested_at timestamptz not null default now()
);
alter table public.enka_request_limits enable row level security;
revoke all on public.enka_request_limits from public,anon,authenticated;
grant select,insert,update on public.enka_request_limits to authenticated;
drop policy if exists "Own Enka request limit" on public.enka_request_limits;
create policy "Own Enka request limit" on public.enka_request_limits for all to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
create or replace function public.claim_enka_request() returns boolean language plpgsql security invoker set search_path='' as $$
declare u uuid:=auth.uid(); claimed uuid;
begin
 if u is null then return false; end if;
 insert into public.enka_request_limits as l(user_id,requested_at) values(u,clock_timestamp())
 on conflict(user_id) do update set requested_at=excluded.requested_at where l.requested_at <= clock_timestamp()-interval '60 seconds'
 returning user_id into claimed;
 return claimed is not null;
end; $$;
revoke all on function public.claim_enka_request() from public,anon,authenticated;
grant execute on function public.claim_enka_request() to authenticated;
commit;
select proname,prosecdef as security_definer from pg_proc where pronamespace='public'::regnamespace and proname in ('import_enka_showcase','claim_enka_request') order by proname;
