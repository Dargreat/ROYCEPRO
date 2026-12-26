-- Royce: choose pick-up or Royce tasker delivery when ordering. Safe to run more than once.
-- Run after update_shop.sql (choose "Run without RLS").

insert into public.admin_settings(key, value) values ('delivery_task_fee', '3000') on conflict (key) do nothing;

alter table public.orders add column if not exists delivery_task_id uuid references public.tasks(id) on delete set null;
alter table public.orders add column if not exists fulfil text not null default 'pickup';
alter table public.orders add column if not exists task_fee integer not null default 0;
alter table public.orders drop constraint if exists orders_fulfil_check;
alter table public.orders add constraint orders_fulfil_check check (fulfil in ('pickup', 'royce'));

-- an earlier draft had a "post later" button; the choice is now made at checkout
drop function if exists public.post_order_delivery(uuid);

-- the fixed price buyers see at checkout
create or replace function public.delivery_task_fee() returns integer
language sql stable security definer set search_path = public as
$$ select coalesce((select value::integer from public.admin_settings where key = 'delivery_task_fee'), 3000) $$;

-- internal: creates the pick-up and delivery task for a paid Royce-delivery order (not callable from the app)
create or replace function public.create_delivery_task(o public.orders) returns uuid
language plpgsql security definer set search_path = public as $$
declare fst public.order_items; ls public.listings; sp public.profiles; n integer; tid uuid; item_txt text; pick_area text; drop_area text; ttl text;
begin
  select * into fst from public.order_items where order_id = o.id order by id limit 1;
  select count(*) into n from public.order_items where order_id = o.id;
  select * into ls from public.listings where id = fst.listing_id;
  select * into sp from public.profiles where id = o.seller_id;
  ttl := 'Deliver: ' || left(fst.title, 60) || case when n > 1 then ' +' || (n - 1) || ' more' else '' end;
  item_txt := (select string_agg(title || ' x' || qty, ', ') from public.order_items where order_id = o.id);
  pick_area := coalesce(nullif(ls.city, ''), '') || case when ls.state <> '' then ', ' || ls.state else '' end;
  drop_area := o.city || ', ' || o.state;
  insert into public.tasks(customer_id, title, description, category, budget, due_at, location, state, city,
                           priority, requirements, tags, milestones, status)
  values (o.buyer_id, ttl,
    'Pick up and deliver an item bought on Royce Marketplace.' || E'\n\n' ||
    'Item: ' || item_txt || E'\n' ||
    'Pick up from: ' || coalesce(sp.full_name, 'the seller') || ' in ' || pick_area || E'\n' ||
    'Deliver to: ' || o.buyer_name || ' in ' || drop_area || E'\n' ||
    'Order #' || upper(left(o.id::text, 8)) || E'\n\n' ||
    'The exact pick-up and drop-off addresses and phone numbers are shared in the task chat once you accept. Hand the item over only to the buyer.',
    'Deliveries', o.task_fee, now() + interval '48 hours',
    left('Pick-up: ' || pick_area || ' to Drop-off: ' || drop_area, 200), coalesce(ls.state, ''), coalesce(ls.city, ''),
    'Medium',
    array['Photo of the item when you collect it', 'Hand over only to the buyer', 'Photo of the item at hand-over'],
    array['order-delivery'],
    array['Collect the item from the seller', 'Deliver it to the buyer'],
    'open')
  returning id into tid;
  return tid;
end $$;

