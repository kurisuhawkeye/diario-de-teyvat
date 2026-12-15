-- Diario de Teyvat 1.0. Ejecutar después de SQL 001-004. No elimina registros.
begin;
alter table public.diary_records drop constraint if exists diary_records_kind_check;
alter table public.diary_records add constraint diary_records_kind_check check (kind in ('material','team','goal','progress','gear','preset','research','agenda','history','cook_log'));

-- Cocina: los descuentos y el incremento se realizan juntos; la misma operación no se aplica dos veces.
create or replace function public.teyvat_cook(p_op text,p_recipe text,p_food text,p_name text,p_quality text,p_count integer,p_ingredients jsonb)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare u uuid:=auth.uid(); x jsonb; r public.diary_records%rowtype; needed numeric; existing numeric; inserted integer;
begin
 if u is null then raise exception 'Inicia sesión'; end if;
 if p_op is null or length(p_op) not between 1 and 160 or p_recipe is null or length(p_recipe) not between 1 and 100 or p_food is null or p_quality is null or p_quality not in ('normal','delicious','suspicious') or p_food <> 'food:'||p_recipe||':'||p_quality or p_name is null or length(p_name)>300 or p_count is null or p_count not between 1 and 9999 or jsonb_typeof(p_ingredients) is distinct from 'array' then raise exception 'Cocción inválida'; end if;
 if jsonb_array_length(p_ingredients) not between 1 and 20 then raise exception 'Ingredientes inválidos'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text||':teyvat',0));
 insert into public.diary_records(user_id,kind,record_id,data) values(u,'cook_log',p_op,jsonb_build_object('recipe',p_recipe,'quantity',p_count,'quality',p_quality,'date',now())) on conflict do nothing;
 get diagnostics inserted = row_count;
 if inserted=0 then return jsonb_build_object('already_applied',true); end if;
 select * into r from public.diary_records where user_id=u and kind='material' and record_id='recipe:'||p_recipe for update;
 if not found or coalesce((r.data->>'quantity')::numeric,0)<1 then raise exception 'Registra primero la receta aprendida'; end if;
 if (select count(distinct value->>'id') from jsonb_array_elements(p_ingredients)) <> jsonb_array_length(p_ingredients) then raise exception 'Ingredientes repetidos'; end if;
 for x in select value from jsonb_array_elements(p_ingredients) order by value->>'id' loop
   if coalesce(x->>'id','') !~ '^[0-9]+$' or x->>'id'='202' or coalesce(x->>'count','') !~ '^[0-9]+$' then raise exception 'Ingrediente inválido'; end if;
   needed:=(x->>'count')::numeric*p_count;
   if needed<=0 or needed>100000000000 then raise exception 'Cantidad inválida'; end if;
   select * into r from public.diary_records where user_id=u and kind='material' and record_id=x->>'id' for update;
   if not found or coalesce((r.data->>'quantity')::numeric,0)<needed then raise exception 'No hay suficientes ingredientes: %',coalesce(x->>'name',x->>'id'); end if;
   if x ? 'version' and r.updated_at is distinct from (x->>'version')::timestamptz then raise exception 'El inventario cambió; recarga antes de cocinar'; end if;
   update public.diary_records set data=jsonb_set(data,'{quantity}',to_jsonb((data->>'quantity')::numeric-needed)) where user_id=u and kind='material' and record_id=x->>'id';
 end loop;
 insert into public.diary_records as d(user_id,kind,record_id,data) values(u,'material',p_food,jsonb_build_object('name',p_name,'key',p_recipe,'quantity',p_count,'inventory_category','food','food_key',p_recipe,'quality',p_quality)) on conflict(user_id,kind,record_id) do update set data=jsonb_set(d.data,'{quantity}',to_jsonb((d.data->>'quantity')::numeric+p_count));
 return jsonb_build_object('cooked',p_count);
end; $$;

