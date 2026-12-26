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

-- ===== identity verification / mock KYC (update_kyc.sql) =====
-- Royce: mock KYC (identity verification) for customers and taskers.
-- Run AFTER update_admin.sql. Safe to run more than once. Choose "Run without RLS" in the SQL Editor.

alter table public.profiles add column if not exists kyc_status text not null default 'none';
do $$ begin
  alter table public.profiles add constraint profiles_kyc_status_chk check (kyc_status in ('none','pending','approved','rejected'));
exception when duplicate_object then null; end $$;

-- people can never edit their own kyc_status from the browser
create or replace function public.guard_kyc_status() returns trigger language plpgsql as $$
begin
  if current_user = 'authenticated' then new.kyc_status := old.kyc_status; end if;
  return new;
end $$;
drop trigger if exists zz_guard_kyc_status on public.profiles;
create trigger zz_guard_kyc_status before update on public.profiles for each row execute function public.guard_kyc_status();

create table if not exists public.admin_settings (key text primary key, value text not null);
alter table public.admin_settings enable row level security;
revoke all on public.admin_settings from anon, authenticated;
insert into public.admin_settings(key, value) values ('kyc_required_tasker', 'true'), ('kyc_required_customer', 'false') on conflict (key) do nothing;

create table if not exists public.kyc_submissions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  id_type text not null check (id_type in ('nin','drivers_license','passport','voters_card')),
  id_number text not null,
  full_name text not null,
  dob date not null,
  id_image_path text not null,
  selfie_path text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reject_reason text not null default '',
  reviewed_by uuid,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index if not exists kyc_one_active on public.kyc_submissions(user_id) where status in ('pending','approved');
create index if not exists kyc_status_idx on public.kyc_submissions(status, created_at);
alter table public.kyc_submissions enable row level security;
drop policy if exists "kyc owner reads own" on public.kyc_submissions;
create policy "kyc owner reads own" on public.kyc_submissions for select to authenticated using (user_id = auth.uid());
drop policy if exists "kyc admin reads all" on public.kyc_submissions;
create policy "kyc admin reads all" on public.kyc_submissions for select to authenticated using (public.is_admin());
grant select on public.kyc_submissions to authenticated;
revoke insert, update, delete on public.kyc_submissions from authenticated;

