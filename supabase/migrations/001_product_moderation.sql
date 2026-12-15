-- NOVARA: product moderation foundation
-- Run once in Supabase SQL Editor. Public visitors can only read approved products.
-- Supplier authentication and admin approval are intentionally not enabled yet.

alter table public.products
  add column if not exists status text not null default 'pending',
  add column if not exists supplier_name text,
  add column if not exists cost numeric(12,2),
  add column if not exists icon text default '📦';

alter table public.products
  drop constraint if exists products_status_check;

alter table public.products
  add constraint products_status_check
  check (status in ('pending', 'approved', 'rejected'));

alter table public.products enable row level security;

do $$
declare p record;
begin
  for p in
    select policyname
    from pg_policies
    where schemaname = 'public' and tablename = 'products'
  loop
    execute format('drop policy if exists %I on public.products', p.policyname);
  end loop;
end $$;

create policy "Public can view approved products"
on public.products
for select
to anon, authenticated
using (status = 'approved');

create policy "Sellers can insert their own pending products"
on public.products
for insert
to authenticated
with check (seller_id = auth.uid() and status = 'pending');

create policy "Sellers can update their own pending products"
on public.products
for update
to authenticated
using (seller_id = auth.uid() and status = 'pending')
with check (seller_id = auth.uid() and status = 'pending');

create policy "Sellers can delete their own pending products"
on public.products
for delete
to authenticated
using (seller_id = auth.uid() and status = 'pending');

-- Supplier applications remain public-insert only; no public read or moderation access.
