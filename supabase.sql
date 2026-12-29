-- WISH. v1 — ejecutar UNA VEZ en un proyecto Supabase nuevo.
-- No incluye contraseñas ni claves privadas.
begin;

create table if not exists public.wish_admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create or replace function public.wish_is_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select exists(select 1 from public.wish_admins where user_id=auth.uid()) $$;
revoke all on function public.wish_is_admin() from public, anon, authenticated;
grant execute on function public.wish_is_admin() to authenticated;

create table if not exists public.wish_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null check(length(btrim(name)) between 1 and 60)
);
create unique index if not exists wish_category_unique on public.wish_categories(lower(name));
create table if not exists public.wish_lists (
  id uuid primary key default gen_random_uuid(),
  name text not null check(length(btrim(name)) between 1 and 80),
  description text not null default '',
  created_at timestamptz not null default now()
);
create table if not exists public.wish_items (
  id uuid primary key default gen_random_uuid(),
  name text not null check(length(btrim(name)) between 1 and 120),
  price numeric(12,2) check(price >= 0),
  category_id uuid references public.wish_categories(id) on delete set null,
  priority smallint not null default 3 check(priority between 1 and 5),
  tags text[] not null default '{}',
  description text not null default '',
  images jsonb not null default '[]'::jsonb check(jsonb_typeof(images)='array' and jsonb_array_length(images)<=6),
  links jsonb not null default '[]'::jsonb check(jsonb_typeof(links)='array' and jsonb_array_length(links)<=8),
  list_ids uuid[] not null default '{}',
  visible boolean not null default true,
  achieved boolean not null default false,
  created_at timestamptz not null default now()
);
create table if not exists public.wish_shares (
  id text primary key check(id ~ '^[0-9a-f]{32}$'),
  name text not null check(length(btrim(name)) between 1 and 100),
  list_id uuid references public.wish_lists(id) on delete cascade,
  category_id uuid references public.wish_categories(id) on delete cascade,
  tag text,
  max_price numeric(12,2) check(max_price>=0),
  created_at timestamptz not null default now()
);
create table if not exists public.wish_reservations (
  item_id uuid primary key references public.wish_items(id) on delete cascade,
  secret uuid not null,
  created_at timestamptz not null default now()
);

