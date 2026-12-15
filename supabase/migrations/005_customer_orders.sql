-- Sava Cava migration 005: secure order requests (no payment processing)
alter table public.orders
  add column if not exists shipping_name text,
  add column if not exists shipping_phone text,
  add column if not exists shipping_address text,
  add column if not exists shipping_city text,
  add column if not exists shipping_country text,
  add column if not exists shipping_status text not null default 'not_booked';

alter table public.orders enable row level security;
alter table public.order_items enable row level security;

drop policy if exists "Buyers can read their own orders" on public.orders;
create policy "Buyers can read their own orders"
on public.orders for select to authenticated
using (buyer_id = (select auth.uid()) or public.is_novara_admin());

drop policy if exists "Buyers can read their own order items" on public.order_items;
create policy "Buyers can read their own order items"
on public.order_items for select to authenticated
using (
  exists (
    select 1 from public.orders o
    where o.id = order_items.order_id
      and (o.buyer_id = (select auth.uid()) or public.is_novara_admin())
  )
);

create or replace function public.create_customer_order(
  p_items jsonb,
  p_shipping_name text,
  p_shipping_phone text,
  p_shipping_address text,
  p_shipping_city text,
  p_shipping_country text
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_buyer uuid := auth.uid();
  v_order_id bigint;
  v_total numeric(12,2) := 0;
  v_item jsonb;
  v_product_id bigint;
  v_quantity integer;
  v_price numeric(12,2);
begin
  if v_buyer is null then
    raise exception 'يجب تسجيل الدخول لإرسال الطلب';
  end if;
  if jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) < 1
     or jsonb_array_length(p_items) > 30 then
    raise exception 'قائمة المنتجات غير صالحة';
  end if;
  if length(trim(coalesce(p_shipping_name,''))) < 2
     or length(trim(coalesce(p_shipping_phone,''))) < 5
     or length(trim(coalesce(p_shipping_address,''))) < 5
     or length(trim(coalesce(p_shipping_city,''))) < 2
     or length(trim(coalesce(p_shipping_country,''))) < 2 then
    raise exception 'يرجى إكمال بيانات التوصيل';
  end if;

  for v_item in select value from jsonb_array_elements(p_items)
  loop
    v_product_id := (v_item->>'product_id')::bigint;
    v_quantity := (v_item->>'quantity')::integer;
    if v_quantity < 1 or v_quantity > 50 then
      raise exception 'كمية المنتج غير صالحة';
    end if;
    select p.price into v_price
    from public.products p
    where p.id = v_product_id and p.status = 'approved';
    if not found then
      raise exception 'أحد المنتجات لم يعد متاحاً';
    end if;
    v_total := v_total + (v_price * v_quantity);
  end loop;

  insert into public.orders
    (buyer_id, total, status, shipping_name, shipping_phone,
     shipping_address, shipping_city, shipping_country, shipping_status)
  values
    (v_buyer, v_total, 'pending', trim(p_shipping_name), trim(p_shipping_phone),
     trim(p_shipping_address), trim(p_shipping_city), trim(p_shipping_country), 'not_booked')
  returning id into v_order_id;

  for v_item in select value from jsonb_array_elements(p_items)
  loop
    v_product_id := (v_item->>'product_id')::bigint;
    v_quantity := (v_item->>'quantity')::integer;
    select p.price into v_price
    from public.products p
    where p.id = v_product_id and p.status = 'approved';
    insert into public.order_items (order_id, product_id, quantity, unit_price)
    values (v_order_id, v_product_id, v_quantity, v_price);
  end loop;

  return v_order_id;
end;
$$;

revoke all on function public.create_customer_order(jsonb,text,text,text,text,text) from public;
grant execute on function public.create_customer_order(jsonb,text,text,text,text,text) to authenticated;
