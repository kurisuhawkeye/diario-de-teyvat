-- Diario de Teyvat 0.7. No elimina ni cambia tablas existentes.
begin;
create table if not exists public.diary_records (
 user_id uuid not null references auth.users(id) on delete cascade,
 kind text not null check (kind in ('material','team','goal','progress','gear','preset')),
 record_id text not null check (length(record_id) between 1 and 160),
 data jsonb not null check (jsonb_typeof(data)='object' and octet_length(data::text)<=100000),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 primary key (user_id,kind,record_id),
 check (kind <> 'material' or (data ? 'quantity' and jsonb_typeof(data->'quantity')='number' and (data->>'quantity')::numeric between 0 and 100000000000 and trunc((data->>'quantity')::numeric)=(data->>'quantity')::numeric))
);
alter table public.diary_records enable row level security;
revoke all on public.diary_records from public, anon, authenticated;
grant select,insert,update,delete on public.diary_records to authenticated;
drop policy if exists "Own diary records" on public.diary_records;
create policy "Own diary records" on public.diary_records for all to authenticated
using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
drop trigger if exists diary_records_updated_at on public.diary_records;
create trigger diary_records_updated_at before update on public.diary_records for each row execute function public.set_updated_at();
commit;
select tablename,rowsecurity as rls_enabled from pg_tables where schemaname='public' and tablename='diary_records';
