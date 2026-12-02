-- Royce update: admin panel, 30-minute release window, strikes and bans, state/city for filters.
-- Run once in the Supabase SQL Editor on a project that already has the Royce tables. Safe to run twice.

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
