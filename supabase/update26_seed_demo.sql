-- demo seed: 3 communities + 6 groups (run after update25). Undo: update26_unseed_demo.sql
do $$
declare
  owner_id uuid;
begin
  select id into owner_id from public.profiles order by created_at limit 1;
  if owner_id is null then
    raise exception 'No profile found. Sign up in the app first.';
  end if;

  -- المجتمعات (معرّفات ثابتة ليسهل حذفها)
  insert into public.communities (id, name, description, created_by) values
    ('dddd0001-0000-4000-8000-000000000001', 'نادي القراءة', 'نقاشات أسبوعية حول الكتب والروايات', owner_id),
    ('dddd0001-0000-4000-8000-000000000002', 'عشاق التقنية', 'أخبار وتجارب في البرمجة والأجهزة', owner_id),
    ('dddd0001-0000-4000-8000-000000000003', 'رحّالة', 'وجهات وتجارب سفر ونصائح', owner_id)
  on conflict (id) do nothing;

  -- المجموعات (المالك يُضاف عضوًا تلقائيًا بالـ trigger)
  insert into public.community_groups (id, community_id, name, description, privacy, created_by) values
    ('dddd0002-0000-4000-8000-000000000001', 'dddd0001-0000-4000-8000-000000000001', 'القرّاء', 'نقاش الكتب التي نقرؤها هذا الشهر', 'public', owner_id),
    ('dddd0002-0000-4000-8000-000000000002', 'dddd0001-0000-4000-8000-000000000001', 'الكتّاب', 'مساحة لمشاركة النصوص وتبادل الملاحظات', 'private', owner_id),
    ('dddd0002-0000-4000-8000-000000000003', 'dddd0001-0000-4000-8000-000000000001', 'مراجعات الروايات', 'تقييمات سريعة وآراء صريحة', 'public', owner_id),
    ('dddd0002-0000-4000-8000-000000000004', 'dddd0001-0000-4000-8000-000000000002', 'مطوّرو فلاتر', 'أسئلة وحلول وأدوات لمطوّري Flutter', 'public', owner_id),
    ('dddd0002-0000-4000-8000-000000000005', 'dddd0001-0000-4000-8000-000000000002', 'الأجهزة والمراجعات', 'تجارب الهواتف والحواسيب والإكسسوارات', 'private', owner_id),
    ('dddd0002-0000-4000-8000-000000000006', 'dddd0001-0000-4000-8000-000000000003', 'رحلات السعودية', 'وجهات داخلية وخطط رحلات قصيرة', 'public', owner_id)
  on conflict (id) do nothing;

  -- عضويات المجتمعات: المالك + حتى 4 حسابات أخرى موجودة (ليظهر عدد أعضاء)
  insert into public.community_members (community_id, user_id)
  select c.id, p.id
  from public.communities c
  cross join (select id from public.profiles order by created_at limit 5) p
  where c.id::text like 'dddd0001-%'
  on conflict do nothing;

  -- أعضاء المجموعات العامة: نفس الحسابات (المجموعات الخاصة يدخلها المالك فقط ليجرَّب طلب الانضمام)
  insert into public.group_members (group_id, user_id, status)
  select g.id, p.id, 'member'
  from public.community_groups g
  cross join (select id from public.profiles order by created_at limit 5) p
  where g.id::text like 'dddd0002-%' and g.privacy = 'public'
  on conflict do nothing;
end $$;
