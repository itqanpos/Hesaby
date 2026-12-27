alter table public.products
  add column if not exists carton_capacity integer not null default 0;

alter table public.products
  drop constraint if exists products_carton_capacity_range;

alter table public.products
  add constraint products_carton_capacity_range
  check (carton_capacity >= 0 and carton_capacity <= 500);
