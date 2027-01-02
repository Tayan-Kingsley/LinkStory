-- Public partner applications with private attachments and approval-gated invitations.
create table if not exists private.linkstory_partner_applications (
  id uuid primary key default gen_random_uuid(),
  company_name text not null check (char_length(btrim(company_name)) between 2 and 100),
  contact_name text not null check (char_length(btrim(contact_name)) between 2 and 100),
  email text not null,
  requested_slug text not null check (requested_slug ~ '^[a-z0-9][a-z0-9-]{1,49}$'),
  proposal text not null check (char_length(btrim(proposal)) between 30 and 5000),
  website_url text,
  instagram_url text,
  attachment_path text,
  attachment_name text,
  attachment_type text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  review_note text,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  partner_id uuid references private.linkstory_partners(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table private.linkstory_partner_applications enable row level security;
revoke all on private.linkstory_partner_applications from public, anon, authenticated;
create index if not exists linkstory_partner_applications_queue_idx on private.linkstory_partner_applications(status,created_at desc);

alter table private.linkstory_partner_invites add column if not exists invite_email text;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('partner-applications','partner-applications',false,15728640,array['application/pdf','image/png','image/jpeg','image/webp'))
on conflict(id) do update set public=false,file_size_limit=15728640,allowed_mime_types=array['application/pdf','image/png','image/jpeg','image/webp'];

drop policy if exists "Partner application attachment upload" on storage.objects;
create policy "Partner application attachment upload" on storage.objects
for insert to anon, authenticated
with check (bucket_id='partner-applications' and name like 'applications/%');
drop policy if exists "Partner application attachment admin read" on storage.objects;
create policy "Partner application attachment admin read" on storage.objects
for select to authenticated
using (bucket_id='partner-applications' and private.is_linkstory_admin());

create or replace function public.linkstory_submit_partner_application(
 p_company_name text,p_contact_name text,p_email text,p_requested_slug text,p_proposal text,
 p_website_url text default null,p_instagram_url text default null,
 p_attachment_path text default null,p_attachment_name text default null,p_attachment_type text default null
) returns uuid
language plpgsql security definer set search_path=''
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
 returning id into v_id;
 return v_id;
end; $$;
revoke all on function public.linkstory_submit_partner_application(text,text,text,text,text,text,text,text,text,text) from public;
grant execute on function public.linkstory_submit_partner_application(text,text,text,text,text,text,text,text,text,text) to anon,authenticated;

create or replace function public.linkstory_admin_partner_applications()
returns table(id uuid,company_name text,contact_name text,email text,requested_slug text,proposal text,website_url text,instagram_url text,attachment_path text,attachment_name text,attachment_type text,status text,review_note text,created_at timestamptz)
language plpgsql stable security definer set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_linkstory_admin() then raise exception 'Acesso restrito à administração' using errcode='42501'; end if;
 return query select a.id,a.company_name,a.contact_name,a.email,a.requested_slug,a.proposal,a.website_url,a.instagram_url,a.attachment_path,a.attachment_name,a.attachment_type,a.status,a.review_note,a.created_at
 from private.linkstory_partner_applications a order by (a.status='pending') desc,a.created_at desc;
end; $$;
revoke all on function public.linkstory_admin_partner_applications() from public,anon;
grant execute on function public.linkstory_admin_partner_applications() to authenticated;

create or replace function public.linkstory_admin_review_partner_application(p_application_id uuid,p_decision text,p_review_note text default null)
returns table(partner_slug text,invite_token uuid,invite_email text)
language plpgsql security definer set search_path=''
as $$
declare a private.linkstory_partner_applications%rowtype; v_partner uuid; v_slug text; v_token uuid;
begin
 if auth.uid() is null or not private.is_linkstory_admin() then raise exception 'Acesso restrito à administração' using errcode='42501'; end if;
 if p_decision not in ('approved','rejected') then raise exception 'Decisão inválida.'; end if;
 select * into a from private.linkstory_partner_applications where id=p_application_id for update;
 if not found then raise exception 'Candidatura não encontrada.'; end if;
 if a.status<>'pending' then raise exception 'Esta candidatura já foi analisada.'; end if;
 if char_length(coalesce(p_review_note,''))>2000 then raise exception 'Observação muito longa.'; end if;
 if p_decision='rejected' then
   update private.linkstory_partner_applications set status='rejected',review_note=nullif(btrim(p_review_note),''),reviewed_by=auth.uid(),reviewed_at=now() where id=a.id;
   return query select null::text,null::uuid,a.email; return;
 end if;
 v_slug:=a.requested_slug;
 if exists(select 1 from private.linkstory_partners p where p.slug=v_slug) then
   v_slug:=left(v_slug,42)||'-'||substr(replace(a.id::text,'-',''),1,6);
 end if;
 insert into private.linkstory_partners(slug,name,description,website_url,instagram_url,is_official,is_published,created_by)
 values(v_slug,a.company_name,a.proposal,a.website_url,a.instagram_url,true,false,auth.uid()) returning id into v_partner;
 insert into private.linkstory_partner_invites(partner_id,created_by,invite_email)
 values(v_partner,auth.uid(),a.email) returning token into v_token;
 update private.linkstory_partner_applications set status='approved',review_note=nullif(btrim(p_review_note),''),reviewed_by=auth.uid(),reviewed_at=now(),partner_id=v_partner where id=a.id;
 insert into private.linkstory_partner_audit(partner_id,actor_id,action,details) values(v_partner,auth.uid(),'application_approved',jsonb_build_object('application_id',a.id,'invite_email',a.email));
 return query select v_slug,v_token,a.email;
end; $$;
revoke all on function public.linkstory_admin_review_partner_application(uuid,text,text) from public,anon;
grant execute on function public.linkstory_admin_review_partner_application(uuid,text,text) to authenticated;

create or replace function public.linkstory_accept_partner_invite(p_token uuid)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_inv private.linkstory_partner_invites%rowtype; v_email text:=lower(coalesce(auth.jwt()->>'email',''));
begin
 if auth.uid() is null then raise exception 'Entre na sua conta para aceitar o convite.' using errcode='42501'; end if;
 select * into v_inv from private.linkstory_partner_invites where token=p_token and accepted_at is null and revoked_at is null and expires_at>now() for update;
 if not found then raise exception 'Convite inválido, expirado ou já utilizado.'; end if;
 if v_inv.invite_email is not null and lower(v_inv.invite_email)<>v_email then raise exception 'Este convite foi enviado para outro e-mail.' using errcode='42501'; end if;
 if (select count(*) from private.linkstory_partner_members m where m.partner_id=v_inv.partner_id and m.active)>=3 then raise exception 'Esta editora já atingiu o limite de 3 contas.'; end if;
 if exists(select 1 from private.linkstory_partner_members m where m.user_id=auth.uid() and m.active and m.partner_id<>v_inv.partner_id) then raise exception 'Esta conta já está vinculada a outra editora.'; end if;
 insert into private.linkstory_partner_members(partner_id,user_id,member_role,active) values(v_inv.partner_id,auth.uid(),'manager',true)
 on conflict(partner_id,user_id) do update set active=true,member_role='manager';
 update private.linkstory_partner_invites set accepted_by=auth.uid(),accepted_at=now() where id=v_inv.id;
 insert into private.linkstory_partner_audit(partner_id,actor_id,action) values(v_inv.partner_id,auth.uid(),'invite_accepted');
 return v_inv.partner_id;
end; $$;
revoke all on function public.linkstory_accept_partner_invite(uuid) from public,anon;
grant execute on function public.linkstory_accept_partner_invite(uuid) to authenticated;
