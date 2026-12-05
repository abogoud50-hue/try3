-- ===== MARAM: التحقق من بيانات التسجيل على مستوى الخادم =====
-- يرفض إنشاء أي حساب بيانات تسجيله غير صحيحة حتى لو تجاوز واجهة التطبيق:
--   • الاسم ثلاثي كامل بلغة واحدة (عربية فقط أو إنجليزية فقط)
--   • العمر 15 سنة أو أكثر
--   • الموافقة على الشروط وتأكيد العمر
-- آمن للتشغيل أكثر من مرة.

alter table public.profile_private
  add column if not exists terms_accepted_at timestamptz;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  h text;
  n text;
  b date;
begin
  -- 1) الاسم: ثلاثة أجزاء بلغة واحدة
  n := btrim(regexp_replace(coalesce(new.raw_user_meta_data->>'name', ''), '\s+', ' ', 'g'));
  if n !~ '^[ء-ي]{2,18}( [ء-ي]{2,18}){2}$'
     and n !~ '^[A-Za-z]{2,18}( [A-Za-z]{2,18}){2}$' then
    raise exception 'invalid_name: الاسم يجب أن يكون ثلاثياً بلغة واحدة';
  end if;

  -- 2) تاريخ الميلاد والعمر (15 سنة فأكثر)
  begin
    b := (new.raw_user_meta_data->>'birth_date')::date;
  exception when others then
    b := null;
  end;
  if b is null
     or b < date '1900-01-01'
     or b > (current_date - interval '15 years')::date then
    raise exception 'invalid_birth_date: العمر أقل من 15 سنة أو التاريخ غير صحيح';
  end if;

  -- 3) الموافقات
  if coalesce(new.raw_user_meta_data->>'terms_accepted', '') <> 'true'
     or coalesce(new.raw_user_meta_data->>'age_confirmed', '') <> 'true' then
    raise exception 'consent_required: يجب الموافقة على الشروط وتأكيد العمر';
  end if;

  -- 4) اسم المستخدم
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
  insert into public.profile_private (id, birth_date, terms_accepted_at)
  values (new.id, b, now());
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();
