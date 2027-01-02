create or replace function public.is_creator(uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path=''
as $$
 select exists(select 1 from public.profiles p where p.id=uid and p.role::text='criador')
 or exists(select 1 from private.linkstory_partner_members pm where pm.user_id=uid and pm.active=true);
$$;
revoke all on function public.is_creator(uuid) from public;
grant execute on function public.is_creator(uuid) to anon,authenticated;

create or replace function private.linkstory_partner_member_for_manga(p_manga_id uuid,p_user_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$
 select exists(select 1 from private.linkstory_partner_mangas pm join private.linkstory_partner_members m on m.partner_id=pm.partner_id and m.active=true where pm.manga_id=p_manga_id and m.user_id=p_user_id);
$$;
revoke all on function private.linkstory_partner_member_for_manga(uuid,uuid) from public,anon;
grant execute on function private.linkstory_partner_member_for_manga(uuid,uuid) to authenticated;

create or replace function private.linkstory_attach_partner_manga()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_partner_id uuid; v_count integer;
begin
 select m.partner_id into v_partner_id from private.linkstory_partner_members m where m.user_id=auth.uid() and m.active=true order by m.created_at limit 1;
 if v_partner_id is null then return new; end if;
 perform 1 from private.linkstory_partners p where p.id=v_partner_id for update;
 select count(*) into v_count from private.linkstory_partner_mangas pm where pm.partner_id=v_partner_id;
 if v_count>=10 then raise exception 'Esta editora atingiu o limite inicial de 10 mangás. Fale com a administração do LinkStory para solicitar uma ampliação.' using errcode='23514'; end if;
 insert into private.linkstory_partner_mangas(partner_id,manga_id,sort_order) values(v_partner_id,new.id,coalesce((select max(sort_order)+1 from private.linkstory_partner_mangas where partner_id=v_partner_id),0)) on conflict(partner_id,manga_id) do nothing;
 return new;
end; $$;
revoke all on function private.linkstory_attach_partner_manga() from public,anon,authenticated;
drop trigger if exists linkstory_attach_partner_manga_after_insert on public.mangas;
create trigger linkstory_attach_partner_manga_after_insert after insert on public.mangas for each row execute function private.linkstory_attach_partner_manga();

create or replace function public.linkstory_partner_my_mangas(p_partner_id uuid)
returns table(id uuid,title text,status text,creator_id uuid,creator_name text,cover_url text,created_at timestamptz,can_manage boolean)
language plpgsql stable security definer set search_path=''
as $$
begin
 if auth.uid() is null or not exists(select 1 from private.linkstory_partner_members m where m.partner_id=p_partner_id and m.user_id=auth.uid() and m.active=true) then raise exception 'Você não tem acesso a este catálogo.' using errcode='42501'; end if;
 return query select g.id,g.title,g.status,g.creator_id,coalesce(pr.display_name,pr.username,'Criador'),g.cover_url,g.created_at,(g.creator_id=auth.uid())
 from private.linkstory_partner_mangas pm join public.mangas g on g.id=pm.manga_id left join public.profiles pr on pr.id=g.creator_id
 where pm.partner_id=p_partner_id order by g.created_at desc;
end; $$;
revoke all on function public.linkstory_partner_my_mangas(uuid) from public,anon;
grant execute on function public.linkstory_partner_my_mangas(uuid) to authenticated;

create or replace function public.linkstory_admin_partner_invite(p_partner_id uuid)
returns table(invite_token uuid,partner_slug text,expires_at timestamptz)
language plpgsql security definer set search_path=''
as $$
declare v_token uuid; v_slug text; v_exp timestamptz; v_count integer;
begin
 if auth.uid() is null or not private.is_linkstory_admin() then raise exception 'Acesso restrito à administração' using errcode='42501'; end if;
 select slug into v_slug from private.linkstory_partners where id=p_partner_id for update;
 if not found then raise exception 'Parceiro não encontrado.'; end if;
 select count(*) into v_count from private.linkstory_partner_members where partner_id=p_partner_id and active=true;
 if v_count>=3 then raise exception 'Limite de 3 acessos por parceiro atingido.'; end if;
 update private.linkstory_partner_invites set revoked_at=now() where partner_id=p_partner_id and accepted_at is null and revoked_at is null;
 insert into private.linkstory_partner_invites(partner_id,created_by) values(p_partner_id,auth.uid()) returning token,linkstory_partner_invites.expires_at into v_token,v_exp;
 insert into private.linkstory_partner_audit(partner_id,actor_id,action) values(p_partner_id,auth.uid(),'invite_created');
 return query select v_token,v_slug,v_exp;
end; $$;
revoke all on function public.linkstory_admin_partner_invite(uuid) from public,anon;
grant execute on function public.linkstory_admin_partner_invite(uuid) to authenticated;

create or replace function public.linkstory_accept_partner_invite(p_token uuid)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_inv private.linkstory_partner_invites%rowtype; v_count integer;
begin
 if auth.uid() is null then raise exception 'Entre na sua conta para aceitar o convite.' using errcode='42501'; end if;
 select * into v_inv from private.linkstory_partner_invites where token=p_token and accepted_at is null and revoked_at is null and expires_at>now() for update;
 if not found then raise exception 'Convite inválido, expirado ou já utilizado.'; end if;
 perform 1 from private.linkstory_partners where id=v_inv.partner_id for update;
 select count(*) into v_count from private.linkstory_partner_members where partner_id=v_inv.partner_id and active=true;
 if not exists(select 1 from private.linkstory_partner_members where partner_id=v_inv.partner_id and user_id=auth.uid() and active=true) and v_count>=3 then raise exception 'Esta editora já possui 3 acessos ativos. Peça ao LinkStory para liberar uma vaga.' using errcode='23514'; end if;
 if exists(select 1 from private.linkstory_partner_members where user_id=auth.uid() and active=true and partner_id<>v_inv.partner_id) then raise exception 'Esta conta já está vinculada a outro parceiro. Use uma conta separada para cada editora.' using errcode='23514'; end if;
 insert into private.linkstory_partner_members(partner_id,user_id,member_role,active) values(v_inv.partner_id,auth.uid(),'manager',true) on conflict(partner_id,user_id) do update set active=true,member_role='manager';
 update private.linkstory_partner_invites set accepted_by=auth.uid(),accepted_at=now() where id=v_inv.id;
 insert into private.linkstory_partner_audit(partner_id,actor_id,action) values(v_inv.partner_id,auth.uid(),'invite_accepted');
 return v_inv.partner_id;
end; $$;
revoke all on function public.linkstory_accept_partner_invite(uuid) from public,anon;
grant execute on function public.linkstory_accept_partner_invite(uuid) to authenticated;
comment on function public.is_creator(uuid) is 'Creator access includes active, invited partner staff; it never grants LinkStory administration privileges.';
comment on function public.linkstory_partner_my_mangas(uuid) is 'Lists only the requesting member partner catalog; publishing and editing remain limited to the member own works.';
