-- Keep the public application RPC strict when an attachment is supplied.
create or replace function public.linkstory_submit_partner_application(
 p_company_name text,p_contact_name text,p_email text,p_requested_slug text,p_proposal text,
 p_website_url text default null,p_instagram_url text default null,
 p_attachment_path text default null,p_attachment_name text default null,p_attachment_type text default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare v_id uuid; v_email text:=lower(btrim(coalesce(p_email,''))); v_slug text:=lower(btrim(coalesce(p_requested_slug,'')));
begin
 if char_length(btrim(coalesce(p_company_name,''))) not between 2 and 100 then raise exception 'Informe o nome da editora.'; end if;
 if char_length(btrim(coalesce(p_contact_name,''))) not between 2 and 100 then raise exception 'Informe o nome do responsável.'; end if;
 if v_email !~ '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+[.][A-Za-z]{2,}$' then raise exception 'E-mail inválido.'; end if;
 if v_slug !~ '^[a-z0-9][a-z0-9-]{1,49}$' then raise exception 'Identificador inválido. Use letras minúsculas, números e hífen.'; end if;
 if char_length(btrim(coalesce(p_proposal,''))) not between 30 and 5000 then raise exception 'A proposta precisa ter entre 30 e 5.000 caracteres.'; end if;
 if p_website_url is not null and btrim(p_website_url)<>'' and p_website_url !~* '^https?://' then raise exception 'O site precisa começar com https:// ou http://'; end if;
 if p_instagram_url is not null and btrim(p_instagram_url)<>'' and p_instagram_url !~* '^https?://' then raise exception 'O Instagram precisa começar com https:// ou http://'; end if;
 if p_attachment_path is not null and (p_attachment_path !~ '^applications/[A-Za-z0-9_-]+[.](pdf|png|jpg|jpeg|webp)$' or coalesce(p_attachment_type,'') not in ('application/pdf','image/png','image/jpeg','image/webp')) then raise exception 'Anexo inválido.'; end if;
 if exists(select 1 from private.linkstory_partner_applications a where a.email=v_email and a.status='pending') then raise exception 'Já existe uma candidatura pendente com este e-mail.'; end if;
 insert into private.linkstory_partner_applications(company_name,contact_name,email,requested_slug,proposal,website_url,instagram_url,attachment_path,attachment_name,attachment_type)
 values(btrim(p_company_name),btrim(p_contact_name),v_email,v_slug,btrim(p_proposal),nullif(btrim(p_website_url),''),nullif(btrim(p_instagram_url),''),p_attachment_path,p_attachment_name,p_attachment_type)
 returning id into v_id; return v_id;
end; $$;
revoke all on function public.linkstory_submit_partner_application(text,text,text,text,text,text,text,text,text,text) from public;
grant execute on function public.linkstory_submit_partner_application(text,text,text,text,text,text,text,text,text,text) to anon,authenticated;