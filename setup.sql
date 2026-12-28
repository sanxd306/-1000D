-- รันใน Supabase > SQL Editor (รันครั้งเดียว)
create table public.members (email text primary key);
-- แก้เป็นอีเมล Google ของคุณและเพื่อน (ตัวพิมพ์เล็กทั้งหมด)
insert into public.members values ('you@gmail.com'), ('friend@gmail.com');

create function public.is_member() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.members where email = lower(auth.jwt()->>'email'));
$$;

create table public.albums (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 80),
  created_at timestamptz not null default now()
);
create table public.photos (
  id uuid primary key default gen_random_uuid(),
  album_id uuid not null references public.albums on delete cascade,
  path text not null unique,
  owner uuid not null default auth.uid(),
  created_at timestamptz not null default now()
);

alter table public.members enable row level security;
alter table public.albums enable row level security;
alter table public.photos enable row level security;
revoke all on public.members, public.albums, public.photos from anon, authenticated;
grant select, insert on public.albums to authenticated;
grant select, insert, delete on public.photos to authenticated;

create policy "read albums" on public.albums for select to authenticated using (public.is_member());
create policy "add albums" on public.albums for insert to authenticated with check (public.is_member());
create policy "read photos" on public.photos for select to authenticated using (public.is_member());
create policy "add photos" on public.photos for insert to authenticated
  with check (public.is_member() and owner = auth.uid() and path like auth.uid()::text || '/%');
create policy "delete own photos" on public.photos for delete to authenticated
  using (public.is_member() and owner = auth.uid());

-- ที่เก็บรูปแบบส่วนตัว จำกัด 5 MB และเฉพาะ JPEG
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 5242880, array['image/jpeg']);

create policy "read files" on storage.objects for select to authenticated
  using (bucket_id = 'photos' and public.is_member());
create policy "upload files" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and public.is_member() and (storage.foldername(name))[1] = auth.uid()::text);
create policy "delete own files" on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and public.is_member() and (storage.foldername(name))[1] = auth.uid()::text);
