-- =====================================================================
-- Laundry Jemur: pendaftaran akun dari aplikasi + persetujuan pemilik
-- Jalankan SETELAH 0001_skema_laundry.sql.
--
-- Aturannya:
--   * Orang pertama yang mendaftar otomatis menjadi PEMILIK dan langsung aktif.
--   * Pendaftar berikutnya menjadi KASIR dengan status menunggu (aktif = false)
--     dan tidak bisa melihat data apa pun sampai pemilik mengaktifkannya.
-- =====================================================================

create table if not exists public.staf (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  nama        text not null default '',
  email       text,
  peran       text not null default 'kasir' check (peran in ('pemilik', 'kasir')),
  aktif       boolean not null default false,
  created_at  timestamptz not null default now()
);
comment on table public.staf is 'Akun yang boleh memakai aplikasi. Kasir baru harus diaktifkan pemilik.';

-- ---------- Fungsi bantu untuk aturan keamanan ----------
-- Disimpan di skema 'private' supaya tidak bisa dipanggil langsung lewat API.
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

create or replace function private.is_staf_aktif()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.staf where user_id = auth.uid() and aktif);
$$;

create or replace function private.is_pemilik()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.staf where user_id = auth.uid() and aktif and peran = 'pemilik');
$$;

revoke execute on function private.is_staf_aktif() from public, anon;
revoke execute on function private.is_pemilik() from public, anon;
grant execute on function private.is_staf_aktif() to authenticated;
grant execute on function private.is_pemilik() to authenticated;

-- ---------- Otomatis buat baris staf saat ada akun baru ----------
create or replace function private.staf_dari_akun_baru()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  pertama boolean;
begin
  -- kunci tabel sebentar supaya dua pendaftar bersamaan tidak sama-sama jadi pemilik
  lock table public.staf in share row exclusive mode;
  select not exists (select 1 from public.staf) into pertama;

  insert into public.staf (user_id, nama, email, peran, aktif)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'nama'), ''), split_part(coalesce(new.email, ''), '@', 1)),
    new.email,
    case when pertama then 'pemilik' else 'kasir' end,
    pertama
  )
  on conflict (user_id) do nothing;
  return new;
end;
$$;

revoke execute on function private.staf_dari_akun_baru() from public, anon, authenticated;

drop trigger if exists staf_dari_akun_baru on auth.users;
create trigger staf_dari_akun_baru
  after insert on auth.users
  for each row execute function private.staf_dari_akun_baru();

-- Akun yang sudah ada sebelum file ini dijalankan: tetap aktif,
-- yang paling awal dibuat menjadi pemilik.
insert into public.staf (user_id, nama, email, peran, aktif)
select u.id,
       coalesce(nullif(trim(u.raw_user_meta_data ->> 'nama'), ''), split_part(coalesce(u.email, ''), '@', 1)),
       u.email,
       case when row_number() over (order by u.created_at) = 1
                 and not exists (select 1 from public.staf where peran = 'pemilik')
            then 'pemilik' else 'kasir' end,
       true
from auth.users u
on conflict (user_id) do nothing;

-- ---------- Aturan keamanan tabel staf ----------
alter table public.staf enable row level security;

drop policy if exists "lihat diri sendiri atau pemilik" on public.staf;
drop policy if exists "pemilik ubah staf" on public.staf;
drop policy if exists "pemilik hapus staf" on public.staf;

create policy "lihat diri sendiri atau pemilik" on public.staf
  for select to authenticated
  using (user_id = auth.uid() or private.is_pemilik());

create policy "pemilik ubah staf" on public.staf
  for update to authenticated
  using (private.is_pemilik())
  with check (private.is_pemilik());

create policy "pemilik hapus staf" on public.staf
  for delete to authenticated
  using (private.is_pemilik() and user_id <> auth.uid());

revoke all on public.staf from anon;
grant select, delete on public.staf to authenticated;
grant update (aktif, peran, nama) on public.staf to authenticated;

-- Pemilik tidak boleh menonaktifkan atau menurunkan dirinya sendiri
-- (supaya toko tidak kehilangan pemilik).
create or replace function public.staf_lindungi_pemilik()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if old.user_id = auth.uid() and (new.aktif = false or new.peran <> 'pemilik') and old.peran = 'pemilik' then
    raise exception 'Pemilik tidak bisa menonaktifkan atau menurunkan akunnya sendiri';
  end if;
  return new;
end;
$$;

drop trigger if exists staf_lindungi_pemilik on public.staf;
create trigger staf_lindungi_pemilik
  before update on public.staf
  for each row execute function public.staf_lindungi_pemilik();

-- ---------- Data toko: hanya staf AKTIF yang boleh akses ----------
drop policy if exists "staf kelola layanan"   on public.layanan;
drop policy if exists "staf kelola durasi"    on public.durasi;
drop policy if exists "staf kelola pelanggan" on public.pelanggan;
drop policy if exists "staf kelola transaksi" on public.transaksi;

create policy "staf kelola layanan"   on public.layanan   for all to authenticated
  using (private.is_staf_aktif()) with check (private.is_staf_aktif());
create policy "staf kelola durasi"    on public.durasi    for all to authenticated
  using (private.is_staf_aktif()) with check (private.is_staf_aktif());
create policy "staf kelola pelanggan" on public.pelanggan for all to authenticated
  using (private.is_staf_aktif()) with check (private.is_staf_aktif());
create policy "staf kelola transaksi" on public.transaksi for all to authenticated
  using (private.is_staf_aktif()) with check (private.is_staf_aktif());
