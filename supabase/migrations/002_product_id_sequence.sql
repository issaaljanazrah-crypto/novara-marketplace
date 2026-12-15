-- NOVARA: ensure product IDs are generated when suppliers submit listings.
-- Safe for an existing bigint id column with or without an existing sequence.
create sequence if not exists public.products_id_seq;

alter sequence public.products_id_seq
  owned by public.products.id;

alter table public.products
  alter column id set default nextval('public.products_id_seq'::regclass);

select setval(
  'public.products_id_seq'::regclass,
  coalesce((select max(id) from public.products), 1),
  exists(select 1 from public.products)
);
