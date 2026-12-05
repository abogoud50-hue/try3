-- ===== MARAM: إصلاح الحسابات القديمة (سبب "تعذّر الحفظ") =====
-- الحسابات المنشأة قبل قواعد الاسم/اليوزر قد تخالف القيود الجديدة،
-- فيفشل أي تعديل على ملفها. هذا الملف يصحّحها. آمن للتشغيل أكثر من مرة.

do $$
declare
  r record;
  h text;
  n text;
begin
  for r in select id, name, handle from public.profiles loop
    n := r.name;
    h := r.handle;

    if n is null or n !~ '^[ء-يA-Za-z ]{1,60}$' then
      n := left(btrim(regexp_replace(coalesce(r.name,''), '[^ء-يA-Za-z ]', '', 'g')), 60);
      if n = '' then n := 'مستخدم'; end if;
    end if;

    if h is null or h !~ '^[a-z0-9]{3,20}$' then
      h := left(lower(regexp_replace(coalesce(r.handle,''), '[^A-Za-z0-9]', '', 'g')), 20);
      if char_length(h) < 3 then h := 'user' || floor(random()*100000)::int::text; end if;
      while exists (select 1 from public.profiles where handle = h and id <> r.id) loop
        h := left(h, 16) || floor(random()*10000)::int::text;
      end loop;
    end if;

    if n is distinct from r.name or h is distinct from r.handle then
      update public.profiles set name = n, handle = h where id = r.id;
      update auth.users
         set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb)
                                  || jsonb_build_object('name', n, 'handle', h)
       where id = r.id;
    end if;
  end loop;
end $$;
