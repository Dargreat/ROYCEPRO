-- Royce update: customer-defined milestones (with photo evidence from the tasker).
-- Run once in Supabase SQL Editor on a project that already has the Royce tables. Safe to run twice.

alter table public.tasks add column if not exists milestones text[] not null default '{}';
alter table public.tasks drop constraint if exists tasks_milestones_check;
alter table public.tasks add constraint tasks_milestones_check check (coalesce(array_length(milestones, 1), 0) <= 8);

alter table public.progress_updates add column if not exists milestone integer;
alter table public.progress_updates drop constraint if exists progress_updates_kind_check;
alter table public.progress_updates add constraint progress_updates_kind_check
  check (kind in ('accepted','started','midway','picked_up','on_the_way','arriving','completed','milestone'));
create unique index if not exists progress_one_per_milestone on public.progress_updates (task_id, milestone) where kind = 'milestone';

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

revoke all on function public.post_milestone(uuid, integer, text, text) from public, anon;
grant execute on function public.post_milestone(uuid, integer, text, text) to authenticated;