-- Solo administradores autorizados pueden leer o escribir en tablas editoriales.
-- Los visitantes no reciben los UUID de otros usuarios ni los secretos de reserva.
alter table public.wish_admins enable row level security;
alter table public.wish_reservations enable row level security;
revoke all on public.wish_admins,public.wish_reservations from anon,authenticated;
do $$
declare t text;
begin
  foreach t in array array['wish_categories','wish_lists','wish_items','wish_shares'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on public.%I from anon,authenticated',t);
    execute format('grant select,insert,update,delete on public.%I to authenticated',t);
    execute format('drop policy if exists wish_admin_only on public.%I',t);
    execute format('create policy wish_admin_only on public.%I for all to authenticated using (public.wish_is_admin()) with check (public.wish_is_admin())',t);
  end loop;
end $$;

-- Eliminar una lista limpia sus asociaciones y desactiva enlaces asociados.
create or replace function public.wish_remove_list_membership()
returns trigger language plpgsql security definer set search_path=''
as $$ begin update public.wish_items set list_ids=array_remove(list_ids,old.id) where old.id=any(list_ids); return old; end $$;
revoke all on function public.wish_remove_list_membership() from public,anon,authenticated;
drop trigger if exists wish_list_cleanup on public.wish_lists;
create trigger wish_list_cleanup after delete on public.wish_lists for each row execute function public.wish_remove_list_membership();

-- Comprobación centralizada: sin acceso a deseos privados ni conseguidos.
create or replace function public.wish_item_in_share(p_share text,p_item uuid)
returns boolean language sql stable security definer set search_path=''
as $$
select exists(
  select 1 from public.wish_items i
  where i.id=p_item and i.visible and not i.achieved and
  (
    p_share='main' or exists(
      select 1 from public.wish_shares s where s.id=p_share
      and (s.list_id is null or s.list_id=any(i.list_ids))
      and (s.category_id is null or s.category_id=i.category_id)
      and (s.tag is null or s.tag=any(i.tags))
      and (s.max_price is null or i.price<=s.max_price)
    )
  )
)
$$;
revoke all on function public.wish_item_in_share(text,uuid) from public,anon,authenticated;

create or replace function public.wish_public_catalog(p_share text default 'main')
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare title text;
begin
  if p_share='main' then title := 'Los deseos de Alejandro';
  else select name into title from public.wish_shares where id=p_share;
  end if;
  if title is null then return null; end if;
  return jsonb_build_object(
    'title',title,
    'categories',coalesce(
      (select jsonb_agg(jsonb_build_object('id',c.id,'name',c.name) order by c.name)
       from public.wish_categories c where exists (select 1 from public.wish_items i where i.category_id=c.id and public.wish_item_in_share(p_share,i.id))),
      '[]'::jsonb
    ),
    'items',coalesce(
      (select jsonb_agg(jsonb_build_object(
        'id',i.id,'name',i.name,'price',i.price,'category_id',i.category_id,
        'priority',i.priority,'tags',i.tags,'description',i.description,'images',i.images,
        'links',i.links,'visible',true,'achieved',false,'created_at',i.created_at,
        'reserved',exists(select 1 from public.wish_reservations r where r.item_id=i.id)
       ) order by i.created_at desc)
       from public.wish_items i where public.wish_item_in_share(p_share,i.id)),
       '[]'::jsonb
    )
  );
end $$;
revoke all on function public.wish_public_catalog(text) from public,anon,authenticated;
grant execute on function public.wish_public_catalog(text) to anon,authenticated;

-- La clave primaria de item_id evita reservas duplicadas aunque dos visitantes
-- pulsen al mismo tiempo. No se piden datos personales.
create or replace function public.wish_reserve(p_share text,p_item uuid,p_secret uuid)
returns boolean language plpgsql security definer set search_path=''
as $$
declare inserted uuid;
begin
  if p_secret is null or not public.wish_item_in_share(p_share,p_item) then return false; end if;
  insert into public.wish_reservations(item_id,secret) values(p_item,p_secret)
  on conflict (item_id) do nothing returning item_id into inserted;
  return inserted is not null;
end $$;
revoke all on function public.wish_reserve(text,uuid,uuid) from public,anon,authenticated;
grant execute on function public.wish_reserve(text,uuid,uuid) to anon,authenticated;
create or replace function public.wish_cancel_reservation(p_share text,p_item uuid,p_secret uuid)
returns boolean language plpgsql security definer set search_path=''
as $$
declare removed uuid;
begin
  if p_secret is null then return false; end if;
  -- El secreto aleatorio acredita la reserva aunque el enlace haya cambiado.
  delete from public.wish_reservations where item_id=p_item and secret=p_secret returning item_id into removed;
  return removed is not null;
end $$;
revoke all on function public.wish_cancel_reservation(text,uuid,uuid) from public,anon,authenticated;
grant execute on function public.wish_cancel_reservation(text,uuid,uuid) to anon,authenticated;

-- Bucket de imágenes públicas. Solo tú puedes subir y gestionar archivos.
-- Importante: un archivo subido es accesible para quien conozca su URL directa.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('wish-images','wish-images',true,4194304,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
drop policy if exists wish_image_insert on storage.objects;
create policy wish_image_insert on storage.objects for insert to authenticated
with check (bucket_id='wish-images' and public.wish_is_admin());
drop policy if exists wish_image_select on storage.objects;
create policy wish_image_select on storage.objects for select to authenticated
using (bucket_id='wish-images' and public.wish_is_admin());
drop policy if exists wish_image_delete on storage.objects;
create policy wish_image_delete on storage.objects for delete to authenticated
using (bucket_id='wish-images' and public.wish_is_admin());
drop policy if exists wish_image_update on storage.objects;
create policy wish_image_update on storage.objects for update to authenticated
using (bucket_id='wish-images' and public.wish_is_admin())
with check (bucket_id='wish-images' and public.wish_is_admin());

insert into public.wish_categories(name)
values ('Tecnología'),('Libros'),('Viajes'),('Fotografía'),('Hogar'),('Moda'),('Deporte'),('Experiencias')
on conflict do nothing;
commit;

-- PASO APARTE: crea un usuario desde Authentication > Users y copia su User UID.
-- Ejecuta después esta consulta sustituyendo el UUID:
-- insert into public.wish_admins(user_id) values ('TU-UUID-REAL'::uuid) on conflict do nothing;
