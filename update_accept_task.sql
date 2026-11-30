-- Royce update: first tasker to accept a task gets it (no proposal, no customer selection).
-- Safe to run on a project that already has the Royce tables. Paste into Supabase SQL Editor and Run.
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
