-- إيقاف تنشيط الحساب مؤقتاً (بمدة) + حذفه نهائياً
alter table public.profiles add column if not exists deactivated_until timestamptz;

create or replace function public.deactivate_account(p_days int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_days not in (15, 30, 90, 180, 365) then raise exception 'bad duration'; end if;
  update public.profiles
     set deactivated_until = now() + make_interval(days => p_days)
   where id = auth.uid();
end;
$$;

create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  delete from auth.users where id = auth.uid();
end;
$$;

grant execute on function public.deactivate_account(int) to authenticated;
grant execute on function public.delete_my_account() to authenticated;