-- Captura las fichas actuales, con sus variantes, sin repetir instantáneas idénticas.
create or replace function public.teyvat_capture_history(p_ids text[],p_source text)
returns integer language plpgsql security invoker set search_path = '' as $$
declare u uuid:=auth.uid(); c public.characters%rowtype; b public.character_builds%rowtype; v text; gear jsonb; snap jsonb; old jsonb; n integer:=0;
begin
 if u is null then raise exception 'Inicia sesión'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text||':teyvat',0));
 for c in select * from public.characters where user_id=u and (p_ids is null or character_id=any(p_ids)) loop
   select coalesce(jsonb_agg(to_jsonb(e)-array['id','user_id','character_id','created_at','updated_at','notes'] order by e.slot),'[]'::jsonb) into gear from public.equipment e where e.user_id=u and e.character_id=c.character_id;
   for v in select distinct variant from (select cb.variant from public.character_builds cb where cb.user_id=u and cb.character_id=c.character_id union all select case when c.character_id='traveler' then coalesce(c.element,'Geo') else 'default' end) z loop
      select * into b from public.character_builds where user_id=u and character_id=c.character_id and variant=v;
      snap:=jsonb_build_object('character_id',c.character_id,'variant',v,'level',c.level,'ascension',c.ascension,'constellation',case when c.character_id='traveler' then b.variant_constellation else c.constellation end,'normal_level',b.normal_level,'skill_level',b.skill_level,'burst_level',b.burst_level,'stats',coalesce(b.stats,'{}'::jsonb),'equipment',gear);
      select data->'snapshot' into old from public.diary_records where user_id=u and kind='history' and data->'snapshot'->>'character_id'=c.character_id and data->'snapshot'->>'variant'=v order by created_at desc,record_id desc limit 1;
      if old is distinct from snap then
        insert into public.diary_records(user_id,kind,record_id,data) values(u,'history',gen_random_uuid()::text,jsonb_build_object('source',case when p_source='Enka' then 'Enka' else 'Manual' end,'date',clock_timestamp(),'snapshot',snap)); n:=n+1;
      end if;
   end loop;
 end loop;
 return n;
end; $$;

-- Restauración por combinación. Nunca elimina filas. Los cambios de otra sesión abortan la transacción.
create or replace function public.teyvat_restore(p_data jsonb,p_overwrite boolean,p_expected jsonb)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare u uuid:=auth.uid(); x jsonb; k text; stamp timestamptz; expected text; n integer:=0; skipped integer:=0; displaced integer:=0; touched integer; existing boolean; owner_slot text; inserted_chars text[]:=array[]::text[]; 
 r_profiles public.profiles%rowtype;
 r_characters public.characters%rowtype;
 r_character_builds public.character_builds%rowtype;
 r_equipment public.equipment%rowtype;
 r_diary_records public.diary_records%rowtype;
