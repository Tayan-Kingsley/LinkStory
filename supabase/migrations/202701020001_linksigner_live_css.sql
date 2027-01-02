-- Linksigner live CSS storage: public read, LinkStory-admin-only writes.
create table if not exists private.linksigner_custom_css (
  id smallint primary key default 1 check (id = 1),
  css text not null default '',
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null,
  constraint linksigner_css_size check (octet_length(css) <= 200000)
);
alter table private.linksigner_custom_css enable row level security;
revoke all on private.linksigner_custom_css from public, anon, authenticated;
grant usage on schema private to anon, authenticated;
grant select on private.linksigner_custom_css to anon, authenticated;
create policy linksigner_css_public_read on private.linksigner_custom_css for select to anon, authenticated using (true);
insert into private.linksigner_custom_css(id, css) values (1, '') on conflict (id) do nothing;

create or replace function public.linksigner_get_custom_css()
returns table(css text, updated_at timestamptz)
language sql stable security invoker set search_path = ''
as $$
  select c.css, c.updated_at from private.linksigner_custom_css c where c.id = 1;
$$;
revoke all on function public.linksigner_get_custom_css() from public;
grant execute on function public.linksigner_get_custom_css() to anon, authenticated;

create or replace function public.linksigner_save_custom_css(p_css text)
returns timestamptz
language plpgsql security definer set search_path = ''
as $$
declare v_updated timestamptz;
begin
  if auth.uid() is null or not private.is_linkstory_admin() then
    raise exception 'Acesso restrito ao administrador do LinkStory' using errcode = '42501';
  end if;
  if p_css is null or octet_length(p_css) > 200000 then
    raise exception 'CSS inválido ou maior que 200 KB' using errcode = '22023';
  end if;
  insert into private.linksigner_custom_css(id, css, updated_at, updated_by)
  values (1, p_css, now(), auth.uid())
  on conflict (id) do update set css=excluded.css, updated_at=excluded.updated_at, updated_by=excluded.updated_by
  returning updated_at into v_updated;
  return v_updated;
end;
$$;
revoke all on function public.linksigner_save_custom_css(text) from public, anon;
grant execute on function public.linksigner_save_custom_css(text) to authenticated;
