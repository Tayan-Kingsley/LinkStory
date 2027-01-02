-- Allow public read of the single CSS payload while keeping writes admin-only.
grant usage on schema private to anon, authenticated;
grant select on private.linksigner_custom_css to anon, authenticated;
create policy linksigner_css_public_read on private.linksigner_custom_css
  for select to anon, authenticated using (true);

create or replace function public.linksigner_get_custom_css()
returns table(css text, updated_at timestamptz)
language sql stable security invoker set search_path = ''
as $$
  select c.css, c.updated_at from private.linksigner_custom_css c where c.id = 1;
$$;
revoke all on function public.linksigner_get_custom_css() from public;
grant execute on function public.linksigner_get_custom_css() to anon, authenticated;
