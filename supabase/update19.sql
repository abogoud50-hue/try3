-- update19 (ASCII only: safe to paste on mobile)
-- 1) middle name optional: name may have 2 or 3 parts (first + optional second + last)
-- 2) required gender stored in profile_private (male | female)
-- Safe to run more than once.

alter table public.profile_private add column if not exists gender text;
alter table public.profile_private drop constraint if exists profile_private_gender_check;
alter table public.profile_private add constraint profile_private_gender_check
  check (gender is null or gender in ('male','female'));

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  h text;
  n text;
  b date;
  g text;
begin
  n := btrim(regexp_replace(coalesce(new.raw_user_meta_data->>'name', ''), '\s+', ' ', 'g'));
  if n !~ E'^[\u0621-\u064A]{2,18}( [\u0621-\u064A]{2,18}){1,2}$'
     and n !~ '^[A-Za-z]{2,18}( [A-Za-z]{2,18}){1,2}$' then
    raise exception 'invalid_name: name must be 2 or 3 parts in one language';
  end if;

  begin
    b := (new.raw_user_meta_data->>'birth_date')::date;
  exception when others then
    b := null;
  end;
  if b is null
     or b < date '1900-01-01'
     or b > (current_date - interval '15 years')::date then
    raise exception 'invalid_birth_date: under 15 or invalid date';
  end if;

  if coalesce(new.raw_user_meta_data->>'terms_accepted', '') <> 'true'
     or coalesce(new.raw_user_meta_data->>'age_confirmed', '') <> 'true' then
    raise exception 'consent_required: terms and age confirmation required';
  end if;

  g := nullif(new.raw_user_meta_data->>'gender', '');
  if g is null or g not in ('male','female') then
    raise exception 'invalid_gender: gender is required';
  end if;

  h := lower(regexp_replace(
         coalesce(nullif(new.raw_user_meta_data->>'handle',''), split_part(new.email,'@',1)),
         '[^A-Za-z0-9]', '', 'g'));
  if char_length(h) < 3 then h := 'user' || floor(random()*100000)::int::text; end if;
  h := left(h, 20);
  while exists (select 1 from public.profiles where handle = h) loop
    h := left(h, 16) || floor(random()*10000)::int::text;
  end loop;

  insert into public.profiles (id, name, handle, color_value)
  values (
    new.id, n, h,
    coalesce((new.raw_user_meta_data->>'color')::bigint, 4285152752)
  );
  insert into public.profile_private (id, birth_date, terms_accepted_at, gender)
  values (new.id, b, now(), g);
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();
