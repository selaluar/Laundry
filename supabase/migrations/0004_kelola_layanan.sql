-- =====================================================================
-- Laundry Isih Express: pemilik mengelola layanan & harga dari aplikasi
-- Jalankan SETELAH 0003_satuan_tambahan.sql.
--
--   * Semua staf aktif boleh MELIHAT layanan dan lama pengerjaan.
--   * Hanya PEMILIK yang boleh menambah, mengubah harga, atau menyembunyikan.
--   * Layanan yang sudah pernah dipakai tidak dihapus, cukup dinonaktifkan,
--     supaya riwayat nota lama tetap utuh.
-- =====================================================================

-- kode dibuat otomatis kalau aplikasi tidak mengisinya
alter table public.layanan alter column kode set default ('l-' || substr(gen_random_uuid()::text, 1, 8));
alter table public.durasi  alter column kode set default ('d-' || substr(gen_random_uuid()::text, 1, 8));

drop policy if exists "staf kelola layanan" on public.layanan;
drop policy if exists "staf kelola durasi"  on public.durasi;
drop policy if exists "staf lihat layanan"  on public.layanan;
drop policy if exists "staf lihat durasi"   on public.durasi;
drop policy if exists "pemilik tambah layanan" on public.layanan;
drop policy if exists "pemilik ubah layanan"   on public.layanan;
drop policy if exists "pemilik tambah durasi"  on public.durasi;
drop policy if exists "pemilik ubah durasi"    on public.durasi;

create policy "staf lihat layanan" on public.layanan
  for select to authenticated using (private.is_staf_aktif());
create policy "pemilik tambah layanan" on public.layanan
  for insert to authenticated with check (private.is_pemilik());
create policy "pemilik ubah layanan" on public.layanan
  for update to authenticated using (private.is_pemilik()) with check (private.is_pemilik());

create policy "staf lihat durasi" on public.durasi
  for select to authenticated using (private.is_staf_aktif());
create policy "pemilik tambah durasi" on public.durasi
  for insert to authenticated with check (private.is_pemilik());
create policy "pemilik ubah durasi" on public.durasi
  for update to authenticated using (private.is_pemilik()) with check (private.is_pemilik());

-- tidak ada izin hapus: nonaktifkan saja lewat kolom "aktif"
revoke delete on public.layanan, public.durasi from authenticated;
grant usage on sequence public.layanan_id_seq, public.durasi_id_seq to authenticated;

-- Contoh layanan lain (bisa diubah atau dinonaktifkan pemilik dari aplikasi)
insert into public.layanan (kode, nama, harga, satuan, urutan) values
  ('sp', 'Cuci sepatu',     25000, 'pasang', 5),
  ('kr', 'Cuci karpet',     15000, 'm2',     6),
  ('bn', 'Cuci boneka',     15000, 'pcs',    7),
  ('sb', 'Selimut tebal',   20000, 'pcs',    8)
on conflict (kode) do nothing;
