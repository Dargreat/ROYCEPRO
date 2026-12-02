-- =====================================================================
-- Royce backend for Supabase
-- Run once: Supabase dashboard > SQL Editor > New query > paste > Run.
-- Safe to run again: it drops and recreates the Royce tables first.
-- WARNING: re-running deletes all Royce data (tasks, messages, reviews...).
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------- clean slate (Royce objects only) ----------
drop table if exists public.support_tickets cascade;
drop table if exists public.reports cascade;
drop table if exists public.reviews cascade;
drop table if exists public.notifications cascade;
drop table if exists public.progress_updates cascade;
drop table if exists public.messages cascade;
drop table if exists public.conversations cascade;
drop table if exists public.applications cascade;
drop table if exists public.tasks cascade;
drop table if exists public.profile_private cascade;
drop table if exists public.profiles cascade;

-- ---------- tables ----------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'user' check (role in ('user','tasker')),
  full_name text not null default '',
  location text not null default '',
  bio text not null default '',
  skills text[] not null default '{}',
  avatar_url text,
  available boolean not null default true,
  verified boolean not null default false,      -- set to true from the dashboard after you check a tasker
  rating_avg numeric(3,2) not null default 0,
  review_count integer not null default 0,
  completed_count integer not null default 0,
  created_at timestamptz not null default now()
);

-- email, phone and bank details are private to the owner
create table public.profile_private (
  id uuid primary key references public.profiles(id) on delete cascade,
  email text,
  phone text,
  payout_account text not null default '',
  notif_prefs jsonb not null default '{"push":true,"email":true,"sms":false,"promo":false}'::jsonb
);

create table public.tasks (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  tasker_id uuid references public.profiles(id) on delete set null,
  title text not null check (char_length(title) between 3 and 120),
  description text not null check (char_length(description) between 3 and 4000),
  category text not null,
  budget integer not null check (budget > 0 and budget <= 100000000),
  due_at timestamptz not null,
  location text not null check (char_length(location) between 2 and 200),
  priority text not null default 'Medium' check (priority in ('Low','Medium','High')),
  requirements text[] not null default '{}',
  tags text[] not null default '{}',
  milestones text[] not null default '{}' check (coalesce(array_length(milestones, 1), 0) <= 8),
  image_url text,
  status text not null default 'open'
    check (status in ('open','in_progress','awaiting_confirmation','completed','cancelled')),
  applicant_count integer not null default 0,
  created_at timestamptz not null default now(),
  completed_at timestamptz
);
create index tasks_status_created_idx on public.tasks (status, created_at desc);
create index tasks_customer_idx on public.tasks (customer_id);
create index tasks_tasker_idx on public.tasks (tasker_id);

create table public.applications (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(id) on delete cascade,
  tasker_id uuid not null references public.profiles(id) on delete cascade,
  proposal text not null default '' check (char_length(proposal) <= 200),
  eta text not null default '',
  status text not null default 'pending' check (status in ('pending','shortlisted','selected','rejected')),
  created_at timestamptz not null default now(),
  unique (task_id, tasker_id)
);
create index applications_task_idx on public.applications (task_id);
create index applications_tasker_idx on public.applications (tasker_id);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete cascade,
  tasker_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (task_id, customer_id, tasker_id)
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index messages_conv_idx on public.messages (conversation_id, created_at);

create table public.progress_updates (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('accepted','started','midway','picked_up','on_the_way','arriving','completed','milestone')),
  milestone integer,
  note text not null default '',
  image_url text,
  created_at timestamptz not null default now()
);
create index progress_task_idx on public.progress_updates (task_id, created_at);
create unique index progress_one_per_milestone on public.progress_updates (task_id, milestone) where kind = 'milestone';

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(id) on delete cascade,
  reviewer_id uuid not null references public.profiles(id) on delete cascade,
  reviewee_id uuid not null references public.profiles(id) on delete cascade,
  rating integer not null check (rating between 1 and 5),
  comment text not null default '' check (char_length(comment) <= 500),
  created_at timestamptz not null default now(),
  unique (task_id, reviewer_id)
);
create index reviews_reviewee_idx on public.reviews (reviewee_id, created_at desc);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null default 'info',
  title text not null,
  body text not null default '',
  link text not null default '',
  read boolean not null default false,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(id) on delete cascade,
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reason text not null default '',
  created_at timestamptz not null default now()
);

create table public.support_tickets (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles(id) on delete set null,
  email text not null,
  topic text not null default '',
  message text not null check (char_length(message) between 5 and 4000),
  created_at timestamptz not null default now()
);

-- ---------- helpers ----------
create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid()
$$;

