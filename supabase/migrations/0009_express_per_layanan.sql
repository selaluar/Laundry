-- 0009: Express hanya untuk layanan tertentu, Reguler tanpa biaya tambah.
-- Harga layanan sudah termasuk pengerjaan biasa (2 hari). Express adalah biaya
-- tambah per satuan (mis. +Rp3.000/kg) dan hanya muncul untuk layanan yang
-- ditandai boleh_express. Pemilik bisa mengubah tanda ini dan biayanya di aplikasi.

alter table public.layanan
  add column if not exists boleh_express boolean not null default false;

comment on column public.layanan.boleh_express is
  'true = pilihan Express (lama pengerjaan berbiaya tambah) muncul saat transaksi layanan ini.';

-- Awal: cuci lipat, cuci setrika, dan setrika boleh express.
update public.layanan
   set boleh_express = true
 where nama ilike '%cuci lipat%'
    or nama ilike '%cuci setrika%'
    or nama ilike 'setrika%';

-- Reguler sudah termasuk di harga layanan.
update public.durasi set biaya_tambah = 0 where nama ilike 'reguler%';

-- Express 1 hari: +Rp3.000 per satuan.
update public.durasi set biaya_tambah = 3000 where nama ilike 'expres%' and jam = 24;
