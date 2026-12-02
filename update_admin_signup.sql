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
