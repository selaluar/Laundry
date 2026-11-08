-- Laundry Isih Express: catat kapan kasir mengirim pesan WhatsApp ke pelanggan.
--   wa_konfirmasi_at : pesan "pesanan diterima" (rincian, biaya, perkiraan selesai)
--   wa_selesai_at    : pesan "cucian sudah selesai, siap diambil"
-- Jalankan SETELAH 0004_kelola_layanan.sql.

alter table public.transaksi add column if not exists wa_konfirmasi_at timestamptz;
alter table public.transaksi add column if not exists wa_selesai_at    timestamptz;

-- View ditambah dua kolom di bagian akhir (urutan kolom lama tidak berubah)
create or replace view public.v_transaksi
with (security_invoker = true) as
select
  t.id,
  t.no_nota,
  lpad(t.no_nota::text, 4, '0') as nota,
  t.pelanggan_id,
  p.nama        as nama_pelanggan,
  p.no_wa,
  p.no_wa_angka,
  t.layanan_id, t.nama_layanan, t.satuan, t.harga_satuan,
  t.durasi_id,  t.nama_durasi,  t.durasi_jam, t.biaya_tambah,
  t.jumlah, t.total, t.status, t.lunas, t.catatan,
  t.masuk_at, t.target_selesai_at, t.selesai_at, t.diambil_at,
  t.created_at, t.updated_at,
  t.wa_konfirmasi_at, t.wa_selesai_at
from public.transaksi t
join public.pelanggan p on p.id = t.pelanggan_id;

grant select on public.v_transaksi to authenticated;