-- creates a notification; only called from other functions/triggers below
create or replace function public.notify(p_user uuid, p_type text, p_title text, p_body text, p_link text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_user is null then return; end if;
  insert into public.notifications(user_id, type, title, body, link) values (p_user, p_type, p_title, p_body, p_link);
end $$;
revoke all on function public.notify(uuid, text, text, text, text) from public, anon, authenticated;

-- ---------- new user -> profile ----------
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare r text := coalesce(new.raw_user_meta_data->>'role', 'user');
begin
  if r not in ('user','tasker') then r := 'user'; end if;
  insert into public.profiles(id, role, full_name)
    values (new.id, r, left(coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', ''), 80));
  insert into public.profile_private(id, email, phone)
    values (new.id, new.email, left(coalesce(new.raw_user_meta_data->>'phone', ''), 30));
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- guards: stop clients editing protected columns ----------
create or replace function public.guard_profile_update() returns trigger
language plpgsql as $$
begin
  if current_user = 'authenticated' then
    new.id := old.id;
    new.role := old.role;
    new.verified := old.verified;
    new.rating_avg := old.rating_avg;
    new.review_count := old.review_count;
    new.completed_count := old.completed_count;
    new.created_at := old.created_at;
  end if;
  return new;
end $$;
create trigger guard_profile_update before update on public.profiles
  for each row execute function public.guard_profile_update();

create or replace function public.guard_task_update() returns trigger
language plpgsql as $$
begin
  if current_user = 'authenticated' then
    new.customer_id := old.customer_id;
    new.tasker_id := old.tasker_id;
    new.applicant_count := old.applicant_count;
    new.created_at := old.created_at;
    new.completed_at := old.completed_at;
    if new.status <> old.status and not (old.status = 'open' and new.status = 'cancelled') then
      new.status := old.status;
    end if;
    if old.status <> 'open' then   -- details are locked once a tasker has accepted
      new.title := old.title; new.description := old.description; new.budget := old.budget;
      new.category := old.category; new.due_at := old.due_at; new.location := old.location;
      new.milestones := old.milestones; new.requirements := old.requirements;
    end if;
  end if;
  return new;
end $$;
create trigger guard_task_update before update on public.tasks
  for each row execute function public.guard_task_update();

create or replace function public.guard_application_update() returns trigger
language plpgsql as $$
begin
  if current_user = 'authenticated' then
    new.task_id := old.task_id;
    new.tasker_id := old.tasker_id;
    new.proposal := old.proposal;
    new.eta := old.eta;
    new.created_at := old.created_at;
    if new.status not in ('pending','shortlisted') or old.status in ('selected','rejected') then
      new.status := old.status;      -- choosing a tasker goes through select_tasker()
    end if;
  end if;
  return new;
end $$;
create trigger guard_application_update before update on public.applications
  for each row execute function public.guard_application_update();

-- ---------- triggers ----------
create or replace function public.on_application_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare t public.tasks; who text;
begin
  select * into t from public.tasks where id = new.task_id;
  select full_name into who from public.profiles where id = new.tasker_id;
  update public.tasks set applicant_count = applicant_count + 1 where id = new.task_id;
  perform public.notify(t.customer_id, 'application', coalesce(nullif(who,''),'A tasker') || ' applied to your task', t.title, 'applications:' || t.id);
  return new;
end $$;
create trigger on_application_insert after insert on public.applications
  for each row execute function public.on_application_insert();

create or replace function public.on_application_delete() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.tasks set applicant_count = greatest(applicant_count - 1, 0) where id = old.task_id;
  return old;
end $$;
create trigger on_application_delete after delete on public.applications
  for each row execute function public.on_application_delete();

create or replace function public.on_message_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare c public.conversations; other uuid; who text;
begin
  select * into c from public.conversations where id = new.conversation_id;
  other := case when new.sender_id = c.customer_id then c.tasker_id else c.customer_id end;
  select full_name into who from public.profiles where id = new.sender_id;
  perform public.notify(other, 'message', 'New message from ' || coalesce(nullif(who,''),'someone'), left(new.body, 120), 'messages:' || c.id);
  return new;
end $$;
create trigger on_message_insert after insert on public.messages
  for each row execute function public.on_message_insert();

create or replace function public.on_review_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.profiles p set
    rating_avg = coalesce((select round(avg(rating)::numeric, 2) from public.reviews where reviewee_id = new.reviewee_id), 0),
    review_count = (select count(*) from public.reviews where reviewee_id = new.reviewee_id)
  where p.id = new.reviewee_id;
  perform public.notify(new.reviewee_id, 'review', 'You got a ' || new.rating || '-star review', left(new.comment, 120), 'reviews');
  return new;
end $$;
create trigger on_review_insert after insert on public.reviews
  for each row execute function public.on_review_insert();

-- ---------- actions (called from the site with supabase.rpc) ----------
create or replace function public.select_tasker(p_application_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare a public.applications; t public.tasks; cid uuid;
begin
  select * into a from public.applications where id = p_application_id;
  if not found then raise exception 'Application not found'; end if;
  select * into t from public.tasks where id = a.task_id;
  if t.customer_id <> auth.uid() then raise exception 'Only the task owner can choose a tasker'; end if;
  if t.status <> 'open' then raise exception 'This task already has a tasker'; end if;

  update public.applications set status = 'selected' where id = a.id;
  update public.applications set status = 'rejected' where task_id = t.id and id <> a.id;
  update public.tasks set status = 'in_progress', tasker_id = a.tasker_id where id = t.id;
  insert into public.progress_updates(task_id, author_id, kind, note) values (t.id, a.tasker_id, 'accepted', 'Task accepted');
  insert into public.conversations(task_id, customer_id, tasker_id) values (t.id, t.customer_id, a.tasker_id)
    on conflict (task_id, customer_id, tasker_id) do nothing;
  select id into cid from public.conversations where task_id = t.id and customer_id = t.customer_id and tasker_id = a.tasker_id;
  perform public.notify(a.tasker_id, 'selected', 'You were chosen for a task', t.title, 'progress');
  perform public.notify(x.tasker_id, 'rejected', 'Another tasker was chosen', t.title, 'new-tasks')
    from public.applications x where x.task_id = t.id and x.id <> a.id;
  return cid;
end $$;

create or replace function public.post_progress(p_task_id uuid, p_kind text, p_note text, p_image text) returns uuid
language plpgsql security definer set search_path = public as $$
declare t public.tasks; pid uuid;
begin
  select * into t from public.tasks where id = p_task_id;
  if not found or t.tasker_id is distinct from auth.uid() then raise exception 'Only the assigned tasker can post updates'; end if;
  if t.status <> 'in_progress' then raise exception 'This task is not in progress'; end if;
  if p_kind not in ('started','midway','picked_up','on_the_way','arriving') then raise exception 'Invalid update type'; end if;
  insert into public.progress_updates(task_id, author_id, kind, note, image_url)
    values (t.id, auth.uid(), p_kind, left(coalesce(p_note,''), 500), nullif(p_image,'')) returning id into pid;
  perform public.notify(t.customer_id, 'progress', 'Update on ' || t.title, left(coalesce(nullif(p_note,''), p_kind), 120), 'applications:' || t.id);
  return pid;
end $$;

create or replace function public.mark_completed(p_task_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t public.tasks; reached integer;
begin
  select * into t from public.tasks where id = p_task_id;
  if not found or t.tasker_id is distinct from auth.uid() then raise exception 'Only the assigned tasker can do this'; end if;
  if t.status <> 'in_progress' then raise exception 'This task is not in progress'; end if;
  select count(*) into reached from public.progress_updates where task_id = t.id and kind = 'milestone';
  if reached < coalesce(array_length(t.milestones, 1), 0) then raise exception 'Post evidence for every milestone before completing the task'; end if;
  update public.tasks set status = 'awaiting_confirmation' where id = t.id;
  insert into public.progress_updates(task_id, author_id, kind, note) values (t.id, auth.uid(), 'completed', 'Marked as completed');
  perform public.notify(t.customer_id, 'completed', 'Please confirm: ' || t.title, 'Your tasker says the task is done.', 'applications:' || t.id);
end $$;

create or replace function public.post_milestone(p_task_id uuid, p_index integer, p_note text, p_image text) returns uuid
language plpgsql security definer set search_path = public as $$
declare t public.tasks; reached integer; pid uuid; nm text;
begin
  select * into t from public.tasks where id = p_task_id;
  if not found or t.tasker_id is distinct from auth.uid() then raise exception 'Only the assigned tasker can post milestones'; end if;
  if t.status <> 'in_progress' then raise exception 'This task is not in progress'; end if;
  if p_index < 1 or p_index > coalesce(array_length(t.milestones, 1), 0) then raise exception 'That milestone does not exist'; end if;
  if nullif(p_image, '') is null then raise exception 'Add a photo as evidence for this milestone'; end if;
  select count(*) into reached from public.progress_updates where task_id = t.id and kind = 'milestone';
  if p_index <> reached + 1 then raise exception 'Complete the milestones in order'; end if;
  nm := t.milestones[p_index];
  insert into public.progress_updates(task_id, author_id, kind, milestone, note, image_url)
    values (t.id, auth.uid(), 'milestone', p_index, left(coalesce(p_note, ''), 500), p_image) returning id into pid;
  perform public.notify(t.customer_id, 'progress', 'Milestone reached: ' || nm, t.title, 'applications:' || t.id);
  return pid;
end $$;
revoke all on function public.post_milestone(uuid, integer, text, text) from public, anon;
grant execute on function public.post_milestone(uuid, integer, text, text) to authenticated;

create or replace function public.confirm_completion(p_task_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t public.tasks;
begin
  select * into t from public.tasks where id = p_task_id;
  if not found or t.customer_id <> auth.uid() then raise exception 'Only the task owner can confirm'; end if;
  if t.status <> 'awaiting_confirmation' then raise exception 'This task is not waiting for confirmation'; end if;
  update public.tasks set status = 'completed', completed_at = now() where id = t.id;
  update public.profiles set completed_count = completed_count + 1 where id = t.tasker_id;
  -- Payment release will be added here when Paystack is connected.
  perform public.notify(t.tasker_id, 'paid', 'Task confirmed', t.title || ' was confirmed by the customer.', 'completed');
end $$;

create or replace function public.start_conversation(p_task_id uuid, p_other uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare t public.tasks; cust uuid; tskr uuid; cid uuid;
begin
  select * into t from public.tasks where id = p_task_id;
  if not found then raise exception 'Task not found'; end if;
  if auth.uid() = t.customer_id then
    cust := auth.uid(); tskr := p_other;
  elsif p_other = t.customer_id then
    cust := p_other; tskr := auth.uid();
  else
    raise exception 'Not allowed';
  end if;
  if not exists (select 1 from public.applications where task_id = t.id and tasker_id = tskr) and t.tasker_id is distinct from tskr then
    raise exception 'That tasker has not applied to this task';
  end if;
  insert into public.conversations(task_id, customer_id, tasker_id) values (t.id, cust, tskr)
    on conflict (task_id, customer_id, tasker_id) do nothing;
  select id into cid from public.conversations where task_id = t.id and customer_id = cust and tasker_id = tskr;
  return cid;
end $$;

create or replace function public.mark_read(p_conversation_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.messages m set read_at = now()
  where m.conversation_id = p_conversation_id and m.sender_id <> auth.uid() and m.read_at is null
    and exists (select 1 from public.conversations c where c.id = m.conversation_id and auth.uid() in (c.customer_id, c.tasker_id));
end $$;

create or replace function public.submit_ticket(p_email text, p_topic text, p_message text) returns bigint
language plpgsql security definer set search_path = public as $$
declare tid bigint;
begin
  insert into public.support_tickets(user_id, email, topic, message) values (auth.uid(), left(p_email,200), left(p_topic,100), p_message)
    returning id into tid;
  return tid;
end $$;

create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  delete from auth.users where id = auth.uid();
end $$;

-- first tasker to accept gets the task
create or replace function public.accept_task(p_task_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare t public.tasks; cid uuid; who text;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if public.my_role() <> 'tasker' then raise exception 'Only taskers can accept tasks'; end if;
  -- one atomic step: only the first tasker to get here wins
  update public.tasks set status = 'in_progress', tasker_id = auth.uid()
    where id = p_task_id and status = 'open' and customer_id <> auth.uid()
    returning * into t;
  if not found then raise exception 'Sorry, this task was just taken by another tasker'; end if;
  insert into public.progress_updates(task_id, author_id, kind, note) values (t.id, auth.uid(), 'accepted', 'Task accepted');
  insert into public.conversations(task_id, customer_id, tasker_id) values (t.id, t.customer_id, auth.uid())
    on conflict (task_id, customer_id, tasker_id) do nothing;
  select id into cid from public.conversations where task_id = t.id and customer_id = t.customer_id and tasker_id = auth.uid();
  select full_name into who from public.profiles where id = auth.uid();
  perform public.notify(t.customer_id, 'selected', coalesce(nullif(who,''),'A tasker') || ' accepted your task', t.title, 'applications:' || t.id);
  return cid;
end $$;
revoke all on function public.accept_task(uuid) from public, anon;
grant execute on function public.accept_task(uuid) to authenticated;

-- people can run these only when signed in (submit_ticket is open to visitors too)
revoke all on function public.select_tasker(uuid), public.post_progress(uuid,text,text,text), public.mark_completed(uuid),
  public.confirm_completion(uuid), public.start_conversation(uuid,uuid), public.mark_read(uuid), public.delete_my_account() from public, anon;
grant execute on function public.select_tasker(uuid), public.post_progress(uuid,text,text,text), public.mark_completed(uuid),
  public.confirm_completion(uuid), public.start_conversation(uuid,uuid), public.mark_read(uuid), public.delete_my_account() to authenticated;
grant execute on function public.submit_ticket(text,text,text) to anon, authenticated;
grant execute on function public.my_role() to authenticated;

-- ---------- table access (row level security below decides which rows each person can touch) ----------
grant usage on schema public to anon, authenticated;
grant select on public.tasks, public.profiles, public.reviews to anon;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;

-- ---------- row level security ----------
alter table public.profiles enable row level security;
alter table public.profile_private enable row level security;
alter table public.tasks enable row level security;
alter table public.applications enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.progress_updates enable row level security;
alter table public.reviews enable row level security;
alter table public.notifications enable row level security;
alter table public.reports enable row level security;
alter table public.support_tickets enable row level security;

-- profiles: public details readable by everyone, editable by the owner
create policy "profiles are public" on public.profiles for select to anon, authenticated using (true);
create policy "edit own profile" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy "own private data" on public.profile_private for select to authenticated using (id = auth.uid());
create policy "edit own private data" on public.profile_private for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- tasks: open tasks are public; owners and the chosen tasker see their own
create policy "open tasks are public" on public.tasks for select to anon, authenticated using (status = 'open');
create policy "see my tasks" on public.tasks for select to authenticated using (customer_id = auth.uid() or tasker_id = auth.uid());
create policy "customers post tasks" on public.tasks for insert to authenticated
  with check (customer_id = auth.uid() and public.my_role() = 'user' and status = 'open' and tasker_id is null);
create policy "owners edit tasks" on public.tasks for update to authenticated using (customer_id = auth.uid()) with check (customer_id = auth.uid());
create policy "owners delete open tasks" on public.tasks for delete to authenticated using (customer_id = auth.uid() and status = 'open');

-- applications
create policy "see applications" on public.applications for select to authenticated using (
  tasker_id = auth.uid() or exists (select 1 from public.tasks t where t.id = task_id and t.customer_id = auth.uid()));
create policy "taskers apply" on public.applications for insert to authenticated with check (
  tasker_id = auth.uid() and public.my_role() = 'tasker' and status = 'pending'
  and exists (select 1 from public.tasks t where t.id = task_id and t.status = 'open' and t.customer_id <> auth.uid()));
create policy "owners shortlist" on public.applications for update to authenticated using (
  exists (select 1 from public.tasks t where t.id = task_id and t.customer_id = auth.uid()));
create policy "taskers withdraw" on public.applications for delete to authenticated using (tasker_id = auth.uid() and status = 'pending');

-- conversations and messages: only the two people involved
create policy "see my conversations" on public.conversations for select to authenticated using (auth.uid() in (customer_id, tasker_id));
create policy "see my messages" on public.messages for select to authenticated using (
  exists (select 1 from public.conversations c where c.id = conversation_id and auth.uid() in (c.customer_id, c.tasker_id)));
create policy "send messages" on public.messages for insert to authenticated with check (
  sender_id = auth.uid() and exists (select 1 from public.conversations c where c.id = conversation_id and auth.uid() in (c.customer_id, c.tasker_id)));

-- progress: readable by the two people on the task (written through post_progress)
create policy "see progress" on public.progress_updates for select to authenticated using (
  exists (select 1 from public.tasks t where t.id = task_id and auth.uid() in (t.customer_id, t.tasker_id)));

-- reviews: public, written by either side after the task is completed
create policy "reviews are public" on public.reviews for select to anon, authenticated using (true);
create policy "review after completion" on public.reviews for insert to authenticated with check (
  reviewer_id = auth.uid() and reviewer_id <> reviewee_id and exists (
    select 1 from public.tasks t where t.id = task_id and t.status = 'completed'
      and ((t.customer_id = auth.uid() and t.tasker_id = reviewee_id) or (t.tasker_id = auth.uid() and t.customer_id = reviewee_id))));

-- notifications: yours only
create policy "see my notifications" on public.notifications for select to authenticated using (user_id = auth.uid());
create policy "mark my notifications" on public.notifications for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- reports
create policy "report a task" on public.reports for insert to authenticated with check (reporter_id = auth.uid());

-- ---------- storage (photos and videos) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('avatars', 'avatars', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('task-media', 'task-media', true, 5242880, array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/quicktime']),
  ('evidence', 'evidence', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "royce media is readable" on storage.objects;
drop policy if exists "royce upload to own folder" on storage.objects;
drop policy if exists "royce change own files" on storage.objects;
drop policy if exists "royce delete own files" on storage.objects;
create policy "royce media is readable" on storage.objects for select to anon, authenticated
  using (bucket_id in ('avatars','task-media','evidence'));
create policy "royce upload to own folder" on storage.objects for insert to authenticated
  with check (bucket_id in ('avatars','task-media','evidence') and (storage.foldername(name))[1] = auth.uid()::text);
create policy "royce change own files" on storage.objects for update to authenticated
  using (bucket_id in ('avatars','task-media','evidence') and (storage.foldername(name))[1] = auth.uid()::text);
create policy "royce delete own files" on storage.objects for delete to authenticated
  using (bucket_id in ('avatars','task-media','evidence') and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- live updates for chat and notifications ----------
do $$ begin
  alter publication supabase_realtime add table public.messages;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.notifications;
exception when duplicate_object then null; when undefined_object then null; end $$;

-- ======================================================================
-- Admin panel, 30-minute release window, strikes/bans, state/city (same as update_admin.sql)
-- ======================================================================
-- ============ 1. new columns ============
alter table public.profiles add column if not exists state text not null default '';
alter table public.profiles add column if not exists city text not null default '';
alter table public.profiles add column if not exists strikes integer not null default 0;
alter table public.profiles add column if not exists banned boolean not null default false;
alter table public.profiles add column if not exists banned_reason text not null default '';
alter table public.profiles add column if not exists banned_at timestamptz;

alter table public.tasks add column if not exists state text not null default '';
alter table public.tasks add column if not exists city text not null default '';
alter table public.tasks add column if not exists accepted_at timestamptz;
create index if not exists tasks_state_idx on public.tasks (state, status);
update public.tasks set accepted_at = coalesce(accepted_at, created_at) where tasker_id is not null and accepted_at is null;

alter table public.progress_updates add column if not exists archived boolean not null default false;
drop index if exists progress_one_per_milestone;
create unique index progress_one_per_milestone on public.progress_updates (task_id, milestone) where kind = 'milestone' and not archived;

-- ============ 2. admin tables ============
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table if not exists public.task_events (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(id) on delete cascade,
  actor_id uuid,
  kind text not null,
  note text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists task_events_task_idx on public.task_events (task_id, created_at);
create table if not exists public.admin_audit (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid,
  action text not null,
  target_type text not null default '',
  target_id text not null default '',
  note text not null default '',
  created_at timestamptz not null default now()
);
alter table public.admins enable row level security;
alter table public.task_events enable row level security;
alter table public.admin_audit enable row level security;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid())
$$;
create or replace function public.is_banned() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select banned from public.profiles where id = auth.uid()), false)
$$;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.is_banned() to authenticated;

-- ============ 3. guards: clients can never edit strikes, bans or accept time ============
create or replace function public.guard_profile_update() returns trigger
language plpgsql as $$
begin
  if current_user = 'authenticated' then
    new.id := old.id;
    new.role := old.role;
    new.verified := old.verified;
    new.rating_avg := old.rating_avg;
    new.review_count := old.review_count;
    new.completed_count := old.completed_count;
    new.created_at := old.created_at;
    new.strikes := old.strikes;
    new.banned := old.banned;
    new.banned_reason := old.banned_reason;
    new.banned_at := old.banned_at;
  end if;
  return new;
end $$;

create or replace function public.guard_task_update() returns trigger
language plpgsql as $$
begin
  if current_user = 'authenticated' then
    new.customer_id := old.customer_id;
    new.tasker_id := old.tasker_id;
    new.applicant_count := old.applicant_count;
    new.created_at := old.created_at;
    new.completed_at := old.completed_at;
    new.accepted_at := old.accepted_at;
    if new.status <> old.status and not (old.status = 'open' and new.status = 'cancelled') then
      new.status := old.status;
    end if;
    if old.status <> 'open' then
      new.title := old.title; new.description := old.description; new.budget := old.budget;
      new.category := old.category; new.due_at := old.due_at; new.location := old.location;
      new.milestones := old.milestones; new.requirements := old.requirements;
      new.state := old.state; new.city := old.city;
    end if;
  end if;
  return new;
end $$;

-- ============ 4. new accounts keep their state and city ============
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare r text := coalesce(new.raw_user_meta_data->>'role', 'user');
begin
  if r not in ('user','tasker') then r := 'user'; end if;
  insert into public.profiles(id, role, full_name, state, city)
    values (new.id, r, left(coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', ''), 80),
            left(coalesce(new.raw_user_meta_data->>'state', ''), 40), left(coalesce(new.raw_user_meta_data->>'city', ''), 60));
  insert into public.profile_private(id, email, phone)
    values (new.id, new.email, left(coalesce(new.raw_user_meta_data->>'phone', ''), 30));
  return new;
end $$;

-- ============ 5. suspended accounts cannot post tasks or send messages ============
drop policy if exists "customers post tasks" on public.tasks;
create policy "customers post tasks" on public.tasks for insert to authenticated
  with check (customer_id = auth.uid() and public.my_role() = 'user' and status = 'open' and tasker_id is null and not public.is_banned());
drop policy if exists "send messages" on public.messages;
create policy "send messages" on public.messages for insert to authenticated with check (
  sender_id = auth.uid() and not public.is_banned()
  and exists (select 1 from public.conversations c where c.id = conversation_id and auth.uid() in (c.customer_id, c.tasker_id)));

-- ============ 6. accept, release (30-minute window), milestones ============
create or replace function public.accept_task(p_task_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare t public.tasks; cid uuid; who text;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if public.my_role() <> 'tasker' then raise exception 'Only taskers can accept tasks'; end if;
  if public.is_banned() then raise exception 'Your account is suspended'; end if;
  if exists (select 1 from public.task_events where task_id = p_task_id and actor_id = auth.uid() and kind = 'released') then
    raise exception 'You released this task earlier, so you cannot accept it again';
  end if;
  update public.tasks set status = 'in_progress', tasker_id = auth.uid(), accepted_at = now()
    where id = p_task_id and status = 'open' and customer_id <> auth.uid()
    returning * into t;
  if not found then raise exception 'Sorry, this task was just taken by another tasker'; end if;
  insert into public.progress_updates(task_id, author_id, kind, note) values (t.id, auth.uid(), 'accepted', 'Task accepted');
  insert into public.task_events(task_id, actor_id, kind, note) values (t.id, auth.uid(), 'accepted', 'Task accepted');
  insert into public.conversations(task_id, customer_id, tasker_id) values (t.id, t.customer_id, auth.uid())
    on conflict (task_id, customer_id, tasker_id) do nothing;
  select id into cid from public.conversations where task_id = t.id and customer_id = t.customer_id and tasker_id = auth.uid();
  select full_name into who from public.profiles where id = auth.uid();
  perform public.notify(t.customer_id, 'selected', coalesce(nullif(who,''),'A tasker') || ' accepted your task', t.title, 'applications:' || t.id);
  return cid;
end $$;

create or replace function public.release_task(p_task_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t public.tasks; who text;
begin
  select * into t from public.tasks where id = p_task_id for update;
  if not found or t.tasker_id is distinct from auth.uid() then raise exception 'This is not your task'; end if;
  if t.status <> 'in_progress' then raise exception 'This task can no longer be released'; end if;
  if t.accepted_at is null or now() - t.accepted_at > interval '30 minutes' then
    raise exception 'The 30-minute cancel window has ended, so you can no longer cancel this task. Not delivering it can get your account suspended.';
  end if;
  if exists (select 1 from public.progress_updates where task_id = t.id and not archived and kind <> 'accepted') then
    raise exception 'You have already posted progress on this task, so it can no longer be released';
  end if;
  update public.progress_updates set archived = true where task_id = t.id and not archived;
  update public.tasks set status = 'open', tasker_id = null, accepted_at = null where id = t.id;
  insert into public.task_events(task_id, actor_id, kind, note) values (t.id, auth.uid(), 'released', 'Released within the 30-minute window');
  select full_name into who from public.profiles where id = auth.uid();
  perform public.notify(t.customer_id, 'rejected', 'Your task is open again', coalesce(nullif(who,''),'The tasker') || ' released "' || t.title || '". It is back on the task list.', 'applications:' || t.id);
end $$;

create or replace function public.post_milestone(p_task_id uuid, p_index integer, p_note text, p_image text) returns uuid
language plpgsql security definer set search_path = public as $$
declare t public.tasks; reached integer; pid uuid; nm text;
begin
  select * into t from public.tasks where id = p_task_id;
  if not found or t.tasker_id is distinct from auth.uid() then raise exception 'Only the assigned tasker can post milestones'; end if;
  if public.is_banned() then raise exception 'Your account is suspended'; end if;
  if t.status <> 'in_progress' then raise exception 'This task is not in progress'; end if;
  if p_index < 1 or p_index > coalesce(array_length(t.milestones, 1), 0) then raise exception 'That milestone does not exist'; end if;
  if nullif(p_image, '') is null then raise exception 'Add a photo as evidence for this milestone'; end if;
  select count(*) into reached from public.progress_updates where task_id = t.id and kind = 'milestone' and not archived;
  if p_index <> reached + 1 then raise exception 'Complete the milestones in order'; end if;
  nm := t.milestones[p_index];
  insert into public.progress_updates(task_id, author_id, kind, milestone, note, image_url)
    values (t.id, auth.uid(), 'milestone', p_index, left(coalesce(p_note, ''), 500), p_image) returning id into pid;
  perform public.notify(t.customer_id, 'progress', 'Milestone reached: ' || nm, t.title, 'applications:' || t.id);
  return pid;
end $$;

create or replace function public.mark_completed(p_task_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t public.tasks; reached integer;
begin
  select * into t from public.tasks where id = p_task_id;
  if not found or t.tasker_id is distinct from auth.uid() then raise exception 'Only the assigned tasker can do this'; end if;
  if t.status <> 'in_progress' then raise exception 'This task is not in progress'; end if;
  select count(*) into reached from public.progress_updates where task_id = t.id and kind = 'milestone' and not archived;
  if reached < coalesce(array_length(t.milestones, 1), 0) then raise exception 'Post evidence for every milestone before completing the task'; end if;
  update public.tasks set status = 'awaiting_confirmation' where id = t.id;
  insert into public.progress_updates(task_id, author_id, kind, note) values (t.id, auth.uid(), 'completed', 'Marked as completed');
  insert into public.task_events(task_id, actor_id, kind, note) values (t.id, auth.uid(), 'marked_complete', 'Tasker marked the task as completed');
  perform public.notify(t.customer_id, 'completed', 'Please confirm: ' || t.title, 'Your tasker says the task is done.', 'applications:' || t.id);
end $$;

-- ============ 7. admin actions (every one checks is_admin) ============
create or replace function public.admin_set_ban(p_user uuid, p_banned boolean, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  update public.profiles set banned = p_banned, banned_reason = case when p_banned then left(coalesce(p_reason, ''), 300) else '' end,
    banned_at = case when p_banned then now() else null end where id = p_user;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note)
    values (auth.uid(), case when p_banned then 'ban' else 'unban' end, 'user', p_user::text, left(coalesce(p_reason, ''), 300));
end $$;

create or replace function public.admin_add_strike(p_user uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  update public.profiles set strikes = strikes + 1 where id = p_user returning strikes into n;
  if n >= 3 then
    update public.profiles set banned = true, banned_reason = 'Three strikes: ' || left(coalesce(p_reason, ''), 250), banned_at = now() where id = p_user;
  end if;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note)
    values (auth.uid(), 'strike', 'user', p_user::text, left(coalesce(p_reason, ''), 300) || ' (strike ' || n || ')');
  perform public.notify(p_user, 'rejected', 'You received a strike', left(coalesce(p_reason, 'Please follow the Royce rules.'), 200), '');
end $$;

create or replace function public.admin_task_action(p_task_id uuid, p_action text, p_note text) returns void
language plpgsql security definer set search_path = public as $$
declare t public.tasks; n integer; note text := left(coalesce(p_note, ''), 300);
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  select * into t from public.tasks where id = p_task_id for update;
  if not found then raise exception 'Task not found'; end if;
  if p_action = 'cancel' then
    update public.tasks set status = 'cancelled' where id = t.id;
  elsif p_action = 'reopen' then
    update public.progress_updates set archived = true where task_id = t.id and not archived;
    update public.tasks set status = 'open', tasker_id = null, accepted_at = null where id = t.id;
  elsif p_action = 'complete' then
    update public.tasks set status = 'completed', completed_at = now() where id = t.id;
    if t.tasker_id is not null and t.status <> 'completed' then
      update public.profiles set completed_count = completed_count + 1 where id = t.tasker_id;
    end if;
  elsif p_action = 'default' then
    if t.tasker_id is null then raise exception 'This task has no tasker'; end if;
    update public.profiles set strikes = strikes + 1 where id = t.tasker_id returning strikes into n;
    if n >= 3 then
      update public.profiles set banned = true, banned_reason = 'Three strikes (failed to deliver)', banned_at = now() where id = t.tasker_id;
    end if;
    perform public.notify(t.tasker_id, 'rejected', 'You received a strike', 'You did not deliver "' || t.title || '".', '');
    update public.progress_updates set archived = true where task_id = t.id and not archived;
    update public.tasks set status = 'open', tasker_id = null, accepted_at = null where id = t.id;
  else
    raise exception 'Unknown action';
  end if;
  insert into public.task_events(task_id, actor_id, kind, note) values (t.id, auth.uid(), 'admin_' || p_action, note);
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'task_' || p_action, 'task', t.id::text, note);
  perform public.notify(t.customer_id, 'info', 'Update on your task', 'Royce support updated "' || t.title || '" (' || p_action || ').', 'applications:' || t.id);
  if t.tasker_id is not null and p_action <> 'default' then
    perform public.notify(t.tasker_id, 'info', 'Update on your task', 'Royce support updated "' || t.title || '" (' || p_action || ').', 'progress');
  end if;
end $$;

-- ============ 8. admins can read everything (never write directly) ============
drop policy if exists "admin sees self" on public.admins;
create policy "admin sees self" on public.admins for select to authenticated using (user_id = auth.uid());
drop policy if exists "admin reads tasks" on public.tasks;
create policy "admin reads tasks" on public.tasks for select to authenticated using (public.is_admin());
drop policy if exists "admin reads private" on public.profile_private;
create policy "admin reads private" on public.profile_private for select to authenticated using (public.is_admin());
drop policy if exists "admin reads applications" on public.applications;
create policy "admin reads applications" on public.applications for select to authenticated using (public.is_admin());
drop policy if exists "admin reads conversations" on public.conversations;
create policy "admin reads conversations" on public.conversations for select to authenticated using (public.is_admin());
drop policy if exists "admin reads messages" on public.messages;
create policy "admin reads messages" on public.messages for select to authenticated using (public.is_admin());
drop policy if exists "admin reads progress" on public.progress_updates;
create policy "admin reads progress" on public.progress_updates for select to authenticated using (public.is_admin());
drop policy if exists "admin reads reports" on public.reports;
create policy "admin reads reports" on public.reports for select to authenticated using (public.is_admin());
drop policy if exists "admin reads tickets" on public.support_tickets;
create policy "admin reads tickets" on public.support_tickets for select to authenticated using (public.is_admin());
drop policy if exists "admin reads events" on public.task_events;
create policy "admin reads events" on public.task_events for select to authenticated using (public.is_admin());
drop policy if exists "admin reads audit" on public.admin_audit;
create policy "admin reads audit" on public.admin_audit for select to authenticated using (public.is_admin());

-- ============ 9. permissions ============
grant select, insert, update, delete on all tables in schema public to authenticated;
revoke insert, update, delete on public.admins, public.task_events, public.admin_audit from authenticated;
revoke all on function public.release_task(uuid), public.admin_set_ban(uuid, boolean, text), public.admin_add_strike(uuid, text),
  public.admin_task_action(uuid, text, text), public.accept_task(uuid) from public, anon;
grant execute on function public.release_task(uuid), public.admin_set_ban(uuid, boolean, text), public.admin_add_strike(uuid, text),
  public.admin_task_action(uuid, text, text), public.accept_task(uuid) to authenticated;

-- ===== admin self-signup + invites (update_admin_signup.sql) =====
-- Royce: admin self-signup (first admin) + invite codes. Safe to run more than once.
-- Run in Supabase SQL Editor -> "Run without RLS".

create table if not exists public.admin_invites (
  id uuid primary key default gen_random_uuid(),
  code_hash text not null unique,
  created_by uuid,
  used_by uuid,
  used_at timestamptz,
  expires_at timestamptz not null default now() + interval '7 days',
  created_at timestamptz not null default now()
);
alter table public.admin_invites enable row level security;
revoke all on public.admin_invites from anon, authenticated;

-- admins can see the list of admins
drop policy if exists "admins read admins" on public.admins;
create policy "admins read admins" on public.admins for select to authenticated using (public.is_admin());

-- the very first account to ask becomes admin; after that this always returns false
create or replace function public.admin_claim_first() returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return false; end if;
  perform pg_advisory_xact_lock(727001);
  if exists (select 1 from public.admins) then return false; end if;
  insert into public.admins(user_id) values (auth.uid());
  insert into public.admin_audit(admin_id, action, target_type, target_id, note)
    values (auth.uid(), 'admin_first', 'user', auth.uid()::text, 'First admin created');
  return true;
end $$;

-- an admin creates a one-time code (valid 7 days) and gets it back once
create or replace function public.admin_create_invite() returns text
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  c := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));
  insert into public.admin_invites(code_hash, created_by) values (encode(sha256(convert_to(c, 'utf8')), 'hex'), auth.uid());
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'admin_invite', 'invite', '', 'Created an admin invite code');
  return c;
end $$;

-- a signed-in user redeems a code and becomes admin
create or replace function public.admin_redeem_invite(p_code text) returns boolean
language plpgsql security definer set search_path = public as $$
declare r public.admin_invites;
begin
  if auth.uid() is null then return false; end if;
  select * into r from public.admin_invites
   where code_hash = encode(sha256(convert_to(upper(trim(coalesce(p_code, ''))), 'utf8')), 'hex')
     and used_at is null and expires_at > now() for update;
  if not found then return false; end if;
  update public.admin_invites set used_by = auth.uid(), used_at = now() where id = r.id;
  insert into public.admins(user_id) values (auth.uid()) on conflict do nothing;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'admin_joined', 'user', auth.uid()::text, 'Joined with an invite code');
  return true;
end $$;

-- an admin removes another admin (never yourself, never the last one)
create or replace function public.admin_remove(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  if p_user = auth.uid() then raise exception 'You cannot remove yourself'; end if;
  delete from public.admins where user_id = p_user;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'admin_removed', 'user', p_user::text, 'Removed admin access');
end $$;

revoke all on function public.admin_claim_first(), public.admin_create_invite(), public.admin_redeem_invite(text), public.admin_remove(uuid) from public, anon;
grant execute on function public.admin_claim_first(), public.admin_create_invite(), public.admin_redeem_invite(text), public.admin_remove(uuid) to authenticated;

-- ===== open admin signup (anyone who signs up at /admin becomes admin) =====
create table if not exists public.admin_settings (key text primary key, value text not null);
alter table public.admin_settings enable row level security;
revoke all on public.admin_settings from anon, authenticated;
insert into public.admin_settings(key, value) values ('open_signup', 'true') on conflict (key) do nothing;

create or replace function public.admin_self_signup() returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return false; end if;
  if coalesce((select value from public.admin_settings where key = 'open_signup'), 'false') <> 'true' then return false; end if;
  insert into public.admins(user_id) values (auth.uid()) on conflict do nothing;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'admin_joined', 'user', auth.uid()::text, 'Signed up at /admin (open signup)');
  return true;
end $$;
revoke all on function public.admin_self_signup() from public, anon;
grant execute on function public.admin_self_signup() to authenticated;

-- To CLOSE open signup (recommended once your team has signed up):
--   update public.admin_settings set value = 'false' where key = 'open_signup';
-- To open it again: set value = 'true'.
