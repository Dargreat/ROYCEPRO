-- Royce Marketplace (v1): listings, cart orders, escrow or pay-on-delivery per listing, reviews, disputes.
-- Run AFTER update_admin.sql and update_kyc.sql. Safe to run more than once. Choose "Run without RLS".
-- NOTE: escrow uses a TEST payment (pay_order) so no real money moves. Replace pay_order with a Paystack/Flutterwave
-- webhook (server side) before taking real payments. See README.

create table if not exists public.admin_settings (key text primary key, value text not null);
insert into public.admin_settings(key, value) values ('product_fee_pct', '10'), ('kyc_required_seller', 'true') on conflict (key) do nothing;

create table if not exists public.listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 3 and 120),
  description text not null default '' check (char_length(description) <= 4000),
  category text not null check (char_length(category) between 2 and 40),
  price integer not null check (price >= 100 and price <= 100000000),
  stock integer not null default 1 check (stock >= 0 and stock <= 100000),
  condition text not null default 'new' check (condition in ('new','used')),
  images text[] not null default '{}' check (cardinality(images) <= 5),
  state text not null default '',
  city text not null default '',
  delivery_fee integer not null default 0 check (delivery_fee >= 0 and delivery_fee <= 1000000),
  allow_escrow boolean not null default true,
  allow_cod boolean not null default false,
  status text not null default 'active' check (status in ('active','paused','removed','deleted')),
  removed_reason text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint listings_pay_option check (allow_escrow or allow_cod)
);
create index if not exists listings_status_idx on public.listings(status, created_at desc);
create index if not exists listings_state_idx on public.listings(state);
create index if not exists listings_seller_idx on public.listings(seller_id);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  seller_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'processing' check (status in ('awaiting_payment','processing','shipped','delivered','completed','cancelled','disputed')),
  payment_method text not null check (payment_method in ('escrow','cod')),
  payment_status text not null default 'unpaid' check (payment_status in ('unpaid','held','released','refunded','cod_due','cod_paid')),
  subtotal integer not null,
  delivery_fee integer not null default 0,
  total integer not null,
  fee_pct numeric not null default 0,
  fee_amount integer not null default 0,
  seller_net integer not null default 0,
  buyer_name text not null,
  buyer_phone text not null,
  address text not null,
  state text not null default '',
  city text not null default '',
  note text not null default '',
  tracking_note text not null default '',
  cancel_reason text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  paid_at timestamptz, shipped_at timestamptz, delivered_at timestamptz, completed_at timestamptz
);
create index if not exists orders_buyer_idx on public.orders(buyer_id, created_at desc);
create index if not exists orders_seller_idx on public.orders(seller_id, created_at desc);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  listing_id uuid references public.listings(id) on delete set null,
  title text not null,
  price integer not null,
  qty integer not null check (qty >= 1),
  image text not null default ''
);
create index if not exists order_items_order_idx on public.order_items(order_id);