begin
 if u is null then raise exception 'Inicia sesión'; end if;
 if p_overwrite is null or jsonb_typeof(p_data) is distinct from 'object' or octet_length(p_data::text)>15000000 or jsonb_typeof(p_expected) is distinct from 'object' then raise exception 'Copia inválida o demasiado grande'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text||':teyvat',0));
 if jsonb_typeof(p_data->'profiles') is distinct from 'array' then raise exception 'Falta profiles'; end if;
 for x in select value from jsonb_array_elements(p_data->'profiles') loop
  if jsonb_typeof(x) is distinct from 'object' then raise exception 'Fila inválida'; end if;
  r_profiles:=jsonb_populate_record(null::public.profiles,x);
  r_profiles.user_id:=u;
  r_profiles.nickname:=coalesce(r_profiles.nickname,'Viajero');
  r_profiles.language:=coalesce(r_profiles.language,'es');
  r_profiles.spoiler_mode:=coalesce(r_profiles.spoiler_mode,true);
  k:='profile'; if k is null then raise exception 'Identificador ausente en profiles'; end if;
  select z.updated_at into stamp from public.profiles z where z.user_id=u for update; existing:=found;
  expected:=p_expected->'profiles'->>k;
  if existing and not p_overwrite then skipped:=skipped+1; continue; end if;
  if p_overwrite and ((existing and (expected is null or stamp is distinct from expected::timestamptz)) or (not existing and expected is not null)) then raise exception 'Los registros cambiaron. Vuelve a preparar la vista previa.'; end if;
  if existing then update public.profiles z set nickname=r_profiles.nickname,adventure_rank=r_profiles.adventure_rank,world_level=r_profiles.world_level,server=r_profiles.server,language=r_profiles.language,spoiler_mode=r_profiles.spoiler_mode where z.user_id=u;
  else insert into public.profiles(user_id,nickname,adventure_rank,world_level,server,language,spoiler_mode) values(r_profiles.user_id,r_profiles.nickname,r_profiles.adventure_rank,r_profiles.world_level,r_profiles.server,r_profiles.language,r_profiles.spoiler_mode);
  end if; n:=n+1;
 end loop;
 if jsonb_typeof(p_data->'characters') is distinct from 'array' then raise exception 'Falta characters'; end if;
 for x in select value from jsonb_array_elements(p_data->'characters') loop
  if jsonb_typeof(x) is distinct from 'object' then raise exception 'Fila inválida'; end if;
  r_characters:=jsonb_populate_record(null::public.characters,x);
  r_characters.user_id:=u;
  r_characters.notes:=coalesce(r_characters.notes,'');
  r_characters.favorite:=coalesce(r_characters.favorite,false);
  r_characters.friendship:=coalesce(r_characters.friendship,1);
  k:=r_characters.character_id; if k is null then raise exception 'Identificador ausente en characters'; end if;
  select z.updated_at into stamp from public.characters z where z.user_id=u and z.character_id=r_characters.character_id for update; existing:=found;
  expected:=p_expected->'characters'->>k;
  if existing and not p_overwrite then skipped:=skipped+1; continue; end if;
  if p_overwrite and ((existing and (expected is null or stamp is distinct from expected::timestamptz)) or (not existing and expected is not null)) then raise exception 'Los registros cambiaron. Vuelve a preparar la vista previa.'; end if;
  if existing then update public.characters z set nickname=r_characters.nickname,level=r_characters.level,ascension=r_characters.ascension,constellation=r_characters.constellation,friendship=r_characters.friendship,element=r_characters.element,favorite=r_characters.favorite,notes=r_characters.notes where z.user_id=u and z.character_id=r_characters.character_id;
  else insert into public.characters(user_id,character_id,nickname,level,ascension,constellation,friendship,element,favorite,notes) values(r_characters.user_id,r_characters.character_id,r_characters.nickname,r_characters.level,r_characters.ascension,r_characters.constellation,r_characters.friendship,r_characters.element,r_characters.favorite,r_characters.notes);
   inserted_chars:=array_append(inserted_chars,r_characters.character_id);
  end if; n:=n+1;
 end loop;
 if jsonb_typeof(p_data->'character_builds') is distinct from 'array' then raise exception 'Falta character_builds'; end if;
 for x in select value from jsonb_array_elements(p_data->'character_builds') loop
  if jsonb_typeof(x) is distinct from 'object' then raise exception 'Fila inválida'; end if;
  r_character_builds:=jsonb_populate_record(null::public.character_builds,x);
  r_character_builds.user_id:=u;
  r_character_builds.notes:=coalesce(r_character_builds.notes,'');
  r_character_builds.stats:=coalesce(r_character_builds.stats,'{}'::jsonb);
  k:=r_character_builds.character_id||'|'||r_character_builds.variant; if k is null then raise exception 'Identificador ausente en character_builds'; end if;
  select z.updated_at into stamp from public.character_builds z where z.user_id=u and z.character_id=r_character_builds.character_id and z.variant=r_character_builds.variant for update; existing:=found;
  expected:=p_expected->'character_builds'->>k;
  if existing and r_character_builds.character_id=any(inserted_chars) and expected is null then
   update public.character_builds z set normal_level=r_character_builds.normal_level,skill_level=r_character_builds.skill_level,burst_level=r_character_builds.burst_level,variant_constellation=r_character_builds.variant_constellation,stats=r_character_builds.stats,notes=r_character_builds.notes where z.user_id=u and z.character_id=r_character_builds.character_id and z.variant=r_character_builds.variant; n:=n+1; continue; end if;
  if existing and not p_overwrite then skipped:=skipped+1; continue; end if;
  if p_overwrite and ((existing and (expected is null or stamp is distinct from expected::timestamptz)) or (not existing and expected is not null)) then raise exception 'Los registros cambiaron. Vuelve a preparar la vista previa.'; end if;
  if existing then update public.character_builds z set normal_level=r_character_builds.normal_level,skill_level=r_character_builds.skill_level,burst_level=r_character_builds.burst_level,variant_constellation=r_character_builds.variant_constellation,stats=r_character_builds.stats,notes=r_character_builds.notes where z.user_id=u and z.character_id=r_character_builds.character_id and z.variant=r_character_builds.variant;
  else insert into public.character_builds(user_id,character_id,variant,normal_level,skill_level,burst_level,variant_constellation,stats,notes) values(r_character_builds.user_id,r_character_builds.character_id,r_character_builds.variant,r_character_builds.normal_level,r_character_builds.skill_level,r_character_builds.burst_level,r_character_builds.variant_constellation,r_character_builds.stats,r_character_builds.notes);
  end if; n:=n+1;
 end loop;
 if jsonb_typeof(p_data->'equipment') is distinct from 'array' then raise exception 'Falta equipment'; end if;
 for x in select value from jsonb_array_elements(p_data->'equipment') loop
  if jsonb_typeof(x) is distinct from 'object' then raise exception 'Fila inválida'; end if;
  r_equipment:=jsonb_populate_record(null::public.equipment,x);
  r_equipment.user_id:=u;
  r_equipment.notes:=coalesce(r_equipment.notes,'');
  r_equipment.substats:=coalesce(r_equipment.substats,'[]'::jsonb);
  k:=r_equipment.id::text; if k is null then raise exception 'Identificador ausente en equipment'; end if;
  select z.updated_at into stamp from public.equipment z where z.user_id=u and z.id=r_equipment.id for update; existing:=found;
  expected:=p_expected->'equipment'->>k;
  if existing and not p_overwrite then skipped:=skipped+1; continue; end if;
  if p_overwrite and ((existing and (expected is null or stamp is distinct from expected::timestamptz)) or (not existing and expected is not null)) then raise exception 'Los registros cambiaron. Vuelve a preparar la vista previa.'; end if;
  if r_equipment.character_id is not null then
   if not exists(select 1 from public.characters where user_id=u and character_id=r_equipment.character_id) or exists(select 1 from public.equipment z where z.user_id=u and z.character_id=r_equipment.character_id and z.slot=r_equipment.slot and z.id<>r_equipment.id) then r_equipment.character_id:=null; displaced:=displaced+1; end if;
  end if;
  if existing then update public.equipment z set character_id=r_equipment.character_id,slot=r_equipment.slot,item_key=r_equipment.item_key,rarity=r_equipment.rarity,level=r_equipment.level,ascension=r_equipment.ascension,refinement=r_equipment.refinement,main_stat=r_equipment.main_stat,main_value=r_equipment.main_value,substats=r_equipment.substats,weapon_base_atk=r_equipment.weapon_base_atk,weapon_secondary_value=r_equipment.weapon_secondary_value,notes=r_equipment.notes where z.user_id=u and z.id=r_equipment.id;
  else insert into public.equipment(user_id,id,character_id,slot,item_key,rarity,level,ascension,refinement,main_stat,main_value,substats,weapon_base_atk,weapon_secondary_value,notes) values(r_equipment.user_id,r_equipment.id,r_equipment.character_id,r_equipment.slot,r_equipment.item_key,r_equipment.rarity,r_equipment.level,r_equipment.ascension,r_equipment.refinement,r_equipment.main_stat,r_equipment.main_value,r_equipment.substats,r_equipment.weapon_base_atk,r_equipment.weapon_secondary_value,r_equipment.notes);
  end if; n:=n+1;
 end loop;
 if jsonb_typeof(p_data->'diary_records') is distinct from 'array' then raise exception 'Falta diary_records'; end if;
 for x in select value from jsonb_array_elements(p_data->'diary_records') loop
  if jsonb_typeof(x) is distinct from 'object' then raise exception 'Fila inválida'; end if;
  r_diary_records:=jsonb_populate_record(null::public.diary_records,x);
  r_diary_records.user_id:=u;
  k:=r_diary_records.kind||'|'||r_diary_records.record_id; if k is null then raise exception 'Identificador ausente en diary_records'; end if;
  select z.updated_at into stamp from public.diary_records z where z.user_id=u and z.kind=r_diary_records.kind and z.record_id=r_diary_records.record_id for update; existing:=found;
  expected:=p_expected->'diary_records'->>k;
  if existing and not p_overwrite then skipped:=skipped+1; continue; end if;
  if p_overwrite and ((existing and (expected is null or stamp is distinct from expected::timestamptz)) or (not existing and expected is not null)) then raise exception 'Los registros cambiaron. Vuelve a preparar la vista previa.'; end if;
  if existing then update public.diary_records z set data=r_diary_records.data where z.user_id=u and z.kind=r_diary_records.kind and z.record_id=r_diary_records.record_id;
  else insert into public.diary_records(user_id,kind,record_id,data) values(r_diary_records.user_id,r_diary_records.kind,r_diary_records.record_id,r_diary_records.data);
  end if; n:=n+1;
 end loop;
 return jsonb_build_object('applied',n,'skipped',skipped,'unequipped',displaced);
end; $$;
revoke all on function public.teyvat_cook(text,text,text,text,text,integer,jsonb) from public,anon,authenticated;
revoke all on function public.teyvat_capture_history(text[],text) from public,anon,authenticated;
revoke all on function public.teyvat_restore(jsonb,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.teyvat_cook(text,text,text,text,text,integer,jsonb) to authenticated;
grant execute on function public.teyvat_capture_history(text[],text) to authenticated;
grant execute on function public.teyvat_restore(jsonb,boolean,jsonb) to authenticated;
commit;
select proname,prosecdef as security_definer from pg_proc join pg_namespace n on n.oid=pronamespace where n.nspname='public' and proname in ('teyvat_cook','teyvat_capture_history','teyvat_restore') order by proname;
