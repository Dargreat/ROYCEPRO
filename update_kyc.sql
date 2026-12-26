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
