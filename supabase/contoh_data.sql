-- Contoh data untuk mencoba aplikasi (opsional).
-- Jalankan di SQL Editor SETELAH 0001_skema_laundry.sql.
-- Hapus nanti dengan: delete from transaksi; delete from pelanggan;

with p as (
  insert into public.pelanggan (nama, no_wa) values
    ('Rina Marlina', '0812 7744 3021'),
    ('Dedi Saputra', '0813 6612 0987'),
    ('Siti Aminah',  '0852 6743 1190'),
    ('Budi Hartono', '0821 7865 4412')
  on conflict do nothing
  returning id, nama
)
insert into public.transaksi (pelanggan_id, layanan_id, durasi_id, jumlah, lunas, catatan, masuk_at, status)
select p.id,
       (select id from public.layanan where kode = x.layanan),
       (select id from public.durasi  where kode = x.durasi),
       x.jumlah, x.lunas, x.catatan, now() - x.umur, x.status::public.status_cucian
from p
join (values
  ('Rina Marlina', 'cs', 'reg', 4.5, true,  'Pisahkan baju putih',    interval '10 hours', 'dicuci'),
  ('Dedi Saputra', 'bc', 'reg', 2.0, false, null,                     interval '30 hours', 'selesai'),
  ('Siti Aminah',  'ck', 'exp', 6.0, true,  null,                     interval '28 hours', 'diambil'),
  ('Budi Hartono', 'cs', 'exp', 3.0, true,  'Lipat, jangan digantung', interval '26 hours', 'selesai')
) as x(nama, layanan, durasi, jumlah, lunas, catatan, umur, status) on x.nama = p.nama;
