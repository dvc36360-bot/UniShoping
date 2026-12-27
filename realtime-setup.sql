-- UniShoping: enable realtime updates for Buyer, Seller and Admin.
-- Safe to run more than once. RLS still controls which rows each signed-in user can receive.

begin;

-- Add the marketplace tables used by live screens to Supabase Realtime.
do $$
declare t text;
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    raise exception 'The supabase_realtime publication does not exist in this project.';
  end if;

  foreach t in array array[
    'businesses',
    'products',
    'orders',
    'order_items',
    'notifications',
    'seller_order_views',
    'order_delivery_addresses',
    'marketplace_terms_acceptances'
  ]
  loop
    if to_regclass(format('public.%I', t)) is not null
       and not exists (
         select 1 from pg_publication_tables
         where pubname = 'supabase_realtime'
           and schemaname = 'public'
           and tablename = t
       ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Use narrowly scoped SECURITY DEFINER checks to avoid recursive RLS joins
-- between orders and order_items. These functions only return a yes/no result.
create or replace function public.realtime_is_buyer_order(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.orders o
    where o.id = p_order_id
      and o.customer_id = (select auth.uid())
  );
$$;

create or replace function public.realtime_is_seller_order(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.order_items oi
    join public.products p on p.id = oi.product_id
    join public.businesses b on b.id = p.business_id
    where oi.order_id = p_order_id
      and b.owner_id = (select auth.uid())
  );
$$;

revoke all on function public.realtime_is_buyer_order(uuid) from public, anon;
revoke all on function public.realtime_is_seller_order(uuid) from public, anon;
grant execute on function public.realtime_is_buyer_order(uuid) to authenticated;
grant execute on function public.realtime_is_seller_order(uuid) to authenticated;

grant select on public.businesses, public.products, public.orders,
  public.order_items, public.notifications, public.seller_order_views,
  public.order_delivery_addresses, public.marketplace_terms_acceptances to authenticated;

-- Buyers and assigned sellers receive only their own order events.
alter table public.orders enable row level security;
drop policy if exists "Buyer realtime reads own orders" on public.orders;
create policy "Buyer realtime reads own orders"
on public.orders for select to authenticated
using (public.realtime_is_buyer_order(id));

drop policy if exists "Seller realtime reads own orders" on public.orders;
create policy "Seller realtime reads own orders"
on public.orders for select to authenticated
using (public.realtime_is_seller_order(id));

alter table public.order_items enable row level security;
drop policy if exists "Buyer realtime reads own order items" on public.order_items;
create policy "Buyer realtime reads own order items"
on public.order_items for select to authenticated
using (public.realtime_is_buyer_order(order_id));

drop policy if exists "Seller realtime reads own order items" on public.order_items;
create policy "Seller realtime reads own order items"
on public.order_items for select to authenticated
using (public.realtime_is_seller_order(order_id));

-- Buyers receive a live event when a seller views their order.
alter table public.seller_order_views enable row level security;
grant select on public.seller_order_views to authenticated;
drop policy if exists "Buyer realtime reads own seller order views" on public.seller_order_views;
create policy "Buyer realtime reads own seller order views"
on public.seller_order_views for select to authenticated
using (public.realtime_is_buyer_order(order_id));

-- Admin realtime access is limited to accounts recognised by the existing private.is_platform_admin() check.
grant select on public.businesses, public.products, public.orders,
  public.order_items, public.marketplace_terms_acceptances to authenticated;

drop policy if exists "Admin realtime reads businesses" on public.businesses;
create policy "Admin realtime reads businesses"
on public.businesses for select to authenticated
using ((select private.is_platform_admin()));

drop policy if exists "Admin realtime reads products" on public.products;
create policy "Admin realtime reads products"
on public.products for select to authenticated
using ((select private.is_platform_admin()));

drop policy if exists "Admin realtime reads orders" on public.orders;
create policy "Admin realtime reads orders"
on public.orders for select to authenticated
using ((select private.is_platform_admin()));

drop policy if exists "Admin realtime reads order items" on public.order_items;
create policy "Admin realtime reads order items"
on public.order_items for select to authenticated
using ((select private.is_platform_admin()));

alter table public.marketplace_terms_acceptances enable row level security;
grant select on public.marketplace_terms_acceptances to authenticated;
drop policy if exists "Admin realtime reads terms acceptances" on public.marketplace_terms_acceptances;
create policy "Admin realtime reads terms acceptances"
on public.marketplace_terms_acceptances for select to authenticated
using ((select private.is_platform_admin()));

commit;
