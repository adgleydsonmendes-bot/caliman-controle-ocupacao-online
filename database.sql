-- CALIMAN | Controle de Ocupação
-- Execute no SQL Editor do projeto Supabase.
-- A tabela profiles é criada automaticamente para cada usuário autenticado.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  role text not null default 'operator' check (role in ('operator','coordination')),
  created_at timestamptz not null default now()
);

create table if not exists public.buses (
  id uuid primary key default gen_random_uuid(),
  prefix text not null unique,
  plate text,
  capacity integer not null check (capacity > 0),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.routes (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  description text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.occupancy_entries (
  id uuid primary key default gen_random_uuid(),
  service_date date not null,
  service_time time,
  shift text not null check (shift in ('Administrativo','1º turno','2º turno')),
  direction text not null default 'Ida' check (direction in ('Ida','Volta','Extra')),
  bus_id uuid not null references public.buses(id),
  route_id uuid not null references public.routes(id),
  passengers integer not null check (passengers >= 0),
  capacity_snapshot integer not null check (capacity_snapshot > 0),
  responsible_name text,
  note text,
  created_by uuid not null default auth.uid() references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists occupancy_date_idx on public.occupancy_entries(service_date);
create index if not exists occupancy_bus_idx on public.occupancy_entries(bus_id);
create index if not exists occupancy_route_idx on public.occupancy_entries(route_id);
create index if not exists occupancy_creator_idx on public.occupancy_entries(created_by);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, role)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name',''), 'operator')
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.current_user_role()
returns text language sql stable security definer set search_path = ''
as $$
  select role from public.profiles where id = (select auth.uid())
$$;

alter table public.profiles enable row level security;
alter table public.buses enable row level security;
alter table public.routes enable row level security;
alter table public.occupancy_entries enable row level security;

-- Usuário autenticado pode ler seu próprio perfil; coordenação pode ler todos.
drop policy if exists "profile_read_self_or_coord" on public.profiles;
create policy "profile_read_self_or_coord" on public.profiles
for select to authenticated
using (id = (select auth.uid()) or public.current_user_role() = 'coordination');

-- Não há política de UPDATE/INSERT de perfil para usuários comuns.
-- Atribuição de coordenação deve ser feita pelo administrador no SQL Editor.

drop policy if exists "authenticated_read_buses" on public.buses;
create policy "authenticated_read_buses" on public.buses
for select to authenticated using (active = true or public.current_user_role() = 'coordination');

drop policy if exists "coord_manage_buses" on public.buses;
create policy "coord_manage_buses" on public.buses
for all to authenticated
using (public.current_user_role() = 'coordination')
with check (public.current_user_role() = 'coordination');

drop policy if exists "authenticated_read_routes" on public.routes;
create policy "authenticated_read_routes" on public.routes
for select to authenticated using (active = true or public.current_user_role() = 'coordination');

drop policy if exists "coord_manage_routes" on public.routes;
create policy "coord_manage_routes" on public.routes
for all to authenticated
using (public.current_user_role() = 'coordination')
with check (public.current_user_role() = 'coordination');

-- Fiscal/motorista podem inserir lançamentos identificados pelo próprio usuário.
drop policy if exists "operator_insert_own_entry" on public.occupancy_entries;
create policy "operator_insert_own_entry" on public.occupancy_entries
for insert to authenticated
with check (created_by = (select auth.uid()));

-- Fiscal/motorista consultam apenas os próprios lançamentos.
-- Coordenação consulta todos.
drop policy if exists "read_own_or_all_for_coord" on public.occupancy_entries;
create policy "read_own_or_all_for_coord" on public.occupancy_entries
for select to authenticated
using (created_by = (select auth.uid()) or public.current_user_role() = 'coordination');

-- Sem update/delete para operadores: histórico fica protegido.
drop policy if exists "coord_update_entries" on public.occupancy_entries;
create policy "coord_update_entries" on public.occupancy_entries
for update to authenticated
using (public.current_user_role() = 'coordination')
with check (public.current_user_role() = 'coordination');

drop policy if exists "coord_delete_entries" on public.occupancy_entries;
create policy "coord_delete_entries" on public.occupancy_entries
for delete to authenticated
using (public.current_user_role() = 'coordination');

-- IMPORTANTE:
-- 1) Crie/invite usuários em Authentication > Users. Cada novo usuário começa como operator.
-- 2) Após identificar o e-mail/UUID do responsável pela coordenação, execute:
-- update public.profiles
-- set role = 'coordination'
-- where id = (select id from auth.users where email = 'COLOQUE_O_EMAIL_DA_COORDENACAO');
-- 3) Para mudar alguém de função, somente administrador confiável deve executar SQL.
