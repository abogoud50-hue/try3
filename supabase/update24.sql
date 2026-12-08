-- update24 (ASCII only): profile hobbies. Safe to run more than once.
alter table public.profiles
  add column if not exists hobbies text[] not null default '{}';
alter table public.profiles drop constraint if exists profiles_hobbies_max;
alter table public.profiles
  add constraint profiles_hobbies_max check (cardinality(hobbies) <= 20);
