-- عرض المتابَعين / المتابِعين / الأصدقاء لأي ملف + إدارة المتابِعين.
-- شغّله مرة واحدة في SQL Editor.

-- قائمة الاتصالات لمستخدم: p_kind = followers | following | friends
-- تراعي الخصوصية: الحساب الخاص لا تُعرض قوائمه إلا لصاحبه وأصدقائه،
-- وتستثني المحظورين في أي اتجاه بيني وبينهم.
create or replace function public.profile_connections(p_user uuid, p_kind text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  priv boolean;
  res jsonb;
begin
  if me is null then raise exception 'not_signed_in'; end if;
  if p_kind not in ('followers','following','friends') then
    raise exception 'invalid_kind';
  end if;

  select is_private into priv from public.profiles where id = p_user;
  if priv is null then return '[]'::jsonb; end if;
  if priv and p_user <> me and not public.is_friend(me, p_user) then
    return '[]'::jsonb;
  end if;

  with ids as (
    select case p_kind
             when 'followers' then f.follower_id
             when 'following' then f.following_id
           end as uid,
           f.created_at as at
      from public.follows f
     where (p_kind = 'followers' and f.following_id = p_user)
        or (p_kind = 'following' and f.follower_id = p_user)
    union all
    select case when fr.requester_id = p_user then fr.addressee_id else fr.requester_id end,
           fr.created_at
      from public.friendships fr
     where p_kind = 'friends' and fr.status = 'accepted'
       and (fr.requester_id = p_user or fr.addressee_id = p_user)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id,
           'name', p.name,
           'handle', p.handle,
           'color_value', p.color_value,
           'bio', coalesce(p.bio, ''),
           'avatar_url', case when public.can_view_media(p.id, 'avatar')
                              then (select url from public.profile_avatars where user_id = p.id) end
         ) order by ids.at desc), '[]'::jsonb)
    into res
    from ids
    join public.profiles p on p.id = ids.uid
   where p.id = me or not public.is_blocked_pair(me, p.id);

  return res;
end;
$$;
grant execute on function public.profile_connections(uuid, text) to authenticated;

-- إزالة متابِع (يتوقف عن متابعتي) مع إنهاء الصداقة إن وُجدت،
-- لأن الصداقة تشترط متابعة متبادلة.
create or replace function public.remove_follower(p_follower uuid)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not_signed_in'; end if;
  delete from public.follows
   where follower_id = p_follower and following_id = me;
  delete from public.friendships
   where status = 'accepted'
     and ((requester_id = me and addressee_id = p_follower)
       or (requester_id = p_follower and addressee_id = me));
end;
$$;
grant execute on function public.remove_follower(uuid) to authenticated;
