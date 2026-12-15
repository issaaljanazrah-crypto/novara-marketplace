-- NOVARA migration 003: secure admin roles and moderation
-- Run once in Supabase SQL Editor.
create table if not exists public.novara_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.novara_admins enable row level security;

-- No client-side insert/update/delete policies: only a trusted project owner
-- can assign administrators through the Supabase SQL Editor.
create or replace function public.is_novara_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.novara_admins a
    where a.user_id = (select auth.uid())
  );
$$;

revoke all on function public.is_novara_admin() from public;
grant execute on function public.is_novara_admin() to authenticated;

drop policy if exists "NOVARA admins can read all products" on public.products;
create policy "NOVARA admins can read all products"
on public.products for select
to authenticated
using (public.is_novara_admin());

drop policy if exists "NOVARA admins can moderate products" on public.products;
create policy "NOVARA admins can moderate products"
on public.products for update
to authenticated
using (public.is_novara_admin())
with check (public.is_novara_admin());

drop policy if exists "NOVARA admins can read supplier applications" on public.supplier_applications;
create policy "NOVARA admins can read supplier applications"
on public.supplier_applications for select
to authenticated
using (public.is_novara_admin());

drop policy if exists "NOVARA admins can update supplier applications" on public.supplier_applications;
create policy "NOVARA admins can update supplier applications"
on public.supplier_applications for update
to authenticated
using (public.is_novara_admin())
with check (public.is_novara_admin());
