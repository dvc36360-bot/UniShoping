-- UniShoping Buyer database starter. Run in Supabase SQL Editor.
create extension if not exists pgcrypto;
create table if not exists public.customer_profiles(id uuid primary key references auth.users(id) on delete cascade,full_name text,phone text,created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table if not exists public.businesses(id uuid primary key default gen_random_uuid(),name text not null,logo_url text,description text,location text,rating numeric(3,2),is_verified boolean not null default false,is_active boolean not null default true,created_at timestamptz not null default now());
create table if not exists public.products(id uuid primary key default gen_random_uuid(),business_id uuid not null references public.businesses(id) on delete cascade,name text not null,brand text,description text,price numeric(12,2) not null check(price>=0),image_url text,rating numeric(3,2),fulfilment text not null default 'Collection & delivery',stock integer check(stock is null or stock>=0),is_active boolean not null default true,created_at timestamptz not null default now());
create table if not exists public.orders(id uuid primary key default gen_random_uuid(),customer_id uuid not null references auth.users(id),status text not null default 'received',payment_status text not null default 'pending',product_subtotal numeric(12,2) not null default 0 check(product_subtotal>=0),created_at timestamptz not null default now());
create table if not exists public.notifications(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,title text not null,message text,is_read boolean not null default false,created_at timestamptz not null default now());
create index if not exists products_business_idx on public.products(business_id);
create index if not exists orders_customer_idx on public.orders(customer_id);
create index if not exists notifications_user_idx on public.notifications(user_id);
alter table public.customer_profiles enable row level security;alter table public.businesses enable row level security;alter table public.products enable row level security;alter table public.orders enable row level security;alter table public.notifications enable row level security;
drop policy if exists "Public read active businesses" on public.businesses;create policy "Public read active businesses" on public.businesses for select to anon,authenticated using(is_active=true);
drop policy if exists "Public read active products" on public.products;create policy "Public read active products" on public.products for select to anon,authenticated using(is_active=true and exists(select 1 from public.businesses b where b.id=business_id and b.is_active=true));
drop policy if exists "Read own customer profile" on public.customer_profiles;create policy "Read own customer profile" on public.customer_profiles for select to authenticated using(id=auth.uid());
drop policy if exists "Insert own customer profile" on public.customer_profiles;create policy "Insert own customer profile" on public.customer_profiles for insert to authenticated with check(id=auth.uid());
drop policy if exists "Update own customer profile" on public.customer_profiles;create policy "Update own customer profile" on public.customer_profiles for update to authenticated using(id=auth.uid()) with check(id=auth.uid());
drop policy if exists "Read own orders" on public.orders;create policy "Read own orders" on public.orders for select to authenticated using(customer_id=auth.uid());
drop policy if exists "Read own notifications" on public.notifications;create policy "Read own notifications" on public.notifications for select to authenticated using(user_id=auth.uid());
drop policy if exists "Mark own notifications read" on public.notifications;create policy "Mark own notifications read" on public.notifications for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
-- No browser insert policy for orders. A secure server-side payment webhook/Edge Function must create orders after payment verification.


-- Buyer Terms acceptance tracking (required by the Buyer app).
alter table public.customer_profiles add column if not exists terms_version text;
alter table public.customer_profiles add column if not exists terms_accepted_at timestamptz;
