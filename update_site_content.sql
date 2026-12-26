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
