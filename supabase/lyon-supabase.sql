-- Lyon Elegance: tabelas, segurança (RLS) e proteção contra abuso para o Supabase
-- Como usar: Supabase > SQL Editor > New query > cole tudo > Run.
-- Pode rodar de novo quando eu mandar uma versão nova (é seguro repetir).
-- O acesso do dono usa o e-mail interno dono@lyonelegance.example (troque no fim do arquivo,
-- e também a variável ADMIN_EMAIL na Vercel, se quiser outro e-mail).

-- 1) Tabelas (cada uma guarda: id + dados em JSON)
create table if not exists public.products (id text primary key, data jsonb not null default '{}'::jsonb);
create table if not exists public.settings (id text primary key, data jsonb not null default '{}'::jsonb);
create table if not exists public.orders   (id text primary key, data jsonb not null default '{}'::jsonb);
create table if not exists public.sales    (id text primary key, data jsonb not null default '{}'::jsonb);
create table if not exists public.expenses (id text primary key, data jsonb not null default '{}'::jsonb);
create table if not exists public.moves    (id text primary key, data jsonb not null default '{}'::jsonb);
create table if not exists public.loja     (id text primary key, data jsonb not null default '{}'::jsonb);
create table if not exists public.admins   (email text primary key);
alter table public.orders add column if not exists created_at timestamptz not null default now();

-- 2) Quem é administrador (comparado ao e-mail da conta logada)
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins a
    where lower(a.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  )
$$;

-- 3) Liga a segurança por linha em todas as tabelas
alter table public.products enable row level security;
alter table public.settings enable row level security;
alter table public.orders   enable row level security;
alter table public.sales    enable row level security;
alter table public.expenses enable row level security;
alter table public.moves    enable row level security;
alter table public.loja     enable row level security;
alter table public.admins   enable row level security;

-- 4) Regras
-- Catálogo e configurações: qualquer visitante lê; só admin altera
drop policy if exists products_read on public.products;
create policy products_read on public.products for select to anon, authenticated using (true);
drop policy if exists products_admin on public.products;
create policy products_admin on public.products for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists settings_read on public.settings;
create policy settings_read on public.settings for select to anon, authenticated using (true);
drop policy if exists settings_admin on public.settings;
create policy settings_admin on public.settings for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Pedidos: o cliente só consegue CRIAR (nunca ler, alterar ou apagar). Admin faz tudo.
drop policy if exists orders_insert_public on public.orders;
create policy orders_insert_public on public.orders for insert to anon, authenticated
  with check (
    id like 'LY-%'
    and data ->> 'status' = 'Aguardando confirmação'
    and data ->> 'pay' = 'Pendente'
    and coalesce((data ->> 'stockApplied')::boolean, false) = false
  );
drop policy if exists orders_admin on public.orders;
create policy orders_admin on public.orders for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Vendas, despesas, movimentações e dados da loja: só admin
drop policy if exists sales_admin on public.sales;
create policy sales_admin on public.sales for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists expenses_admin on public.expenses;
create policy expenses_admin on public.expenses for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists moves_admin on public.moves;
create policy moves_admin on public.moves for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists loja_admin on public.loja;
create policy loja_admin on public.loja for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Lista de admins: cada um só enxerga a própria linha
drop policy if exists admins_self on public.admins;
create policy admins_self on public.admins for select to authenticated
  using (lower(email) = lower(coalesce(auth.jwt() ->> 'email', '')));

-- 5) Proteção contra robôs e abuso nos pedidos feitos por clientes
--    (valida o formato, exige o aceite da Política de Privacidade e limita a quantidade)
create or replace function public.orders_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  ph text;
  tot numeric;
  n int;
begin
  if public.is_admin() then return new; end if;   -- o dono pode registrar pedidos manuais

  if length(new.id) > 40 or new.id !~ '^LY-[A-Za-z0-9-]+$' then
    raise exception 'pedido invalido';
  end if;
  if jsonb_typeof(new.data -> 'items') is distinct from 'array'
     or jsonb_array_length(new.data -> 'items') not between 1 and 30 then
    raise exception 'pedido invalido';
  end if;
  if length(coalesce(new.data ->> 'name', '')) not between 2 and 120 then
    raise exception 'pedido invalido';
  end if;
  ph := regexp_replace(coalesce(new.data ->> 'phone', ''), '\D', '', 'g');
  if length(ph) not between 10 and 14 then
    raise exception 'pedido invalido';
  end if;
  begin
    tot := (new.data ->> 'total')::numeric;
  exception when others then
    raise exception 'pedido invalido';
  end;
  if tot is null or tot <= 0 or tot > 50000 then
    raise exception 'pedido invalido';
  end if;
  if coalesce(new.data ->> 'consent', '') <> 'true' then
    raise exception 'consentimento obrigatorio';
  end if;
  if length(new.data::text) > 20000 then
    raise exception 'pedido invalido';
  end if;

  -- no máximo 5 pedidos do mesmo telefone em 10 minutos
  select count(*) into n from public.orders
   where created_at > now() - interval '10 minutes'
     and regexp_replace(coalesce(data ->> 'phone', ''), '\D', '', 'g') = ph;
  if n >= 5 then raise exception 'limite de pedidos'; end if;

  -- no máximo 40 pedidos por minuto no site inteiro
  select count(*) into n from public.orders where created_at > now() - interval '1 minute';
  if n >= 40 then raise exception 'limite de pedidos'; end if;

  return new;
end
$$;

drop trigger if exists orders_guard_trg on public.orders;
create trigger orders_guard_trg before insert on public.orders
  for each row execute function public.orders_guard();

-- 6) Atualização em tempo real (pode repetir sem erro)
do $$
declare t text;
begin
  foreach t in array array['products','settings','orders','sales','expenses','moves','loja'] loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when others then
      null;  -- já estava na lista
    end;
  end loop;
end
$$;

-- 7) Cadastre o dono como administrador
-- Crie antes o usuário em Authentication > Users > Add user, com este e-mail,
-- a senha secreta do dono e a opção Auto Confirm User marcada.
insert into public.admins (email) values ('dono@lyonelegance.example') on conflict do nothing;
