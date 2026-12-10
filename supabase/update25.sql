-- update25 full (ASCII only: safe to paste on mobile). Safe to run more than once.

create table if not exists public.communities (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 60),
  description text not null default '' check (char_length(description) <= 280),
  created_by uuid default auth.uid() references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists communities_name_idx on public.communities (lower(name));

create table if not exists public.community_members (
  community_id uuid not null references public.communities(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (community_id, user_id)
);
create index if not exists community_members_user_idx on public.community_members (user_id);

alter table public.communities enable row level security;
alter table public.community_members enable row level security;

drop policy if exists "communities read" on public.communities;
create policy "communities read" on public.communities for select to authenticated using (true);
drop policy if exists "communities insert own" on public.communities;
create policy "communities insert own" on public.communities for insert to authenticated with check (created_by = auth.uid());
drop policy if exists "communities update own" on public.communities;
create policy "communities update own" on public.communities for update to authenticated using (created_by = auth.uid()) with check (created_by = auth.uid());
drop policy if exists "communities delete own" on public.communities;
create policy "communities delete own" on public.communities for delete to authenticated using (created_by = auth.uid());

drop policy if exists "community members read" on public.community_members;
create policy "community members read" on public.community_members for select to authenticated using (true);
drop policy if exists "community members join" on public.community_members;
create policy "community members join" on public.community_members for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "community members leave" on public.community_members;
create policy "community members leave" on public.community_members for delete to authenticated using (user_id = auth.uid());

grant select, insert, update, delete on public.communities to authenticated;
grant select, insert, delete on public.community_members to authenticated;

create table if not exists public.community_groups (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities(id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 2 and 60),
  description text not null default '' check (char_length(description) <= 300),
  privacy text not null default 'public' check (privacy in ('public','private')),
  created_by uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists community_groups_community_idx on public.community_groups(community_id);

create table if not exists public.group_members (
  group_id uuid not null references public.community_groups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('owner','member')),
  status text not null default 'member' check (status in ('member','pending')),
  created_at timestamptz not null default now(),
  primary key (group_id, user_id)
);
create index if not exists group_members_user_idx on public.group_members(user_id);

create or replace function public.is_community_member(p_community uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from community_members where community_id = p_community and user_id = auth.uid());
$$;

create or replace function public.is_group_owner(p_group uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from group_members where group_id = p_group and user_id = auth.uid() and role = 'owner' and status = 'member');
$$;

alter table public.community_groups enable row level security;
alter table public.group_members enable row level security;

drop policy if exists groups_select on public.community_groups;
create policy groups_select on public.community_groups for select to authenticated using (true);
drop policy if exists groups_insert on public.community_groups;
create policy groups_insert on public.community_groups for insert to authenticated with check (created_by = auth.uid() and public.is_community_member(community_id));
drop policy if exists groups_update on public.community_groups;
create policy groups_update on public.community_groups for update to authenticated using (public.is_group_owner(id)) with check (public.is_group_owner(id));
drop policy if exists groups_delete on public.community_groups;
create policy groups_delete on public.community_groups for delete to authenticated using (public.is_group_owner(id));

drop policy if exists gm_select on public.group_members;
create policy gm_select on public.group_members for select to authenticated using (user_id = auth.uid() or public.is_group_owner(group_id));

create or replace function public.group_add_owner()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into group_members(group_id, user_id, role, status) values (new.id, new.created_by, 'owner', 'member');
  return new;
end $$;
drop trigger if exists trg_group_add_owner on public.community_groups;
create trigger trg_group_add_owner after insert on public.community_groups for each row execute function public.group_add_owner();

create or replace function public.list_community_groups(p_community uuid)
returns table (id uuid, community_id uuid, name text, description text, privacy text, members int, my_status text, is_owner boolean, pending_requests int)
language sql stable security definer set search_path = public as $$
  select g.id, g.community_id, g.name, g.description, g.privacy,
         (select count(*)::int from group_members m where m.group_id = g.id and m.status = 'member'),
         coalesce((select m.status from group_members m where m.group_id = g.id and m.user_id = auth.uid()), 'none'),
         exists (select 1 from group_members m where m.group_id = g.id and m.user_id = auth.uid() and m.role = 'owner' and m.status = 'member'),
         case when exists (select 1 from group_members m where m.group_id = g.id and m.user_id = auth.uid() and m.role = 'owner' and m.status = 'member')
              then (select count(*)::int from group_members m where m.group_id = g.id and m.status = 'pending')
              else 0 end
  from community_groups g
  where g.community_id = p_community
  order by g.created_at;
$$;

create or replace function public.join_community(p_community uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into community_members(community_id, user_id) values (p_community, auth.uid()) on conflict do nothing;
end $$;

create or replace function public.leave_community(p_community uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from community_groups g join group_members m on m.group_id = g.id where g.community_id = p_community and m.user_id = auth.uid() and m.role = 'owner') then
    raise exception 'owner_of_group';
  end if;
  delete from group_members m using community_groups g where m.group_id = g.id and g.community_id = p_community and m.user_id = auth.uid();
  delete from community_members where community_id = p_community and user_id = auth.uid();
end $$;

create or replace function public.join_group(p_group uuid)
returns text language plpgsql security definer set search_path = public as $$
declare g community_groups; s text;
begin
  select * into g from community_groups where id = p_group;
  if not found then raise exception 'not_found'; end if;
  if not is_community_member(g.community_id) then raise exception 'not_community_member'; end if;
  s := case g.privacy when 'public' then 'member' else 'pending' end;
  insert into group_members(group_id, user_id, status) values (p_group, auth.uid(), s) on conflict (group_id, user_id) do nothing;
  return coalesce((select status from group_members where group_id = p_group and user_id = auth.uid()), s);
end $$;

create or replace function public.leave_group(p_group uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if is_group_owner(p_group) then raise exception 'owner_cannot_leave'; end if;
  delete from group_members where group_id = p_group and user_id = auth.uid();
end $$;

create or replace function public.respond_group_request(p_group uuid, p_user uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_group_owner(p_group) then raise exception 'forbidden'; end if;
  if p_accept then
    update group_members set status = 'member' where group_id = p_group and user_id = p_user and status = 'pending';
  else
    delete from group_members where group_id = p_group and user_id = p_user and status = 'pending';
  end if;
end $$;

create or replace function public.group_privacy_changed()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.privacy = 'public' and old.privacy <> 'public' then
    update group_members set status = 'member' where group_id = new.id and status = 'pending';
  end if;
  return new;
end $$;
drop trigger if exists trg_group_privacy on public.community_groups;
create trigger trg_group_privacy after update of privacy on public.community_groups for each row execute function public.group_privacy_changed();

grant execute on function public.list_community_groups(uuid), public.join_community(uuid), public.leave_community(uuid), public.join_group(uuid), public.leave_group(uuid), public.respond_group_request(uuid, uuid, boolean) to authenticated;
