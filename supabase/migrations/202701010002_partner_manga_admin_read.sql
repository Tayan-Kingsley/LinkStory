-- Admin-only read helper for a partner's currently linked published manga.
create or replace function public.linkstory_admin_partner_mangas(p_partner_id uuid)
returns table(id uuid,title text,cover_url text)
language plpgsql stable security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not private.is_linkstory_admin() then
    raise exception 'Acesso restrito à administração' using errcode='42501';
  end if;
  return query
    select g.id,g.title,g.cover_url
    from private.linkstory_partner_mangas pm
    join public.mangas g on g.id=pm.manga_id and g.status='published'
    where pm.partner_id=p_partner_id
    order by pm.sort_order,g.created_at desc;
end;
$$;
revoke all on function public.linkstory_admin_partner_mangas(uuid) from public,anon;
grant execute on function public.linkstory_admin_partner_mangas(uuid) to authenticated;