-- private storage bucket: never public, owner uploads to own folder, only the owner and admins can read
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('kyc', 'kyc', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "kyc upload own" on storage.objects;
create policy "kyc upload own" on storage.objects for insert to authenticated
  with check (bucket_id = 'kyc' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "kyc read own or admin" on storage.objects;
create policy "kyc read own or admin" on storage.objects for select to authenticated
  using (bucket_id = 'kyc' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- helpers
create or replace function public.my_kyc() returns text language sql stable security definer set search_path = public as
$$ select coalesce((select kyc_status from public.profiles where id = auth.uid()), 'none') $$;
create or replace function public.kyc_required(p_role text) returns boolean language sql stable security definer set search_path = public as
$$ select coalesce((select value from public.admin_settings where key = case when p_role = 'tasker' then 'kyc_required_tasker' else 'kyc_required_customer' end), 'false') = 'true' $$;
grant execute on function public.my_kyc(), public.kyc_required(text) to authenticated;

-- submit (mock checks: format only; an admin does the real review)
create or replace function public.submit_kyc(p_type text, p_number text, p_name text, p_dob date, p_id_path text, p_selfie_path text)
returns uuid language plpgsql security definer set search_path = public as $$
declare n text := upper(regexp_replace(coalesce(p_number, ''), '\s+', '', 'g')); sid uuid;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if public.is_banned() then raise exception 'Your account is suspended'; end if;
  if exists (select 1 from public.kyc_submissions where user_id = auth.uid() and status = 'pending') then raise exception 'Your documents are already being reviewed'; end if;
  if exists (select 1 from public.kyc_submissions where user_id = auth.uid() and status = 'approved') then raise exception 'You are already verified'; end if;
  if p_type = 'nin' and n !~ '^[0-9]{11}$' then raise exception 'A NIN has exactly 11 digits'; end if;
  if p_type = 'drivers_license' and n !~ '^[A-Z0-9-]{8,20}$' then raise exception 'Enter a valid driver''s licence number (8 to 20 letters or digits)'; end if;
  if p_type = 'passport' and n !~ '^[A-Z0-9]{6,9}$' then raise exception 'Enter a valid passport number (6 to 9 letters or digits)'; end if;
  if p_type = 'voters_card' and n !~ '^[A-Z0-9]{9,19}$' then raise exception 'Enter a valid voter''s card number (9 to 19 letters or digits)'; end if;
  if p_type not in ('nin','drivers_license','passport','voters_card') then raise exception 'Choose an ID type'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 3 then raise exception 'Enter your full name as it appears on the ID'; end if;
  if p_dob is null or p_dob > (current_date - interval '18 years') or p_dob < date '1900-01-01' then raise exception 'You must be at least 18 years old'; end if;
  if split_part(coalesce(p_id_path, ''), '/', 1) <> auth.uid()::text or split_part(coalesce(p_selfie_path, ''), '/', 1) <> auth.uid()::text then raise exception 'Upload your ID photo and selfie first'; end if;
  insert into public.kyc_submissions(user_id, id_type, id_number, full_name, dob, id_image_path, selfie_path)
    values (auth.uid(), p_type, n, trim(p_name), p_dob, p_id_path, p_selfie_path) returning id into sid;
  update public.profiles set kyc_status = 'pending' where id = auth.uid();
  perform public.notify(auth.uid(), 'info', 'Verification submitted', 'We are reviewing your documents. You will be notified soon.', 'profile-settings');
  return sid;
end $$;

-- admin: open one submission (logged) and review it
create or replace function public.admin_kyc_open(p_id uuid) returns public.kyc_submissions
language plpgsql security definer set search_path = public as $$
declare r public.kyc_submissions;
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  select * into r from public.kyc_submissions where id = p_id;
  if not found then raise exception 'Submission not found'; end if;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'kyc_viewed', 'user', r.user_id::text, 'Opened ' || r.id_type || ' documents');
  return r;
end $$;

create or replace function public.admin_review_kyc(p_id uuid, p_approve boolean, p_reason text default '') returns void
language plpgsql security definer set search_path = public as $$
declare r public.kyc_submissions;
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  select * into r from public.kyc_submissions where id = p_id for update;
  if not found then raise exception 'Submission not found'; end if;
  if r.status <> 'pending' then raise exception 'This submission was already reviewed'; end if;
  if not p_approve and char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Give a reason so the person can fix it'; end if;
  update public.kyc_submissions set status = case when p_approve then 'approved' else 'rejected' end, reject_reason = case when p_approve then '' else left(trim(p_reason), 300) end, reviewed_by = auth.uid(), reviewed_at = now() where id = p_id;
  update public.profiles set kyc_status = case when p_approve then 'approved' else 'rejected' end, verified = case when p_approve then true else verified end where id = r.user_id;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), case when p_approve then 'kyc_approved' else 'kyc_rejected' end, 'user', r.user_id::text, left(coalesce(p_reason, ''), 300));
  perform public.notify(r.user_id, 'info', case when p_approve then 'You are verified' else 'Verification was not approved' end,
    case when p_approve then 'Your identity has been verified. Thank you.' else 'Reason: ' || left(trim(p_reason), 200) || '. You can submit again.' end, 'profile-settings');
end $$;

-- admin: switch the verification requirement on or off
create or replace function public.admin_get_settings() returns table(key text, value text)
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  return query select s.key, s.value from public.admin_settings s order by s.key;
end $$;
create or replace function public.admin_set_setting(p_key text, p_value text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  if p_key not in ('kyc_required_tasker','kyc_required_customer','open_signup') or p_value not in ('true','false') then raise exception 'Invalid setting'; end if;
  insert into public.admin_settings(key, value) values (p_key, p_value) on conflict (key) do update set value = excluded.value;
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'setting', 'setting', p_key, p_key || ' = ' || p_value);
end $$;