create table if not exists public.order_events (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  actor_id uuid,
  kind text not null,
  note text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists order_events_order_idx on public.order_events(order_id, created_at);

create table if not exists public.order_reviews (
  order_id uuid primary key references public.orders(id) on delete cascade,
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  seller_id uuid not null references public.profiles(id) on delete cascade,
  rating integer not null check (rating between 1 and 5),
  comment text not null default '' check (char_length(comment) <= 500),
  created_at timestamptz not null default now()
);
create index if not exists order_reviews_seller_idx on public.order_reviews(seller_id);

-- chat about a listing uses the same conversations as tasks
alter table public.conversations alter column task_id drop not null;
alter table public.conversations add column if not exists listing_id uuid references public.listings(id) on delete cascade;
create unique index if not exists conversations_listing_uq on public.conversations(listing_id, customer_id, tasker_id) where listing_id is not null;

-- row level security
alter table public.listings enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.order_events enable row level security;
alter table public.order_reviews enable row level security;

drop policy if exists "anyone sees active listings" on public.listings;
create policy "anyone sees active listings" on public.listings for select to anon using (status = 'active');
drop policy if exists "signed in sees listings" on public.listings;
create policy "signed in sees listings" on public.listings for select to authenticated using (status = 'active' or seller_id = auth.uid() or public.is_admin());
drop policy if exists "orders for the two people" on public.orders;
create policy "orders for the two people" on public.orders for select to authenticated using (auth.uid() in (buyer_id, seller_id) or public.is_admin());
drop policy if exists "items for the two people" on public.order_items;
create policy "items for the two people" on public.order_items for select to authenticated using (exists (select 1 from public.orders o where o.id = order_id and (auth.uid() in (o.buyer_id, o.seller_id) or public.is_admin())));
drop policy if exists "events for the two people" on public.order_events;
create policy "events for the two people" on public.order_events for select to authenticated using (exists (select 1 from public.orders o where o.id = order_id and (auth.uid() in (o.buyer_id, o.seller_id) or public.is_admin())));
drop policy if exists "reviews are public" on public.order_reviews;
create policy "reviews are public" on public.order_reviews for select to anon, authenticated using (true);

grant select on public.listings, public.order_reviews to anon;
grant select on public.listings, public.orders, public.order_items, public.order_events, public.order_reviews to authenticated;
revoke insert, update, delete on public.listings, public.orders, public.order_items, public.order_events, public.order_reviews from anon, authenticated;

-- public bucket for listing pictures, sellers write only to their own folder
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('listings', 'listings', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "listing pictures are public" on storage.objects;
create policy "listing pictures are public" on storage.objects for select to anon, authenticated using (bucket_id = 'listings');
drop policy if exists "sellers upload own pictures" on storage.objects;
create policy "sellers upload own pictures" on storage.objects for insert to authenticated with check (bucket_id = 'listings' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "sellers delete own pictures" on storage.objects;
create policy "sellers delete own pictures" on storage.objects for delete to authenticated using (bucket_id = 'listings' and (storage.foldername(name))[1] = auth.uid()::text);

-- helper: read a number/text setting
create or replace function public.setting(p_key text, p_default text) returns text language sql stable security definer set search_path = public as
$$ select coalesce((select value from public.admin_settings where key = p_key), p_default) $$;
grant execute on function public.setting(text, text) to authenticated, anon;

-- create or edit a listing
create or replace function public.upsert_listing(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare lid uuid := nullif(p->>'id', '')::uuid; l public.listings; imgs text[]; i text;
        v_title text := trim(coalesce(p->>'title', '')); v_price int; v_stock int; v_fee int;
        v_esc boolean := coalesce((p->>'allow_escrow')::boolean, false); v_cod boolean := coalesce((p->>'allow_cod')::boolean, false);
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if public.is_banned() then raise exception 'Your account is suspended'; end if;
  if public.setting('kyc_required_seller', 'true') = 'true' and public.my_kyc() <> 'approved' then
    raise exception 'Verify your identity first (Profile Settings, Verification) before you sell';
  end if;
  if char_length(v_title) < 3 then raise exception 'Give the item a name (at least 3 letters)'; end if;
  begin v_price := (p->>'price')::int; exception when others then raise exception 'Enter a valid price'; end;
  if v_price is null or v_price < 100 then raise exception 'The price must be at least 100 naira'; end if;
  begin v_stock := coalesce((p->>'stock')::int, 1); exception when others then raise exception 'Enter a valid stock number'; end;
  if v_stock < 0 then raise exception 'Stock cannot be negative'; end if;
  begin v_fee := coalesce((p->>'delivery_fee')::int, 0); exception when others then raise exception 'Enter a valid delivery fee'; end;
  if not (v_esc or v_cod) then raise exception 'Choose at least one way to get paid (escrow or pay on delivery)'; end if;
  if coalesce(p->>'state', '') = '' or char_length(trim(coalesce(p->>'city', ''))) < 2 then raise exception 'Choose the state and city the item is in'; end if;
  imgs := coalesce(array(select jsonb_array_elements_text(coalesce(p->'images', '[]'::jsonb))), '{}');
  if cardinality(imgs) > 5 then raise exception 'You can add up to 5 pictures'; end if;
  if cardinality(imgs) < 1 then raise exception 'Add at least one picture'; end if;
  foreach i in array imgs loop if i !~* '^https://[^\s<>"'']+$' then raise exception 'Invalid picture link'; end if; end loop;
  if lid is null then
    insert into public.listings(seller_id, title, description, category, price, stock, condition, images, state, city, delivery_fee, allow_escrow, allow_cod)
      values (auth.uid(), v_title, left(coalesce(p->>'description', ''), 4000), left(trim(coalesce(p->>'category', 'Other')), 40), v_price, v_stock,
              case when p->>'condition' = 'used' then 'used' else 'new' end, imgs, p->>'state', left(trim(p->>'city'), 60), v_fee, v_esc, v_cod)
      returning id into lid;
  else
    select * into l from public.listings where id = lid for update;
    if not found or l.seller_id <> auth.uid() then raise exception 'This is not your listing'; end if;
    if l.status in ('removed', 'deleted') then raise exception 'This listing was removed'; end if;
    update public.listings set title = v_title, description = left(coalesce(p->>'description', ''), 4000), category = left(trim(coalesce(p->>'category', 'Other')), 40), price = v_price, stock = v_stock,
      condition = case when p->>'condition' = 'used' then 'used' else 'new' end, images = imgs, state = p->>'state', city = left(trim(p->>'city'), 60), delivery_fee = v_fee,
      allow_escrow = v_esc, allow_cod = v_cod, updated_at = now() where id = lid;
  end if;
  return lid;
end $$;

create or replace function public.set_listing_status(p_id uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare l public.listings;
begin
  select * into l from public.listings where id = p_id for update;
  if not found or l.seller_id <> auth.uid() then raise exception 'This is not your listing'; end if;
  if l.status in ('removed', 'deleted') then raise exception 'This listing was removed'; end if;
  if p_status not in ('active', 'paused', 'deleted') then raise exception 'Invalid status'; end if;
  update public.listings set status = p_status, updated_at = now() where id = p_id;
end $$;

-- message the seller about a listing
create or replace function public.start_product_chat(p_listing uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare l public.listings; cid uuid;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if public.is_banned() then raise exception 'Your account is suspended'; end if;
  select * into l from public.listings where id = p_listing and status = 'active';
  if not found then raise exception 'This item is no longer available'; end if;
  if l.seller_id = auth.uid() then raise exception 'This is your own listing'; end if;
  insert into public.conversations(listing_id, customer_id, tasker_id) values (l.id, auth.uid(), l.seller_id) on conflict do nothing;
  select id into cid from public.conversations where listing_id = l.id and customer_id = auth.uid() and tasker_id = l.seller_id;
  return cid;
end $$;

-- place one order with one seller (the app splits a cart by seller)
create or replace function public.place_order(p_items jsonb, p_method text, p_name text, p_phone text, p_address text, p_state text, p_city text, p_note text default '')
returns uuid language plpgsql security definer set search_path = public as $$
declare it jsonb; l public.listings; oid uuid; seller uuid; sub int := 0; dfee int := 0; pct numeric; fee int := 0; n int := 0; q int;
        ids uuid[]; phone text := regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g');
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if public.is_banned() then raise exception 'Your account is suspended'; end if;
  if public.kyc_required('user') and public.my_kyc() <> 'approved' then raise exception 'Verify your identity first (Profile Settings, Verification)'; end if;
  if p_method not in ('escrow', 'cod') then raise exception 'Choose how you want to pay'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'Enter the name of the person receiving the item'; end if;
  if char_length(phone) < 10 or char_length(phone) > 15 then raise exception 'Enter a valid phone number'; end if;
  if char_length(trim(coalesce(p_address, ''))) < 5 then raise exception 'Enter the delivery address'; end if;
  if coalesce(p_state, '') = '' or char_length(trim(coalesce(p_city, ''))) < 2 then raise exception 'Choose the delivery state and city'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 or jsonb_array_length(p_items) > 20 then raise exception 'Your cart is empty'; end if;
  select array_agg((x->>'id')::uuid order by (x->>'id')::uuid) into ids from jsonb_array_elements(p_items) x;
  if (select count(distinct v) from unnest(ids) v) <> cardinality(ids) then raise exception 'An item is in the cart twice'; end if;
  perform 1 from public.listings where id = any(ids) order by id for update;
  insert into public.orders(buyer_id, seller_id, payment_method, subtotal, total, buyer_name, buyer_phone, address, state, city, note, status, payment_status)
    values (auth.uid(), auth.uid(), p_method, 0, 0, trim(p_name), phone, trim(p_address), p_state, trim(p_city), left(coalesce(p_note, ''), 300),
            case when p_method = 'escrow' then 'awaiting_payment' else 'processing' end, case when p_method = 'escrow' then 'unpaid' else 'cod_due' end)
    returning id into oid;
  for it in select * from jsonb_array_elements(p_items) loop
    select * into l from public.listings where id = (it->>'id')::uuid;
    if not found or l.status <> 'active' then raise exception 'An item in your cart is no longer available'; end if;
    if seller is null then seller := l.seller_id; elsif seller <> l.seller_id then raise exception 'Order items from one seller at a time'; end if;
    if l.seller_id = auth.uid() then raise exception 'You cannot buy your own listing'; end if;
    q := coalesce((it->>'qty')::int, 1);
    if q < 1 then raise exception 'Invalid quantity'; end if;
    if q > l.stock then raise exception '% has only % left', l.title, l.stock; end if;
    if p_method = 'escrow' and not l.allow_escrow then raise exception '% does not accept escrow payment', l.title; end if;
    if p_method = 'cod' and not l.allow_cod then raise exception '% is not available as pay on delivery', l.title; end if;
    update public.listings set stock = stock - q, updated_at = now() where id = l.id;
    insert into public.order_items(order_id, listing_id, title, price, qty, image) values (oid, l.id, l.title, l.price, q, coalesce(l.images[1], ''));
    sub := sub + l.price * q; dfee := greatest(dfee, l.delivery_fee); n := n + 1;
  end loop;
  pct := case when p_method = 'escrow' then least(greatest(coalesce(nullif(public.setting('product_fee_pct', '10'), '')::numeric, 10), 0), 50) else 0 end;
  fee := round(sub * pct / 100.0);
  update public.orders set seller_id = seller, subtotal = sub, delivery_fee = dfee, total = sub + dfee, fee_pct = pct, fee_amount = fee, seller_net = sub + dfee - fee where id = oid;
  insert into public.order_events(order_id, actor_id, kind, note) values (oid, auth.uid(), 'placed', case when p_method = 'escrow' then 'Order placed, waiting for payment' else 'Order placed, pay on delivery' end);
  if p_method = 'cod' then
    perform public.notify(seller, 'info', 'New order', 'You have a new pay-on-delivery order.', 'sell:' || oid);
  end if;
  perform public.notify(auth.uid(), 'info', case when p_method = 'escrow' then 'Complete your payment' else 'Order placed' end,
    case when p_method = 'escrow' then 'Pay now so the seller can send your order. Your money is held until you confirm delivery.' else 'The seller will contact you. Pay when it arrives.' end, 'my-orders:' || oid);
  return oid;
end $$;

-- TEST payment for escrow orders. Replace with a Paystack/Flutterwave webhook in production.
create or replace function public.pay_order(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  select * into o from public.orders where id = p_order for update;
  if not found or o.buyer_id <> auth.uid() then raise exception 'This is not your order'; end if;
  if o.payment_method <> 'escrow' or o.status <> 'awaiting_payment' then raise exception 'This order does not need payment'; end if;
  update public.orders set status = 'processing', payment_status = 'held', paid_at = now(), updated_at = now() where id = p_order;
  insert into public.order_events(order_id, actor_id, kind, note) values (p_order, auth.uid(), 'paid', 'Payment received and held in escrow (test mode, no real money moved)');
  perform public.notify(o.seller_id, 'info', 'Paid order to send', 'A buyer has paid into escrow. Pack and ship the order.', 'sell:' || p_order);
end $$;

create or replace function public.restock_order(p_order uuid) returns void
language sql security definer set search_path = public as
$$ update public.listings l set stock = l.stock + oi.qty, updated_at = now() from public.order_items oi where oi.order_id = p_order and oi.listing_id = l.id $$;

create or replace function public.order_action(p_order uuid, p_action text, p_note text default '') returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders; me uuid := auth.uid(); buyer boolean; seller boolean; nt text := left(trim(coalesce(p_note, '')), 300);
begin
  if me is null then raise exception 'Not signed in'; end if;
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'Order not found'; end if;
  buyer := o.buyer_id = me; seller := o.seller_id = me;
  if not (buyer or seller) then raise exception 'Not allowed'; end if;
  if public.is_banned() then raise exception 'Your account is suspended'; end if;

  if p_action = 'ship' then
    if not seller or o.status <> 'processing' then raise exception 'You can ship a paid or accepted order only'; end if;
    update public.orders set status = 'shipped', shipped_at = now(), tracking_note = nt, updated_at = now() where id = p_order;
    perform public.notify(o.buyer_id, 'info', 'Your order is on its way', coalesce(nullif(nt, ''), 'The seller has sent your order.'), 'my-orders:' || p_order);
  elsif p_action = 'deliver' then
    if not seller or o.status <> 'shipped' then raise exception 'Mark it shipped first'; end if;
    update public.orders set status = 'delivered', delivered_at = now(), updated_at = now() where id = p_order;
    perform public.notify(o.buyer_id, 'info', 'Order delivered', 'Please confirm that you received it.', 'my-orders:' || p_order);
  elsif p_action = 'complete' then
    if not seller or o.payment_method <> 'cod' or o.status not in ('shipped', 'delivered') then raise exception 'Only a pay-on-delivery order that was handed over can be completed this way'; end if;
    update public.orders set status = 'completed', payment_status = 'cod_paid', completed_at = now(), delivered_at = coalesce(delivered_at, now()), updated_at = now() where id = p_order;
    perform public.notify(o.buyer_id, 'info', 'Order completed', 'Thank you. You can now rate the seller.', 'my-orders:' || p_order);
  elsif p_action = 'confirm' then
    if not buyer or o.status not in ('shipped', 'delivered') then raise exception 'You can confirm once the order is on its way'; end if;
    update public.orders set status = 'completed', completed_at = now(), delivered_at = coalesce(delivered_at, now()), updated_at = now(),
      payment_status = case when payment_method = 'escrow' then 'released' else 'cod_paid' end where id = p_order;
    perform public.notify(o.seller_id, 'info', case when o.payment_method = 'escrow' then 'Payment released' else 'Order completed' end,
      case when o.payment_method = 'escrow' then 'The buyer confirmed delivery. Your earnings are ready.' else 'The buyer confirmed delivery.' end, 'sell:' || p_order);
  elsif p_action = 'cancel' then
    if o.status not in ('awaiting_payment', 'processing') then raise exception 'It is too late to cancel. Open a dispute if there is a problem'; end if;
    if char_length(nt) < 3 and seller then raise exception 'Tell the buyer why you are cancelling'; end if;
    perform public.restock_order(p_order);
    update public.orders set status = 'cancelled', cancel_reason = nt, updated_at = now(),
      payment_status = case when payment_status = 'held' then 'refunded' else payment_status end where id = p_order;
    perform public.notify(case when buyer then o.seller_id else o.buyer_id end, 'info', 'Order cancelled', coalesce(nullif(nt, ''), 'The order was cancelled.'), case when buyer then 'sell:' else 'my-orders:' end || p_order);
  elsif p_action = 'dispute' then
    if not buyer or o.status not in ('shipped', 'delivered') or o.payment_status <> 'held' then raise exception 'You can open a dispute on a paid order that is on its way or delivered'; end if;
    if char_length(nt) < 5 then raise exception 'Describe what went wrong'; end if;
    update public.orders set status = 'disputed', updated_at = now() where id = p_order;
    perform public.notify(o.seller_id, 'info', 'A buyer opened a dispute', 'Royce will review the order. The payment stays in escrow.', 'sell:' || p_order);
  else
    raise exception 'Unknown action';
  end if;
  insert into public.order_events(order_id, actor_id, kind, note) values (p_order, me, p_action, nt);
end $$;

-- admin decides held money
create or replace function public.admin_order_action(p_order uuid, p_action text, p_note text) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders; nt text := left(trim(coalesce(p_note, '')), 300);
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  if char_length(nt) < 3 then raise exception 'Write a note explaining the decision'; end if;
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'Order not found'; end if;
  if p_action = 'release' then
    if o.payment_status <> 'held' then raise exception 'There is no escrow money to release on this order'; end if;
    update public.orders set status = 'completed', payment_status = 'released', completed_at = now(), updated_at = now() where id = p_order;
  elsif p_action = 'refund' then
    if o.payment_status <> 'held' then raise exception 'There is no escrow money to refund on this order'; end if;
    if o.status in ('awaiting_payment', 'processing') then perform public.restock_order(p_order); end if;
    update public.orders set status = 'cancelled', payment_status = 'refunded', cancel_reason = nt, updated_at = now() where id = p_order;
  elsif p_action = 'cancel' then
    if o.status in ('completed', 'cancelled') or o.payment_status = 'held' then raise exception 'Use refund or release for an order that has money in escrow'; end if;
    perform public.restock_order(p_order);
    update public.orders set status = 'cancelled', cancel_reason = nt, updated_at = now() where id = p_order;
  else raise exception 'Unknown action'; end if;
  insert into public.order_events(order_id, actor_id, kind, note) values (p_order, auth.uid(), 'admin_' || p_action, nt);
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'order_' || p_action, 'order', p_order::text, nt);
  perform public.notify(o.buyer_id, 'info', 'Royce reviewed your order', nt, 'my-orders:' || p_order);
  perform public.notify(o.seller_id, 'info', 'Royce reviewed an order', nt, 'sell:' || p_order);
end $$;

create or replace function public.admin_set_listing(p_id uuid, p_action text, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare l public.listings;
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  select * into l from public.listings where id = p_id for update;
  if not found then raise exception 'Listing not found'; end if;
  if p_action = 'remove' then
    if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Give a reason'; end if;
    update public.listings set status = 'removed', removed_reason = left(trim(p_reason), 300), updated_at = now() where id = p_id;
    perform public.notify(l.seller_id, 'info', 'A listing was removed', l.title || ': ' || left(trim(p_reason), 200), 'sell');
  elsif p_action = 'restore' then
    update public.listings set status = 'active', removed_reason = '', updated_at = now() where id = p_id;
    perform public.notify(l.seller_id, 'info', 'A listing was restored', l.title, 'sell');
  else raise exception 'Unknown action'; end if;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'listing_' || p_action, 'listing', p_id::text, left(coalesce(p_reason, ''), 300));
end $$;

create or replace function public.submit_order_review(p_order uuid, p_rating int, p_comment text default '') returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  select * into o from public.orders where id = p_order;
  if not found or o.buyer_id <> auth.uid() then raise exception 'This is not your order'; end if;
  if o.status <> 'completed' then raise exception 'You can rate the seller once the order is completed'; end if;
  if p_rating < 1 or p_rating > 5 then raise exception 'Choose 1 to 5 stars'; end if;
  insert into public.order_reviews(order_id, buyer_id, seller_id, rating, comment) values (p_order, o.buyer_id, o.seller_id, p_rating, left(trim(coalesce(p_comment, '')), 500));
  perform public.notify(o.seller_id, 'info', 'New review', p_rating || ' star' || case when p_rating = 1 then '' else 's' end || ' from a buyer', 'sell:' || p_order);
exception when unique_violation then raise exception 'You already rated this order';
end $$;

-- settings the admin can change (replaces the earlier version to allow the shop settings)
create or replace function public.admin_set_setting(p_key text, p_value text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  if p_key in ('kyc_required_tasker', 'kyc_required_customer', 'kyc_required_seller', 'open_signup') then
    if p_value not in ('true', 'false') then raise exception 'Invalid setting'; end if;
  elsif p_key = 'product_fee_pct' then
    if p_value !~ '^[0-9]{1,2}(\.[0-9])?$' or p_value::numeric > 50 then raise exception 'The fee must be between 0 and 50 percent'; end if;
  else raise exception 'Invalid setting'; end if;
  insert into public.admin_settings(key, value) values (p_key, p_value) on conflict (key) do update set value = excluded.value;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'setting', 'setting', p_key, p_key || ' = ' || p_value);
end $$;

revoke all on function public.upsert_listing(jsonb), public.set_listing_status(uuid,text), public.start_product_chat(uuid), public.place_order(jsonb,text,text,text,text,text,text,text),
  public.pay_order(uuid), public.order_action(uuid,text,text), public.admin_order_action(uuid,text,text), public.admin_set_listing(uuid,text,text), public.submit_order_review(uuid,int,text),
  public.restock_order(uuid), public.admin_set_setting(text,text) from public, anon;
grant execute on function public.upsert_listing(jsonb), public.set_listing_status(uuid,text), public.start_product_chat(uuid), public.place_order(jsonb,text,text,text,text,text,text,text),
  public.pay_order(uuid), public.order_action(uuid,text,text), public.admin_order_action(uuid,text,text), public.admin_set_listing(uuid,text,text), public.submit_order_review(uuid,int,text),
  public.admin_set_setting(text,text) to authenticated;