-- place an order: now with the pick-up / Royce delivery choice (replaces the older 8-argument version)
drop function if exists public.place_order(jsonb,text,text,text,text,text,text,text);
create or replace function public.place_order(p_items jsonb, p_method text, p_name text, p_phone text, p_address text, p_state text, p_city text, p_note text default '', p_fulfil text default 'pickup')
returns uuid language plpgsql security definer set search_path = public as $$
declare it jsonb; l public.listings; oid uuid; seller uuid; sub int := 0; dfee int := 0; pct numeric; fee int := 0; n int := 0; q int; tfee int := 0;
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
  if coalesce(p_fulfil, 'pickup') not in ('pickup', 'royce') then raise exception 'Choose pick-up or Royce delivery'; end if;
  if p_fulfil = 'royce' then
    p_method := 'escrow'; -- Royce delivery is always paid through Royce, even when the seller only offers pay on delivery
    if (select role from public.profiles where id = auth.uid()) <> 'user' then raise exception 'Use a customer account to order Royce delivery'; end if;
    tfee := public.delivery_task_fee();
  end if;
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
    if p_method = 'escrow' and not l.allow_escrow and coalesce(p_fulfil, 'pickup') <> 'royce' then raise exception '% does not accept escrow payment', l.title; end if;
    if p_method = 'cod' and not l.allow_cod then raise exception '% is not available as pay on delivery', l.title; end if;
    update public.listings set stock = stock - q, updated_at = now() where id = l.id;
    insert into public.order_items(order_id, listing_id, title, price, qty, image) values (oid, l.id, l.title, l.price, q, coalesce(l.images[1], ''));
    sub := sub + l.price * q; dfee := greatest(dfee, l.delivery_fee); n := n + 1;
  end loop;
  pct := case when p_method = 'escrow' then least(greatest(coalesce(nullif(public.setting('product_fee_pct', '10'), '')::numeric, 10), 0), 50) else 0 end;
  fee := round(sub * pct / 100.0);
  update public.orders set seller_id = seller, subtotal = sub, delivery_fee = 0, task_fee = tfee, fulfil = coalesce(p_fulfil, 'pickup'), total = sub + tfee, fee_pct = pct, fee_amount = fee, seller_net = sub - fee where id = oid;
  insert into public.order_events(order_id, actor_id, kind, note) values (oid, auth.uid(), 'placed', case when p_method = 'escrow' then 'Order placed, waiting for payment' else 'Order placed, pay on delivery' end || case when p_fulfil = 'royce' then '. Delivery by a Royce tasker' else '. Pick-up or delivery arranged with the seller' end);
  if p_method = 'cod' then
    perform public.notify(seller, 'info', 'New order', 'You have a new pay-on-delivery order.', 'sell:' || oid);
  end if;
  perform public.notify(auth.uid(), 'info', case when p_method = 'escrow' then 'Complete your payment' else 'Order placed' end,
    case when p_method = 'escrow' then 'Pay now so the seller can send your order. Your money is held until you confirm delivery.' else 'The seller will contact you. Pay when it arrives.' end, 'my-orders:' || oid);
  return oid;
end $$;

