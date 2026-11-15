-- =====================================================================
-- Laundry Isih Express: harga & layanan sesuai rancangan (November 2026)
-- Jalankan SETELAH 0005_catatan_whatsapp.sql. Aman dijalankan ulang.
--
--   * Cuci setrika Reguler Rp7.000/kg, Express 1 hari Rp12.000/kg
--     (Express = harga layanan + biaya tambahan Rp5.000 per satuan).
--   * Layanan Kilat tidak dipakai lagi (disembunyikan, nota lama tetap utuh).
--   * Setiap layanan punya kelompok: kiloan, rumah (perlengkapan rumah),
--     atau barang (barang khusus). Dipakai formulir nota & laporan.
--   * Harga baru hanya berlaku untuk nota baru; nota lama tetap memakai
--     harga saat nota dibuat.
-- =====================================================================

-- ---------- Kelompok layanan ----------
alter table public.layanan add column if not exists kelompok text;

do $$ begin
  alter table public.layanan
    add constraint layanan_kelompok_check check (kelompok in ('kiloan', 'rumah', 'barang'));
exception when duplicate_object then null; end $$;

-- ---------- Lama pengerjaan: hanya Reguler & Express ----------
update public.durasi set nama = 'Reguler', jam = 48, biaya_tambah = 0,    aktif = true, urutan = 1 where kode = 'reg';
update public.durasi set nama = 'Express', jam = 24, biaya_tambah = 5000, aktif = true, urutan = 2 where kode = 'exp';
update public.durasi set aktif = false where kode = 'kil';

-- ---------- Layanan yang sudah ada: harga & kelompok baru ----------
update public.layanan set nama = 'Cuci setrika',      harga = 7000,  satuan = 'kg',     kelompok = 'kiloan', aktif = true, urutan = 1  where kode = 'cs';
update public.layanan set nama = 'Cuci kering lipat', harga = 5000,  satuan = 'kg',     kelompok = 'kiloan', aktif = true, urutan = 2  where kode = 'ck';
update public.layanan set nama = 'Setrika saja',      harga = 5000,  satuan = 'kg',     kelompok = 'kiloan', aktif = true, urutan = 3  where kode = 'st';
update public.layanan set nama = 'Bed cover',         harga = 25000, satuan = 'pcs',    kelompok = 'rumah',  aktif = true, urutan = 5  where kode = 'bc';
update public.layanan set nama = 'Selimut',           harga = 15000, satuan = 'pcs',    kelompok = 'rumah',  aktif = true, urutan = 6  where kode = 'sb';
update public.layanan set nama = 'Karpet',            harga = 15000, satuan = 'm2',     kelompok = 'rumah',  aktif = true, urutan = 8  where kode = 'kr';
update public.layanan set nama = 'Cuci sepatu',       harga = 25000, satuan = 'pasang', kelompok = 'barang', aktif = true, urutan = 9  where kode = 'sp';
update public.layanan set nama = 'Boneka',            harga = 20000, satuan = 'pcs',    kelompok = 'barang', aktif = true, urutan = 11 where kode = 'bn';

-- ---------- Layanan baru ----------
insert into public.layanan (kode, nama, harga, satuan, kelompok, urutan) values
  ('spr', 'Sprei + sarung bantal', 12000, 'pcs', 'rumah',  4),
  ('gd',  'Gorden',                12000, 'kg',  'rumah',  7),
  ('tas', 'Cuci tas',              30000, 'pcs', 'barang', 10),
  ('js',  'Jas / blazer',          25000, 'pcs', 'barang', 12)
on conflict (kode) do nothing;

-- Layanan buatan pemilik yang belum punya kelompok masuk "Barang khusus"
-- kalau dihitung per buah, atau "Kiloan" kalau per kg.
update public.layanan
   set kelompok = case when satuan = 'kg' then 'kiloan' else 'barang' end
 where kelompok is null;
