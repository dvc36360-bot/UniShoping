-- UniShoping self-service seller profiles and immutable terms acceptance records.
-- Run once in Supabase SQL Editor for Marketplace store.

alter table public.businesses
  add column if not exists phone text,
  add column if not exists business_type text,
  add column if not exists maps_url text;

-- New self-service shops are immediately publishable; owners remain restricted by RLS.
alter table public.businesses alter column seller_status set default 'approved';

create table if not exists public.marketplace_terms_acceptances (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  app_role text not null check (app_role in ('buyer','seller')),
  terms_version text not null,
  terms_text text not null,
  accepted_at timestamptz not null default now(),
  unique (user_id, app_role, terms_version)
);

alter table public.marketplace_terms_acceptances enable row level security;
grant select, insert on public.marketplace_terms_acceptances to authenticated;

drop policy if exists "Users read own terms acceptance" on public.marketplace_terms_acceptances;
create policy "Users read own terms acceptance"
on public.marketplace_terms_acceptances for select to authenticated
using ((select auth.uid()) = user_id);

drop policy if exists "Users accept terms once" on public.marketplace_terms_acceptances;
create policy "Users accept terms once"
on public.marketplace_terms_acceptances for insert to authenticated
with check ((select auth.uid()) = user_id);

-- No UPDATE or DELETE policy: acceptance evidence is append-only for the account owner.
-- Seller owns their own shop and may create/edit it without a review application.
drop policy if exists "Sellers create own business" on public.businesses;
create policy "Sellers create own business"
on public.businesses for insert to authenticated
with check ((select auth.uid()) = owner_id and seller_status = 'approved');

drop policy if exists "Sellers update own business" on public.businesses;
create policy "Sellers update own business"
on public.businesses for update to authenticated
using ((select auth.uid()) = owner_id)
with check ((select auth.uid()) = owner_id);

-- Allow owners to manage their products without an application/approval step.
drop policy if exists "Seller owners read own products" on public.products;
create policy "Seller owners read own products"
on public.products for select to authenticated
using (exists (select 1 from public.businesses b
  where b.id = products.business_id and b.owner_id = (select auth.uid())));

drop policy if exists "Seller owners insert own products" on public.products;
create policy "Seller owners insert own products"
on public.products for insert to authenticated
with check (exists (select 1 from public.businesses b
  where b.id = products.business_id and b.owner_id = (select auth.uid())));

drop policy if exists "Seller owners update own products" on public.products;
create policy "Seller owners update own products"
on public.products for update to authenticated
using (exists (select 1 from public.businesses b
  where b.id = products.business_id and b.owner_id = (select auth.uid())))
with check (exists (select 1 from public.businesses b
  where b.id = products.business_id and b.owner_id = (select auth.uid())));

drop policy if exists "Seller owners delete own products" on public.products;
create policy "Seller owners delete own products"
on public.products for delete to authenticated
using (exists (select 1 from public.businesses b
  where b.id = products.business_id and b.owner_id = (select auth.uid())));

-- Admin audit query:
-- select user_id, app_role, terms_version, accepted_at, terms_text
-- from public.marketplace_terms_acceptances order by accepted_at desc;