-- TEST payment for escrow orders. Replace with a Paystack/Flutterwave webhook in production.
-- For Royce-delivery orders the delivery task is posted the moment the payment lands.
create or replace function public.pay_order(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders; tid uuid;
begin
  select * into o from public.orders where id = p_order for update;
  if not found or o.buyer_id <> auth.uid() then raise exception 'This is not your order'; end if;
  if o.payment_method <> 'escrow' or o.status <> 'awaiting_payment' then raise exception 'This order does not need payment'; end if;
  update public.orders set status = 'processing', payment_status = 'held', paid_at = now(), updated_at = now() where id = p_order;
  insert into public.order_events(order_id, actor_id, kind, note) values (p_order, auth.uid(), 'paid', 'Payment received and held in escrow (test mode, no real money moved)');
  if o.fulfil = 'royce' then
    tid := public.create_delivery_task(o);
    update public.orders set delivery_task_id = tid where id = p_order;
    insert into public.order_events(order_id, actor_id, kind, note) values (p_order, auth.uid(), 'delivery_task', 'Delivery task posted for a Royce tasker');
    perform public.notify(o.seller_id, 'info', 'Paid order, Royce delivery', 'A Royce tasker will collect this order from you. Have it packed and ready, then hand it to the tasker.', 'sell:' || p_order);
  else
    perform public.notify(o.seller_id, 'info', 'Paid order to send', 'A buyer has paid into escrow. The buyer will collect it or contact you to arrange delivery.', 'sell:' || p_order);
  end if;
end $$;

-- when the delivery task is confirmed complete, Royce pays the seller automatically (escrow released)
create or replace function public.release_on_delivery_complete() returns trigger
language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  if new.status = 'completed' and old.status <> 'completed' then
    select * into o from public.orders where delivery_task_id = new.id for update;
    if found and o.payment_status = 'held' and o.status in ('processing', 'shipped', 'delivered') then
      update public.orders set status = 'completed', payment_status = 'released', completed_at = now(), updated_at = now() where id = o.id;
      insert into public.order_events(order_id, actor_id, kind, note) values (o.id, new.customer_id, 'auto_release', 'Delivery confirmed, payment released to the seller automatically');
      perform public.notify(o.seller_id, 'info', 'You have been paid', 'The delivery was confirmed. Your earnings for the order were released.', 'sell:' || o.id);
    end if;
  end if;
  return new;
end $$;
drop trigger if exists release_on_delivery_complete on public.tasks;
create trigger release_on_delivery_complete after update of status on public.tasks for each row execute function public.release_on_delivery_complete();

-- either side can open a chat about an order
create or replace function public.start_order_chat(p_order uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare o public.orders; lid uuid; cid uuid;
begin
  select * into o from public.orders where id = p_order;
  if not found or auth.uid() is null or auth.uid() not in (o.buyer_id, o.seller_id) then raise exception 'Not allowed'; end if;
  if public.is_banned() then raise exception 'Your account is suspended'; end if;
  select listing_id into lid from public.order_items where order_id = o.id order by id limit 1;
  insert into public.conversations(listing_id, customer_id, tasker_id) values (lid, o.buyer_id, o.seller_id) on conflict do nothing;
  select id into cid from public.conversations where listing_id = lid and customer_id = o.buyer_id and tasker_id = o.seller_id;
  return cid;
end $$;

-- cancelling an order also cancels its open delivery task; once a tasker has accepted, only an admin can cancel
create or replace function public.orders_cancel_delivery() returns trigger
language plpgsql security definer set search_path = public as $$
declare t public.tasks;
begin
  if new.status = 'cancelled' and old.status <> 'cancelled' and new.delivery_task_id is not null then
    select * into t from public.tasks where id = new.delivery_task_id;
    if t.id is not null and t.status in ('in_progress', 'awaiting_confirmation') and not public.is_admin() then
      raise exception 'A tasker has already accepted the delivery, so this order cannot be cancelled here. Contact support.';
    end if;
    update public.tasks set status = 'cancelled' where id = new.delivery_task_id and status in ('open', 'in_progress', 'awaiting_confirmation');
  end if;
  return new;
end $$;
drop trigger if exists orders_cancel_delivery on public.orders;
create trigger orders_cancel_delivery before update on public.orders for each row execute function public.orders_cancel_delivery();

-- allow the admin to change the delivery price
create or replace function public.admin_set_setting(p_key text, p_value text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  if p_key in ('kyc_required_tasker', 'kyc_required_customer', 'kyc_required_seller', 'open_signup') then
    if p_value not in ('true', 'false') then raise exception 'Invalid setting'; end if;
  elsif p_key = 'product_fee_pct' then
    if p_value !~ '^[0-9]{1,2}(\.[0-9])?$' or p_value::numeric > 50 then raise exception 'The fee must be between 0 and 50 percent'; end if;
  elsif p_key = 'delivery_task_fee' then
    if p_value !~ '^[0-9]{3,6}$' or p_value::integer < 500 or p_value::integer > 100000 then raise exception 'The delivery price must be between 500 and 100000 naira'; end if;
  else raise exception 'Invalid setting'; end if;
  insert into public.admin_settings(key, value) values (p_key, p_value) on conflict (key) do update set value = excluded.value;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'setting', 'setting', p_key, p_key || ' = ' || p_value);
end $$;

revoke all on function public.create_delivery_task(public.orders) from public, anon, authenticated;
revoke all on function public.delivery_task_fee(), public.place_order(jsonb,text,text,text,text,text,text,text,text), public.pay_order(uuid), public.start_order_chat(uuid), public.admin_set_setting(text,text) from public, anon;
grant execute on function public.delivery_task_fee(), public.place_order(jsonb,text,text,text,text,text,text,text,text), public.pay_order(uuid), public.start_order_chat(uuid), public.admin_set_setting(text,text) to authenticated;
