-- UniShoping Seller Centre: additive database setup.
-- Run this in Supabase SQL Editor for project Marketplace store.
-- This does not delete or rewrite existing buyer data.

alter table public.businesses
  add column if not exists owner_id uuid references auth.users(id) on delete set null,
  add column if not exists seller_status text not null default 'pending';

do $$ begin
  alter table public.businesses add constraint businesses_seller_status_check
    check (seller_status in ('pending','approved','rejected'));
exception when duplicate_object then null; end $$;

create unique index if not exists businesses_one_shop_per_owner
  on public.businesses(owner_id) where owner_id is not null;

create table if not exists public.seller_applications (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete cascade,
  business_name text not null,
  business_type text not null,
  phone text not null,
  location text not null,
  description text not null,
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists seller_applications_status_idx
  on public.seller_applications(status, created_at desc);

-- Explicit Data API privileges; row access remains controlled by RLS below.
grant select, insert, update on public.seller_applications to authenticated;
grant select on public.businesses to authenticated;
grant select, insert, update, delete on public.products to authenticated;

alter table public.seller_applications enable row level security;

drop policy if exists "Sellers read own application" on public.seller_applications;
create policy "Sellers read own application"
  on public.seller_applications for select to authenticated
  using ((select auth.uid()) = owner_id);

drop policy if exists "Sellers submit own application" on public.seller_applications;
create policy "Sellers submit own application"
  on public.seller_applications for insert to authenticated
  with check ((select auth.uid()) = owner_id and status = 'pending');

drop policy if exists "Sellers resubmit rejected application" on public.seller_applications;
create policy "Sellers resubmit rejected application"
  on public.seller_applications for update to authenticated
  using ((select auth.uid()) = owner_id and status = 'rejected')
  with check ((select auth.uid()) = owner_id and status = 'pending');

drop policy if exists "Sellers read own business" on public.businesses;
create policy "Sellers read own business"
  on public.businesses for select to authenticated
  using ((select auth.uid()) = owner_id);

-- Product read policy for the owner includes inactive products in Seller Centre.
drop policy if exists "Sellers read own products" on public.products;
create policy "Sellers read own products"
  on public.products for select to authenticated
  using (exists (
    select 1 from public.businesses b
    where b.id = products.business_id
      and b.owner_id = (select auth.uid())
      and b.seller_status = 'approved'
  ));

drop policy if exists "Sellers insert own products" on public.products;
create policy "Sellers insert own products"
  on public.products for insert to authenticated
  with check (exists (
    select 1 from public.businesses b
    where b.id = products.business_id
      and b.owner_id = (select auth.uid())
      and b.seller_status = 'approved'
  ));

drop policy if exists "Sellers update own products" on public.products;
create policy "Sellers update own products"
  on public.products for update to authenticated
  using (exists (
    select 1 from public.businesses b
    where b.id = products.business_id
      and b.owner_id = (select auth.uid())
      and b.seller_status = 'approved'
  ))
  with check (exists (
    select 1 from public.businesses b
    where b.id = products.business_id
      and b.owner_id = (select auth.uid())
      and b.seller_status = 'approved'
  ));

drop policy if exists "Sellers delete own products" on public.products;
create policy "Sellers delete own products"
  on public.products for delete to authenticated
  using (exists (
    select 1 from public.businesses b
    where b.id = products.business_id
      and b.owner_id = (select auth.uid())
      and b.seller_status = 'approved'
  ));

-- Public image bucket for seller product photos; each seller can write only in their own UID folder.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('unishoping-seller-products', 'unishoping-seller-products', true, 5242880,
        array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "Public can view seller product images" on storage.objects;
create policy "Public can view seller product images"
  on storage.objects for select to anon, authenticated
  using (bucket_id = 'unishoping-seller-products');

drop policy if exists "Sellers upload own product images" on storage.objects;
create policy "Sellers upload own product images"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'unishoping-seller-products'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Sellers update own product images" on storage.objects;
create policy "Sellers update own product images"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'unishoping-seller-products'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'unishoping-seller-products'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Sellers delete own product images" on storage.objects;
create policy "Sellers delete own product images"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'unishoping-seller-products'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- Admin approval is a manual trusted action until the Admin app is built:
-- 1) Review seller_applications.
-- 2) Create the business row with owner_id = application.owner_id,
--    seller_status = 'approved', is_active = true, and the approved details.
-- 3) Update seller_applications.status to 'approved'.
-- Never allow sellers to approve themselves or expose service_role keys in the browser.

-- REVIEW / APPROVAL WORKFLOW (run manually from the trusted Supabase SQL Editor).
-- First inspect applications:
-- select id, owner_id, business_name, business_type, phone, location, description, status, created_at
-- from public.seller_applications where status = 'pending' order by created_at;
--
-- To approve ONE reviewed application, replace the UUID below and run this block.
-- Only a trusted platform administrator should approve sellers.
-- do $
-- declare target_owner uuid := 'REPLACE-WITH-SELLER-USER-UUID';
-- declare application_row public.seller_applications%rowtype;
-- begin
--   select * into application_row
--   from public.seller_applications
--   where owner_id = target_owner and status = 'pending'
--   for update;
--   if not found then raise exception 'No pending seller application for this user'; end if;
--   insert into public.businesses(owner_id, name, description, location, is_active, seller_status)
--   values(application_row.owner_id, application_row.business_name,
--          application_row.description, application_row.location, true, 'approved')
--   on conflict (owner_id) where owner_id is not null
--   do update set name = excluded.name, description = excluded.description,
--                 location = excluded.location, is_active = true, seller_status = 'approved';
--   update public.seller_applications
--   set status = 'approved', review_note = null, updated_at = now()
--   where owner_id = target_owner;
-- end $;

