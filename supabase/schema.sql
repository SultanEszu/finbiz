create table if not exists public.finbiz_profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  full_name text not null default '',
  username text not null default '',
  role text not null default 'user' check (role in ('user', 'admin', 'creator')),
  business_profile jsonb not null default
    '{"business_name":"","business_category_id":"other","business_subcategory":"Lainnya","business_custom_category":"","business_custom_categories":[],"business_stock_enabled":false,"business_costing_method":"weighted_average"}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.finbiz_inventory (
  user_id uuid primary key references auth.users (id) on delete cascade,
  products jsonb not null default '[]'::jsonb,
  stock_movements jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.finbiz_finance (
  user_id uuid primary key references auth.users (id) on delete cascade,
  data jsonb not null default
    '{"categories":[],"transactions":[],"debts":[],"budgets":[],"notifications":[],"savings":[]}'::jsonb,
  initialized boolean not null default false,
  updated_at timestamptz not null default now()
);

alter table public.finbiz_profiles enable row level security;
alter table public.finbiz_inventory enable row level security;
alter table public.finbiz_finance enable row level security;

drop policy if exists "Users read own FinBiz profile" on public.finbiz_profiles;
create policy "Users read own FinBiz profile"
  on public.finbiz_profiles for select to authenticated
  using (id = (select auth.uid()));

drop policy if exists "Users update own FinBiz profile" on public.finbiz_profiles;
create policy "Users update own FinBiz profile"
  on public.finbiz_profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

drop policy if exists "Users read own FinBiz inventory" on public.finbiz_inventory;
create policy "Users read own FinBiz inventory"
  on public.finbiz_inventory for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "Users create own FinBiz inventory" on public.finbiz_inventory;
create policy "Users create own FinBiz inventory"
  on public.finbiz_inventory for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists "Users update own FinBiz inventory" on public.finbiz_inventory;
create policy "Users update own FinBiz inventory"
  on public.finbiz_inventory for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists "Users delete own FinBiz inventory" on public.finbiz_inventory;
create policy "Users delete own FinBiz inventory"
  on public.finbiz_inventory for delete to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "Users read own FinBiz finance" on public.finbiz_finance;
create policy "Users read own FinBiz finance"
  on public.finbiz_finance for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "Users create own FinBiz finance" on public.finbiz_finance;
create policy "Users create own FinBiz finance"
  on public.finbiz_finance for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists "Users update own FinBiz finance" on public.finbiz_finance;
create policy "Users update own FinBiz finance"
  on public.finbiz_finance for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists "Users delete own FinBiz finance" on public.finbiz_finance;
create policy "Users delete own FinBiz finance"
  on public.finbiz_finance for delete to authenticated
  using (user_id = (select auth.uid()));

create or replace function public.protect_finbiz_profile_identity()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.id is distinct from old.id
    or new.email is distinct from old.email
    or new.username is distinct from old.username
    or new.role is distinct from old.role then
    raise exception 'Profile identity and role are managed by the server';
  end if;
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists protect_finbiz_profile_identity
  on public.finbiz_profiles;
create trigger protect_finbiz_profile_identity
  before update on public.finbiz_profiles
  for each row execute function public.protect_finbiz_profile_identity();

create or replace function public.create_finbiz_user_data()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.finbiz_profiles (id, email, full_name, username)
  values (
    new.id,
    coalesce(new.email, ''),
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    split_part(coalesce(new.email, ''), '@', 1)
  )
  on conflict (id) do nothing;

  insert into public.finbiz_inventory (user_id)
  values (new.id)
  on conflict (user_id) do nothing;

  insert into public.finbiz_finance (user_id)
  values (new.id)
  on conflict (user_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_finbiz
  on auth.users;
create trigger on_auth_user_created_finbiz
  after insert on auth.users
  for each row execute function public.create_finbiz_user_data();

insert into public.finbiz_finance (user_id)
select id from auth.users
on conflict (user_id) do nothing;

grant select, update on public.finbiz_profiles to authenticated;
grant select, insert, update, delete on public.finbiz_inventory to authenticated;
grant select, insert, update, delete on public.finbiz_finance to authenticated;

create or replace function public.import_finbiz_workspace(
  p_business_profile jsonb,
  p_products jsonb,
  p_stock_movements jsonb,
  p_finance jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  importing_user_id uuid := auth.uid();
begin
  if importing_user_id is null then
    raise exception 'Authentication is required for importing FinBiz data'
      using errcode = '28000';
  end if;
  if jsonb_typeof(p_business_profile) <> 'object'
    or jsonb_typeof(p_products) <> 'array'
    or jsonb_typeof(p_stock_movements) <> 'array'
    or jsonb_typeof(p_finance) <> 'object' then
    raise exception 'The imported FinBiz workspace has an invalid shape'
      using errcode = '22023';
  end if;

  update public.finbiz_profiles
  set business_profile = p_business_profile
  where id = importing_user_id;
  if not found then
    raise exception 'FinBiz profile is not provisioned'
      using errcode = 'P0002';
  end if;

  update public.finbiz_inventory
  set products = p_products,
      stock_movements = p_stock_movements,
      updated_at = now()
  where user_id = importing_user_id;
  if not found then
    raise exception 'FinBiz inventory is not provisioned'
      using errcode = 'P0002';
  end if;

  update public.finbiz_finance
  set data = p_finance,
      initialized = true,
      updated_at = now()
  where user_id = importing_user_id;
  if not found then
    raise exception 'FinBiz finance data is not provisioned'
      using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.import_finbiz_workspace(jsonb, jsonb, jsonb, jsonb)
  from public, anon;
grant execute on function public.import_finbiz_workspace(jsonb, jsonb, jsonb, jsonb)
  to authenticated;

notify pgrst, 'reload schema';
