alter table public.products
  add column if not exists product_type text not null default 'standard';

alter table public.products
  drop constraint if exists products_product_type_check;

alter table public.products
  add constraint products_product_type_check
  check (product_type in ('standard', 'mixed_carton'));

create table if not exists public.product_components (
  id                    uuid          primary key default gen_random_uuid(),
  company_id            uuid          not null references public.companies (id) on delete cascade,
  product_id            uuid          not null,
  component_product_id  uuid          not null,
  unit_id               uuid          not null,
  quantity              numeric(15,4) not null,
  created_at            timestamptz   not null default now(),
  updated_at            timestamptz   not null default now(),

  constraint product_components_product_fk
    foreign key (product_id, company_id)
    references public.products (id, company_id)
    on delete cascade,

  constraint product_components_component_fk
    foreign key (component_product_id, company_id)
    references public.products (id, company_id)
    on delete restrict,

  constraint product_components_unit_fk
    foreign key (unit_id, company_id)
    references public.units (id, company_id)
    on delete restrict,

  constraint product_components_quantity_positive
    check (quantity > 0),

  constraint product_components_unique
    unique (product_id, component_product_id, unit_id)
);

create index if not exists idx_product_components_company
  on public.product_components (company_id);

create index if not exists idx_product_components_product
  on public.product_components (product_id);

create index if not exists idx_product_components_component
  on public.product_components (component_product_id);

drop trigger if exists trg_product_components_set_updated_at
  on public.product_components;

create trigger trg_product_components_set_updated_at
before update on public.product_components
for each row
execute function public.set_updated_at();

alter table public.product_components enable row level security;

drop policy if exists "product_components_select_company_member"
  on public.product_components;

create policy "product_components_select_company_member"
on public.product_components
for select
to authenticated
using (public.is_company_member(company_id));

drop policy if exists "product_components_insert_company_manager"
  on public.product_components;

create policy "product_components_insert_company_manager"
on public.product_components
for insert
to authenticated
with check (
  public.has_company_role(company_id, array['owner', 'admin', 'manager'])
);

drop policy if exists "product_components_update_company_manager"
  on public.product_components;

create policy "product_components_update_company_manager"
on public.product_components
for update
to authenticated
using (
  public.has_company_role(company_id, array['owner', 'admin', 'manager'])
)
with check (
  public.has_company_role(company_id, array['owner', 'admin', 'manager'])
);

drop policy if exists "product_components_delete_company_manager"
  on public.product_components;

create policy "product_components_delete_company_manager"
on public.product_components
for delete
to authenticated
using (
  public.has_company_role(company_id, array['owner', 'admin', 'manager'])
);

create table if not exists public.sale_item_components (
  id                    uuid          primary key default gen_random_uuid(),
  company_id            uuid          not null references public.companies (id) on delete cascade,
  sale_item_id          uuid          not null references public.sale_items (id) on delete cascade,
  component_product_id  uuid          not null,
  unit_id               uuid          not null,
  quantity              numeric(15,4) not null,
  conversion_factor     numeric(15,6) not null,
  unit_cost             numeric(15,4) not null default 0,
  unit_price            numeric(15,4) not null default 0,
  created_at            timestamptz   not null default now(),

  constraint sale_item_components_component_fk
    foreign key (component_product_id, company_id)
    references public.products (id, company_id)
    on delete restrict,

  constraint sale_item_components_unit_fk
    foreign key (unit_id, company_id)
    references public.units (id, company_id)
    on delete restrict,

  constraint sale_item_components_quantity_positive
    check (quantity > 0),

  constraint sale_item_components_factor_positive
    check (conversion_factor > 0),

  constraint sale_item_components_unique
    unique (sale_item_id, component_product_id, unit_id)
);

create index if not exists idx_sale_item_components_company
  on public.sale_item_components (company_id);

create index if not exists idx_sale_item_components_item
  on public.sale_item_components (sale_item_id);

create index if not exists idx_sale_item_components_component
  on public.sale_item_components (component_product_id);

alter table public.sale_item_components enable row level security;

drop policy if exists "sale_item_components_select_company_member"
  on public.sale_item_components;

create policy "sale_item_components_select_company_member"
on public.sale_item_components
for select
to authenticated
using (public.is_company_member(company_id));

drop policy if exists "sale_item_components_insert_company_staff"
  on public.sale_item_components;

create policy "sale_item_components_insert_company_staff"
on public.sale_item_components
for insert
to authenticated
with check (
  public.has_company_role(company_id, array['owner', 'admin', 'manager', 'cashier'])
       and public.has_permission(company_id, 'sales.create')
);

drop policy if exists "sale_item_components_delete_company_staff"
  on public.sale_item_components;

create policy "sale_item_components_delete_company_staff"
on public.sale_item_components
for delete
to authenticated
using (
  public.has_company_role(company_id, array['owner', 'admin', 'manager'])
       and public.has_permission(company_id, 'sales.edit')
);
