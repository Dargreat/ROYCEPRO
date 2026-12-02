-- Royce fix: let signed-in users and visitors use the tables (row level security still decides which rows).
-- Fixes "permission denied for table tasks / notifications / profiles". Safe to run more than once.
grant usage on schema public to anon, authenticated;
grant select on public.tasks, public.profiles, public.reviews to anon;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