-- enforcement: taskers must be verified to accept (when required); customers to post (when required)
create or replace function public.accept_task(p_task_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare t public.tasks; cid uuid; who text;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if public.my_role() <> 'tasker' then raise exception 'Only taskers can accept tasks'; end if;
  if public.is_banned() then raise exception 'Your account is suspended'; end if;
  if public.kyc_required('tasker') and public.my_kyc() <> 'approved' then
    raise exception 'Verify your identity first (Profile Settings, Verification) before you accept tasks';
  end if;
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

drop policy if exists "customers post tasks" on public.tasks;
create policy "customers post tasks" on public.tasks for insert to authenticated
  with check (customer_id = auth.uid() and public.my_role() = 'user' and status = 'open' and tasker_id is null and not public.is_banned()
    and (not public.kyc_required('user') or public.my_kyc() = 'approved'));

-- admin function permissions
revoke all on function public.submit_kyc(text,text,text,date,text,text), public.admin_kyc_open(uuid), public.admin_review_kyc(uuid,boolean,text), public.admin_get_settings(), public.admin_set_setting(text,text) from public, anon;
grant execute on function public.submit_kyc(text,text,text,date,text,text), public.admin_kyc_open(uuid), public.admin_review_kyc(uuid,boolean,text), public.admin_get_settings(), public.admin_set_setting(text,text) to authenticated;
grant execute on function public.accept_task(uuid) to authenticated;

-- ===== editable dashboard pictures (update_site_content.sql) =====
-- Royce: admin-editable dashboard hero pictures (and optional links, for adverts or seasonal greetings).
-- Run AFTER update_admin.sql. Safe to run more than once. Choose "Run without RLS" in the SQL Editor.

create table if not exists public.site_content (
  key text primary key,
  value text not null default '',
  updated_at timestamptz not null default now()
);
alter table public.site_content enable row level security;
drop policy if exists "site content is public" on public.site_content;
create policy "site content is public" on public.site_content for select to anon, authenticated using (true);
grant select on public.site_content to anon, authenticated;
revoke insert, update, delete on public.site_content from anon, authenticated;

-- public picture bucket that only admins can write to
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('site', 'site', true, 5242880, array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "site pictures are public" on storage.objects;
create policy "site pictures are public" on storage.objects for select to anon, authenticated using (bucket_id = 'site');
drop policy if exists "admins upload site pictures" on storage.objects;
create policy "admins upload site pictures" on storage.objects for insert to authenticated with check (bucket_id = 'site' and public.is_admin());
drop policy if exists "admins change site pictures" on storage.objects;
create policy "admins change site pictures" on storage.objects for update to authenticated using (bucket_id = 'site' and public.is_admin());
drop policy if exists "admins delete site pictures" on storage.objects;
create policy "admins delete site pictures" on storage.objects for delete to authenticated using (bucket_id = 'site' and public.is_admin());

create or replace function public.admin_set_content(p_key text, p_value text) returns void
language plpgsql security definer set search_path = public as $$
declare v text := trim(coalesce(p_value, ''));
begin
  if not public.is_admin() then raise exception 'Not allowed'; end if;
  if p_key not in ('hero_image_user', 'hero_image_tasker', 'hero_link_user', 'hero_link_tasker') then raise exception 'Unknown setting'; end if;
  if char_length(v) > 600 then raise exception 'That value is too long'; end if;
  if v <> '' and v !~* '^https://[^\s<>"'']+$' then raise exception 'Use a full https:// link'; end if;
  insert into public.site_content(key, value, updated_at) values (p_key, v, now())
    on conflict (key) do update set value = excluded.value, updated_at = now();
  insert into public.admin_audit(admin_id, action, target_type, target_id, note) values (auth.uid(), 'site_content', 'setting', p_key, case when v = '' then 'Reset to default' else left(v, 200) end);
end $$;
revoke all on function public.admin_set_content(text, text) from public, anon;
grant execute on function public.admin_set_content(text, text) to authenticated;


-- ===== marketplace with optional escrow (update_shop.sql) =====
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


-- ===== pick-up or Royce delivery at checkout (update_delivery.sql) =====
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
