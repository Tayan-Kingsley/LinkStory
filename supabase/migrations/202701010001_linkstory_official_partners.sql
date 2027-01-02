-- LinkStory Official Partners: institutional profiles with isolated partner access.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.linkstory_partners (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,49}$'),
  name text not null check (char_length(btrim(name)) between 2 and 100),
  description text not null default '' check (char_length(description) <= 3000),
  logo_url text,
  website_url text,
  instagram_url text,
  tiktok_url text,
  youtube_url text,
  is_official boolean not null default true,
  is_published boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table private.linkstory_partners enable row level security;
revoke all on private.linkstory_partners from public, anon, authenticated;

create table if not exists private.linkstory_partner_members (
  partner_id uuid not null references private.linkstory_partners(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  member_role text not null default 'manager' check (member_role = 'manager'),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (partner_id, user_id)
);
alter table private.linkstory_partner_members enable row level security;
revoke all on private.linkstory_partner_members from public, anon, authenticated;

create table if not exists private.linkstory_partner_invites (
  id uuid primary key default gen_random_uuid(),
  partner_id uuid not null references private.linkstory_partners(id) on delete cascade,
  token uuid not null unique default gen_random_uuid(),
  created_by uuid references auth.users(id) on delete set null,
  expires_at timestamptz not null default (now() + interval '7 days'),
  accepted_by uuid references auth.users(id) on delete set null,
  accepted_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);
alter table private.linkstory_partner_invites enable row level security;
revoke all on private.linkstory_partner_invites from public, anon, authenticated;

create table if not exists private.linkstory_partner_mangas (
  partner_id uuid not null references private.linkstory_partners(id) on delete cascade,
  manga_id uuid not null references public.mangas(id) on delete cascade,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  primary key (partner_id, manga_id)
);
alter table private.linkstory_partner_mangas enable row level security;
revoke all on private.linkstory_partner_mangas from public, anon, authenticated;

create table if not exists private.linkstory_partner_audit (
  id uuid primary key default gen_random_uuid(),
  partner_id uuid references private.linkstory_partners(id) on delete set null,
  actor_id uuid references auth.users(id) on delete set null,
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
alter table private.linkstory_partner_audit enable row level security;
revoke all on private.linkstory_partner_audit from public, anon, authenticated;

create index if not exists linkstory_partner_members_user_idx on private.linkstory_partner_members(user_id) where active;
create index if not exists linkstory_partner_invites_token_idx on private.linkstory_partner_invites(token) where accepted_at is null and revoked_at is null;
create index if not exists linkstory_partner_mangas_order_idx on private.linkstory_partner_mangas(partner_id, sort_order);

create or replace function public.linkstory_admin_partners()
returns table (
  id uuid, slug text, name text, description text, logo_url text,
  website_url text, instagram_url text, tiktok_url text, youtube_url text,
  is_official boolean, is_published boolean, member_count bigint, manga_count bigint
)
language plpgsql stable security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not private.is_linkstory_admin() then
    raise exception 'Acesso restrito à administração' using errcode = '42501';
  end if;
  return query
    select p.id,p.slug,p.name,p.description,p.logo_url,p.website_url,p.instagram_url,p.tiktok_url,p.youtube_url,
      p.is_official,p.is_published,
      (select count(*) from private.linkstory_partner_members m where m.partner_id=p.id and m.active),
      (select count(*) from private.linkstory_partner_mangas pm join public.mangas g on g.id=pm.manga_id and g.status='published' where pm.partner_id=p.id)
    from private.linkstory_partners p order by p.created_at desc;
end;
$$;
revoke all on function public.linkstory_admin_partners() from public, anon;
grant execute on function public.linkstory_admin_partners() to authenticated;

create or replace function public.linkstory_admin_partner_save(
  p_partner_id uuid default null,
  p_slug text default null,
  p_name text default null,
  p_description text default '',
  p_logo_url text default null,
  p_website_url text default null,
  p_instagram_url text default null,
  p_tiktok_url text default null,
  p_youtube_url text default null,
  p_is_published boolean default false,
  p_manga_ids uuid[] default '{}'::uuid[]
) returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare v_id uuid; v_slug text := lower(btrim(coalesce(p_slug,''))); v_name text := btrim(coalesce(p_name,''));
begin
  if auth.uid() is null or not private.is_linkstory_admin() then
    raise exception 'Acesso restrito à administração' using errcode = '42501';
  end if;
  if v_slug !~ '^[a-z0-9][a-z0-9-]{1,49}$' then raise exception 'Identificador inválido. Use letras minúsculas, números e hífen.'; end if;
  if char_length(v_name) < 2 or char_length(v_name) > 100 then raise exception 'Nome do parceiro inválido.'; end if;
  if char_length(coalesce(p_description,'')) > 3000 then raise exception 'Descrição muito longa.'; end if;
  if exists (
    select 1 from unnest(array[p_logo_url,p_website_url,p_instagram_url,p_tiktok_url,p_youtube_url]) u
    where u is not null and btrim(u) <> '' and u !~* '^https?://'
  ) then raise exception 'Todos os links devem começar com https:// ou http://'; end if;

  if p_partner_id is null then
    insert into private.linkstory_partners(slug,name,description,logo_url,website_url,instagram_url,tiktok_url,youtube_url,is_published,created_by)
    values(v_slug,v_name,coalesce(p_description,''),nullif(btrim(p_logo_url),''),nullif(btrim(p_website_url),''),nullif(btrim(p_instagram_url),''),nullif(btrim(p_tiktok_url),''),nullif(btrim(p_youtube_url),''),coalesce(p_is_published,false),auth.uid())
    returning id into v_id;
    insert into private.linkstory_partner_audit(partner_id,actor_id,action,details) values(v_id,auth.uid(),'created',jsonb_build_object('slug',v_slug));
  else
    update private.linkstory_partners set slug=v_slug,name=v_name,description=coalesce(p_description,''),
      logo_url=nullif(btrim(p_logo_url),''),website_url=nullif(btrim(p_website_url),''),
      instagram_url=nullif(btrim(p_instagram_url),''),tiktok_url=nullif(btrim(p_tiktok_url),''),
      youtube_url=nullif(btrim(p_youtube_url),''),is_published=coalesce(p_is_published,false),updated_at=now()
    where id=p_partner_id returning id into v_id;
    if v_id is null then raise exception 'Parceiro não encontrado.'; end if;
    insert into private.linkstory_partner_audit(partner_id,actor_id,action,details) values(v_id,auth.uid(),'updated',jsonb_build_object('slug',v_slug,'published',p_is_published));
  end if;

  delete from private.linkstory_partner_mangas where partner_id=v_id;
  insert into private.linkstory_partner_mangas(partner_id,manga_id,sort_order)
  select v_id,x.manga_id,x.ordinality::integer
  from unnest(coalesce(p_manga_ids,'{}'::uuid[])) with ordinality as x(manga_id,ordinality)
  join public.mangas g on g.id=x.manga_id and g.status='published'
  on conflict(partner_id,manga_id) do update set sort_order=excluded.sort_order;

  return v_id;
end;
$$;
revoke all on function public.linkstory_admin_partner_save(uuid,text,text,text,text,text,text,text,text,boolean,uuid[]) from public, anon;
grant execute on function public.linkstory_admin_partner_save(uuid,text,text,text,text,text,text,text,text,boolean,uuid[]) to authenticated;

create or replace function public.linkstory_admin_partner_invite(p_partner_id uuid)
returns table(invite_token uuid, partner_slug text, expires_at timestamptz)
language plpgsql security definer
set search_path = ''
as $$
declare v_token uuid; v_slug text; v_exp timestamptz;
begin
  if auth.uid() is null or not private.is_linkstory_admin() then
    raise exception 'Acesso restrito à administração' using errcode = '42501';
  end if;
  select slug into v_slug from private.linkstory_partners where id=p_partner_id;
  if not found then raise exception 'Parceiro não encontrado.'; end if;
  update private.linkstory_partner_invites set revoked_at=now()
    where partner_id=p_partner_id and accepted_at is null and revoked_at is null;
  insert into private.linkstory_partner_invites(partner_id,created_by)
    values(p_partner_id,auth.uid()) returning token,linkstory_partner_invites.expires_at into v_token,v_exp;
  insert into private.linkstory_partner_audit(partner_id,actor_id,action) values(p_partner_id,auth.uid(),'invite_created');
  return query select v_token,v_slug,v_exp;
end;
$$;
revoke all on function public.linkstory_admin_partner_invite(uuid) from public, anon;
grant execute on function public.linkstory_admin_partner_invite(uuid) to authenticated;

create or replace function public.linkstory_accept_partner_invite(p_token uuid)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare v_inv private.linkstory_partner_invites%rowtype;
begin
  if auth.uid() is null then raise exception 'Entre na sua conta para aceitar o convite.' using errcode = '42501'; end if;
  select * into v_inv from private.linkstory_partner_invites
   where token=p_token and accepted_at is null and revoked_at is null and expires_at>now()
   for update;
  if not found then raise exception 'Convite inválido, expirado ou já utilizado.'; end if;
  insert into private.linkstory_partner_members(partner_id,user_id,member_role,active)
    values(v_inv.partner_id,auth.uid(),'manager',true)
    on conflict(partner_id,user_id) do update set active=true,member_role='manager';
  update private.linkstory_partner_invites set accepted_by=auth.uid(),accepted_at=now() where id=v_inv.id;
  insert into private.linkstory_partner_audit(partner_id,actor_id,action) values(v_inv.partner_id,auth.uid(),'invite_accepted');
  return v_inv.partner_id;
end;
$$;
revoke all on function public.linkstory_accept_partner_invite(uuid) from public, anon;
grant execute on function public.linkstory_accept_partner_invite(uuid) to authenticated;

create or replace function public.linkstory_my_partner_profiles()
returns table(id uuid,slug text,name text,description text,logo_url text,website_url text,instagram_url text,tiktok_url text,youtube_url text)
language plpgsql stable security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode='42501'; end if;
  return query
    select p.id,p.slug,p.name,p.description,p.logo_url,p.website_url,p.instagram_url,p.tiktok_url,p.youtube_url
    from private.linkstory_partners p
    join private.linkstory_partner_members m on m.partner_id=p.id
    where m.user_id=auth.uid() and m.active=true
    order by p.name;
end;
$$;
revoke all on function public.linkstory_my_partner_profiles() from public, anon;
grant execute on function public.linkstory_my_partner_profiles() to authenticated;

create or replace function public.linkstory_partner_update(
  p_partner_id uuid,p_description text,p_logo_url text,p_website_url text,
  p_instagram_url text,p_tiktok_url text,p_youtube_url text
) returns void
language plpgsql security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not exists(
    select 1 from private.linkstory_partner_members m
    where m.partner_id=p_partner_id and m.user_id=auth.uid() and m.active=true
  ) then raise exception 'Você não tem acesso a este perfil de parceiro.' using errcode='42501'; end if;
  if char_length(coalesce(p_description,''))>3000 then raise exception 'Descrição muito longa.'; end if;
  if exists(select 1 from unnest(array[p_logo_url,p_website_url,p_instagram_url,p_tiktok_url,p_youtube_url]) u where u is not null and btrim(u)<>'' and u !~* '^https?://') then
    raise exception 'Todos os links devem começar com https:// ou http://';
  end if;
  update private.linkstory_partners set description=coalesce(p_description,''),
    logo_url=nullif(btrim(p_logo_url),''),website_url=nullif(btrim(p_website_url),''),
    instagram_url=nullif(btrim(p_instagram_url),''),tiktok_url=nullif(btrim(p_tiktok_url),''),
    youtube_url=nullif(btrim(p_youtube_url),''),updated_at=now()
  where id=p_partner_id;
  insert into private.linkstory_partner_audit(partner_id,actor_id,action) values(p_partner_id,auth.uid(),'partner_profile_updated');
end;
$$;
revoke all on function public.linkstory_partner_update(uuid,text,text,text,text,text,text) from public, anon;
grant execute on function public.linkstory_partner_update(uuid,text,text,text,text,text,text) to authenticated;

create or replace function public.linkstory_public_partners()
returns table(slug text,name text,description text,logo_url text)
language sql stable security definer
set search_path = ''
as $$
  select p.slug,p.name,p.description,p.logo_url
  from private.linkstory_partners p
  where p.is_official=true and p.is_published=true
  order by p.created_at desc;
$$;
revoke all on function public.linkstory_public_partners() from public;
grant execute on function public.linkstory_public_partners() to anon, authenticated;

create or replace function public.linkstory_public_partner(p_slug text)
returns jsonb
language sql stable security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'slug',p.slug,'name',p.name,'description',p.description,'logo_url',p.logo_url,
    'website_url',p.website_url,'instagram_url',p.instagram_url,'tiktok_url',p.tiktok_url,'youtube_url',p.youtube_url,
    'is_official',p.is_official,
    'mangas',coalesce((
      select jsonb_agg(jsonb_build_object('id',g.id,'title',g.title,'cover_url',g.cover_url,'creator_name',coalesce(pr.display_name,pr.username,'Criador')) order by pm.sort_order,g.created_at desc)
      from private.linkstory_partner_mangas pm
      join public.mangas g on g.id=pm.manga_id and g.status='published'
      left join public.profiles pr on pr.id=g.creator_id
      where pm.partner_id=p.id
    ),'[]'::jsonb)
  )
  from private.linkstory_partners p
  where p.slug=lower(btrim(p_slug)) and p.is_official=true and p.is_published=true
  limit 1;
$$;
revoke all on function public.linkstory_public_partner(text) from public;
grant execute on function public.linkstory_public_partner(text) to anon, authenticated;

create or replace function public.linkstory_admin_partner_manga_search(p_query text)
returns table(id uuid,title text,creator_name text,cover_url text)
language plpgsql stable security definer
set search_path = ''
as $$
declare q text:=btrim(coalesce(p_query,''));
begin
  if auth.uid() is null or not private.is_linkstory_admin() then raise exception 'Acesso restrito à administração' using errcode='42501'; end if;
  if char_length(q)<2 then return; end if;
  return query select g.id,g.title,coalesce(pr.display_name,pr.username,'Criador'),g.cover_url
    from public.mangas g left join public.profiles pr on pr.id=g.creator_id
    where g.status='published' and g.title ilike '%'||q||'%'
    order by g.created_at desc limit 20;
end;
$$;
revoke all on function public.linkstory_admin_partner_manga_search(text) from public, anon;
grant execute on function public.linkstory_admin_partner_manga_search(text) to authenticated;

comment on schema private is 'Private application data; partner records and memberships are never directly exposed through the Data API.';
comment on table private.linkstory_partner_members is 'A partner member can manage only the linked institutional profile. This membership grants no LinkStory moderator or administrator privilege.';
comment on function public.linkstory_accept_partner_invite(uuid) is 'Redeems a single-use, expiring invitation for the authenticated user; it grants access only to one partner profile.';
