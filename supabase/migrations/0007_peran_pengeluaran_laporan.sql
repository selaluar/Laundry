-- =====================================================================
-- Laundry Isih Express: peran, pengeluaran, riwayat, dan laporan (24 Nov 2026)
-- Jalankan SETELAH 0006_harga_rancangan.sql. Aman dijalankan ulang.
--
--   * Hak akses per peran (pemilik / kasir) di semua tabel (Row Level Security).
--   * Nota tidak bisa dihapus, hanya dibatalkan dengan alasan; nota batal terkunci.
--   * Waktu & metode bayar (tunai / QRIS / transfer) -> uang masuk menurut tanggal bayar.
--   * Nomor WA dirapikan ke format 62 (0812... = +62 812... = pelanggan yang sama).
--   * Pengeluaran + kategori + pengeluaran rutin, foto nota di Storage.
--   * Riwayat harga dan log aktivitas otomatis (tidak bisa diubah/dihapus).
--   * Pengaturan toko & template pesan WA.
--   * Fungsi laporan untuk Beranda, Laporan, grafik batang, dan grafik pie.
-- =====================================================================

-- ---------- Tipe data baru ----------
do $$ begin
  create type public.metode_bayar as enum ('tunai', 'qris', 'transfer');
exception when duplicate_object then null; end $$;


-- =====================================================================
-- 1. PERAN: tabel public.staf (0002) dengan peran pemilik / kasir,
--    fungsi private.is_pemilik() dan private.is_staf_aktif().
--    Akun yang sudah mencatat pengeluaran tidak bisa dihapus (foreign key),
--    cukup dinonaktifkan supaya isian lamanya tetap ada.
-- =====================================================================

create or replace function public.rapikan_wa(p text)
returns text
language sql immutable
set search_path = public
as $$
  -- 0812-3456-7890 / +62 812... / 812... -> 6281234567890
  select nullif(
    regexp_replace(
      regexp_replace(regexp_replace(coalesce(p, ''), '\D', '', 'g'), '^0', '62'),
      '^8', '628'),
    '');
$$;

-- =====================================================================
-- 2. LAYANAN & LAMA PENGERJAAN: kelompok + harga baru
-- =====================================================================
alter table public.layanan add column if not exists kelompok text;
update public.layanan set kelompok = case when satuan = 'kg' then 'kiloan' else 'barang' end where kelompok is null;
alter table public.layanan alter column kelompok set default 'kiloan';
alter table public.layanan alter column kelompok set not null;
alter table public.layanan
  add column if not exists pisah_durasi boolean not null default false,
  add column if not exists label_satuan text,
  add column if not exists updated_at timestamptz not null default now();

do $$ begin
  alter table public.layanan add constraint layanan_kelompok_check check (kelompok in ('kiloan', 'rumah', 'barang'));
exception when duplicate_object then null; end $$;

comment on column public.layanan.kelompok is 'kiloan | rumah (perlengkapan rumah) | barang (barang khusus); dipakai formulir & grafik pie';
comment on column public.layanan.pisah_durasi is 'true: di grafik pie dipisah per lama pengerjaan (Cuci setrika Reguler / Express)';
comment on column public.layanan.label_satuan is 'Nama satuan tampil (set, m²); kosong = pakai satuan';

alter table public.durasi
  add column if not exists updated_at timestamptz not null default now();
comment on table public.durasi is 'Lama pengerjaan: Reguler 2 hari, Express 1 hari.';

-- daftar harga 12 Nov 2026 (harga = tarif Reguler; Express menambah biaya per satuan)
-- 12 layanan sesuai rancangan (harga = tarif Reguler)
insert into public.layanan (kode, nama, harga, satuan, label_satuan, kelompok, pisah_durasi, urutan) values
  ('cs',  'Cuci setrika',          7000,  'kg',     null,  'kiloan', true,  1),
  ('ck',  'Cuci kering lipat',     5000,  'kg',     null,  'kiloan', false, 2),
  ('st',  'Setrika saja',          5000,  'kg',     null,  'kiloan', false, 3),
  ('spr', 'Sprei + sarung bantal', 12000, 'pcs',    'set', 'rumah',  false, 4),
  ('bc',  'Bed cover',             25000, 'pcs',    null,  'rumah',  false, 5),
  ('sb',  'Selimut',               15000, 'pcs',    null,  'rumah',  false, 6),
  ('gd',  'Gorden',                12000, 'kg',     null,  'rumah',  false, 7),
  ('kr',  'Karpet',                15000, 'm2',     'm²',  'rumah',  false, 8),
  ('sp',  'Cuci sepatu',           25000, 'pasang', null,  'barang', false, 9),
  ('tas', 'Cuci tas',              30000, 'pcs',    null,  'barang', false, 10),
  ('bn',  'Boneka',                20000, 'pcs',    null,  'barang', false, 11),
  ('js',  'Jas / blazer',          25000, 'pcs',    null,  'barang', false, 12)
on conflict (kode) do update set
  nama = excluded.nama, harga = excluded.harga, satuan = excluded.satuan,
  label_satuan = excluded.label_satuan, kelompok = excluded.kelompok,
  pisah_durasi = excluded.pisah_durasi, urutan = excluded.urutan, aktif = true, updated_at = now();

insert into public.durasi (kode, nama, jam, biaya_tambah, urutan) values
  ('reg', 'Reguler', 48, 0,    1),
  ('exp', 'Express', 24, 5000, 2)
on conflict (kode) do update set
  nama = excluded.nama, jam = excluded.jam, biaya_tambah = excluded.biaya_tambah,
  urutan = excluded.urutan, aktif = true, updated_at = now();

-- Kilat dihapus; kalau sudah pernah dipakai nota, cukup dinonaktifkan
do $$ begin
  if exists (select 1 from public.transaksi t join public.durasi d on d.id = t.durasi_id where d.kode = 'kil') then
    update public.durasi set aktif = false where kode = 'kil';
  else
    delete from public.durasi where kode = 'kil';
  end if;
end $$;


-- =====================================================================
-- 3. TRANSAKSI: kolom tambahan, batal, bayar, WA
-- =====================================================================
alter table public.transaksi
  add column if not exists kelompok         text not null default 'kiloan',
  add column if not exists pisah_durasi     boolean not null default false,
  add column if not exists label_satuan     text,
  add column if not exists metode_bayar     public.metode_bayar,
  add column if not exists dibayar_at       timestamptz,
  add column if not exists dibatalkan_at    timestamptz,
  add column if not exists dibatalkan_oleh  uuid,
  add column if not exists alasan_batal     text,
  add column if not exists wa_selesai_at    timestamptz,
  add column if not exists wa_pengingat_at  timestamptz,
  add column if not exists diubah_oleh      uuid;

do $$ begin
  alter table public.transaksi add constraint transaksi_alasan_batal_check
    check (dibatalkan_at is null or length(trim(coalesce(alasan_batal, ''))) > 0);
exception when duplicate_object then null; end $$;

comment on column public.transaksi.masuk_at   is 'Waktu kejadian (bisa diisi mundur); laporan memakai kolom ini';
comment on column public.transaksi.created_at is 'Waktu input (otomatis)';
comment on column public.transaksi.dibayar_at is 'Waktu bayar; uang masuk dihitung menurut kolom ini';
comment on column public.transaksi.wa_konfirmasi_at is 'Terakhir tombol Kirim nota ke WA ditekan';

create index if not exists transaksi_dibayar_idx on public.transaksi (dibayar_at) where dibayar_at is not null;
create index if not exists transaksi_aktif_masuk_idx on public.transaksi (masuk_at) where dibatalkan_at is null;

-- isi kolom baru untuk nota lama
update public.transaksi t
   set kelompok = l.kelompok,
       pisah_durasi = l.pisah_durasi,
       label_satuan = l.label_satuan
  from public.layanan l
 where l.id = t.layanan_id;

update public.transaksi
   set dibayar_at = coalesce(diambil_at, masuk_at),
       metode_bayar = coalesce(metode_bayar, 'tunai')
 where lunas and dibayar_at is null;

create or replace function public.transaksi_sebelum_simpan()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  l public.layanan%rowtype;
  d public.durasi%rowtype;
begin
  if tg_op = 'UPDATE' and old.dibatalkan_at is not null then
    raise exception 'Nota #% sudah dibatalkan dan tidak bisa diubah', lpad(old.no_nota::text, 4, '0');
  end if;

  -- salin harga layanan saat dibuat atau saat layanan diganti
  if tg_op = 'INSERT' or new.layanan_id is distinct from old.layanan_id then
    select * into l from public.layanan where id = new.layanan_id;
    if not found or not l.aktif then
      raise exception 'Layanan tidak ditemukan atau sudah tidak aktif';
    end if;
    new.nama_layanan := l.nama;
    new.satuan       := l.satuan;
    new.label_satuan := l.label_satuan;
    new.kelompok     := l.kelompok;
    new.pisah_durasi := l.pisah_durasi;
    new.harga_satuan := l.harga;
  end if;

  -- salin lama pengerjaan & biaya tambahan, hitung target selesai
  if tg_op = 'INSERT' or new.durasi_id is distinct from old.durasi_id
     or new.masuk_at is distinct from old.masuk_at then
    select * into d from public.durasi where id = new.durasi_id;
    if not found or (not d.aktif and (tg_op = 'INSERT' or new.durasi_id is distinct from old.durasi_id)) then
      raise exception 'Lama pengerjaan tidak ditemukan atau sudah tidak aktif';
    end if;
    if tg_op = 'INSERT' or new.durasi_id is distinct from old.durasi_id then
      new.nama_durasi  := d.nama;
      new.durasi_jam   := d.jam;
      new.biaya_tambah := d.biaya_tambah;
    end if;
    new.target_selesai_at := new.masuk_at + make_interval(hours => new.durasi_jam);
  end if;

  -- status bayar
  if new.lunas then
    if tg_op = 'INSERT' then
      new.dibayar_at := coalesce(new.dibayar_at, new.masuk_at);
    elsif not old.lunas then
      new.dibayar_at := coalesce(new.dibayar_at, now());
    end if;
    new.metode_bayar := coalesce(new.metode_bayar, 'tunai');
  else
    new.dibayar_at   := null;
    new.metode_bayar := null;
  end if;

  -- catat waktu saat status cucian berubah
  if tg_op = 'INSERT' or new.status is distinct from old.status then
    if new.status = 'dicuci' then
      new.selesai_at := null;
      new.diambil_at := null;
    elsif new.status = 'selesai' then
      new.selesai_at := coalesce(new.selesai_at, now());
      new.diambil_at := null;
    elsif new.status = 'diambil' then
      new.selesai_at := coalesce(new.selesai_at, now());
      new.diambil_at := coalesce(new.diambil_at, now());
    end if;
  end if;

  if tg_op = 'UPDATE' then
    new.diubah_oleh := auth.uid();
  end if;
  new.updated_at := now();
  return new;
end;
$$;

-- nama jenis pesanan untuk grafik pie
create or replace function public.jenis_pesanan(p_kelompok text, p_pisah_durasi boolean, p_nama_layanan text, p_nama_durasi text)
returns text
language sql immutable
set search_path = public
as $$
  select case
    when p_pisah_durasi then p_nama_layanan || ' ' || p_nama_durasi
    when p_kelompok = 'kiloan' then 'Kiloan lain'
    when p_kelompok = 'rumah'  then 'Perlengkapan rumah'
    when p_kelompok = 'barang' then 'Barang khusus'
    else 'Lainnya'
  end;
$$;

-- view & fungsi simpan lama diganti (kolom bertambah)
drop function if exists public.simpan_transaksi(text, text, smallint, smallint, numeric, boolean, text, uuid);
drop function if exists public.simpan_transaksi(text, text, smallint, smallint, numeric, boolean, text, uuid, public.metode_bayar, timestamptz);
drop view if exists public.v_transaksi;

-- nomor WA format 62 untuk pencarian, tautan wa.me, dan mencegah pelanggan ganda
do $$ begin
  if not exists (select 1 from pg_attribute a join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
                  where a.attrelid = 'public.pelanggan'::regclass and a.attname = 'no_wa_angka'
                    and pg_get_expr(d.adbin, d.adrelid) like '%rapikan_wa%') then
    drop index if exists public.pelanggan_no_wa_angka_key;
    alter table public.pelanggan drop column if exists no_wa_angka;
    alter table public.pelanggan add column no_wa_angka text generated always as (public.rapikan_wa(no_wa)) stored;
    create unique index pelanggan_no_wa_angka_key on public.pelanggan (no_wa_angka) where no_wa_angka is not null;
  end if;
end $$;

create view public.v_transaksi
with (security_invoker = true) as
select
  t.id,
  t.no_nota,
  lpad(t.no_nota::text, 4, '0') as nota,
  t.pelanggan_id,
  p.nama        as nama_pelanggan,
  p.no_wa,
  p.no_wa_angka,
  t.layanan_id, t.nama_layanan, t.kelompok, t.satuan,
  coalesce(t.label_satuan, t.satuan::text) as label_satuan,
  t.harga_satuan,
  t.durasi_id,  t.nama_durasi,  t.durasi_jam, t.biaya_tambah,
  public.jenis_pesanan(t.kelompok, t.pisah_durasi, t.nama_layanan, t.nama_durasi) as jenis_pesanan,
  t.jumlah, t.total, t.status, t.lunas, t.metode_bayar, t.dibayar_at, t.catatan,
  t.masuk_at, t.target_selesai_at, t.selesai_at, t.diambil_at,
  t.dibatalkan_at, t.alasan_batal, (t.dibatalkan_at is not null) as dibatalkan,
  t.wa_konfirmasi_at, t.wa_selesai_at, t.wa_pengingat_at,
  (t.dibatalkan_at is null and t.status = 'dicuci' and t.target_selesai_at < now()) as lewat_target,
  (t.created_at - t.masuk_at > interval '1 day') as diisi_terlambat,
  t.dibuat_oleh, t.diubah_oleh,
  t.created_at, t.updated_at
from public.transaksi t
join public.pelanggan p on p.id = t.pelanggan_id;

-- simpan nota baru / edit nota sekaligus pelanggan
create or replace function public.simpan_transaksi(
  p_nama          text,
  p_no_wa         text,
  p_layanan_id    smallint,
  p_durasi_id     smallint,
  p_jumlah        numeric,
  p_lunas         boolean,
  p_catatan       text default null,
  p_id            uuid default null,                 -- isi untuk edit, kosongkan untuk baru
  p_metode_bayar  public.metode_bayar default null,  -- kosong = tunai bila lunas
  p_masuk_at      timestamptz default null           -- kosong = sekarang (isi untuk input terlambat)
)
returns public.v_transaksi
language plpgsql
set search_path = public
as $$
declare
  v_pelanggan uuid;
  v_wa        text := public.rapikan_wa(p_no_wa);
  v_id        uuid;
  hasil       public.v_transaksi;
begin
  if not private.is_staf_aktif() then
    raise exception 'Akun belum aktif atau tidak punya akses';
  end if;
  if p_nama is null or length(trim(p_nama)) = 0 then
    raise exception 'Nama pelanggan wajib diisi';
  end if;
  if p_jumlah is null or p_jumlah <= 0 then
    raise exception 'Jumlah harus lebih dari 0';
  end if;
  if v_wa is not null and (length(v_wa) < 10 or length(v_wa) > 15) then
    raise exception 'Nomor WA tidak wajar: %', p_no_wa;
  end if;

  if v_wa is not null then
    select id into v_pelanggan from public.pelanggan where no_wa_angka = v_wa;
  end if;

  if v_pelanggan is null and p_id is not null then
    select pelanggan_id into v_pelanggan from public.transaksi where id = p_id;
  end if;

  if v_pelanggan is null then
    insert into public.pelanggan (nama, no_wa)
    values (trim(p_nama), nullif(trim(p_no_wa), ''))
    returning id into v_pelanggan;
  else
    update public.pelanggan
       set nama  = trim(p_nama),
           no_wa = coalesce(nullif(trim(p_no_wa), ''), no_wa)
     where id = v_pelanggan;
  end if;

  if p_id is null then
    insert into public.transaksi
      (pelanggan_id, layanan_id, durasi_id, jumlah, lunas, metode_bayar, catatan, masuk_at)
    values
      (v_pelanggan, p_layanan_id, p_durasi_id, p_jumlah, coalesce(p_lunas, false),
       case when coalesce(p_lunas, false) then p_metode_bayar end,
       nullif(trim(p_catatan), ''), coalesce(p_masuk_at, now()))
    returning id into v_id;
  else
    update public.transaksi
       set pelanggan_id = v_pelanggan,
           layanan_id   = p_layanan_id,
           durasi_id    = p_durasi_id,
           jumlah       = p_jumlah,
           lunas        = coalesce(p_lunas, lunas),
           metode_bayar = coalesce(p_metode_bayar, metode_bayar),
           catatan      = nullif(trim(p_catatan), ''),
           masuk_at     = coalesce(p_masuk_at, masuk_at)
     where id = p_id
    returning id into v_id;
    if v_id is null then
      raise exception 'Transaksi tidak ditemukan';
    end if;
  end if;

  select * into hasil from public.v_transaksi where id = v_id;
  return hasil;
end;
$$;

-- batalkan nota (pengganti hapus)
create or replace function public.batalkan_transaksi(p_id uuid, p_alasan text)
returns void
language plpgsql
set search_path = public
as $$
begin
  if not private.is_staf_aktif() then
    raise exception 'Akun belum aktif atau tidak punya akses';
  end if;
  if p_alasan is null or length(trim(p_alasan)) < 3 then
    raise exception 'Alasan batal wajib diisi';
  end if;
  update public.transaksi
     set dibatalkan_at = now(), dibatalkan_oleh = auth.uid(), alasan_batal = trim(p_alasan)
   where id = p_id and dibatalkan_at is null;
  if not found then
    raise exception 'Nota tidak ditemukan atau sudah dibatalkan';
  end if;
end;
$$;

-- catat tombol kirim WA ditekan: p_jenis = 'nota' | 'selesai' | 'pengingat'
create or replace function public.tandai_wa(p_id uuid, p_jenis text)
returns void
language plpgsql
set search_path = public
as $$
begin
  if not private.is_staf_aktif() then
    raise exception 'Akun belum aktif atau tidak punya akses';
  end if;
  if p_jenis is null or p_jenis not in ('nota', 'selesai', 'pengingat') then
    raise exception 'Jenis pesan WA tidak dikenal: %', p_jenis;
  end if;
  update public.transaksi
     set wa_konfirmasi_at      = case when p_jenis = 'nota'      then now() else wa_konfirmasi_at end,
         wa_selesai_at   = case when p_jenis = 'selesai'   then now() else wa_selesai_at end,
         wa_pengingat_at = case when p_jenis = 'pengingat' then now() else wa_pengingat_at end
   where id = p_id;
  if not found then
    raise exception 'Nota tidak ditemukan';
  end if;
end;
$$;


-- =====================================================================
-- 4. PENGELUARAN
-- =====================================================================
create table if not exists public.kategori_pengeluaran (
  id              smallint generated always as identity primary key,
  nama            text not null unique,
  termasuk_biaya  boolean not null default true,  -- false: uang keluar laci tapi tidak mengurangi laba
  aktif           boolean not null default true,
  urutan          smallint not null default 0
);

insert into public.kategori_pengeluaran (nama, termasuk_biaya, urutan) values
  ('Bahan cuci',                true,  1),
  ('Plastik & kemasan',         true,  2),
  ('Listrik',                   true,  3),
  ('Air',                       true,  4),
  ('Gas',                       true,  5),
  ('Gaji',                      true,  6),
  ('Sewa tempat',               true,  7),
  ('Perawatan & servis mesin',  true,  8),
  ('Lain-lain',                 true,  9),
  ('Ambil pribadi owner',       false, 20),
  ('Setor ke bank',             false, 21)
on conflict (nama) do nothing;

create table if not exists public.pengeluaran (
  id               uuid primary key default gen_random_uuid(),
  tanggal_at       timestamptz not null default now(),   -- waktu kejadian
  kategori_id      smallint not null references public.kategori_pengeluaran (id),
  nominal          integer not null check (nominal > 0),
  keterangan       text,
  foto_path        text,                                  -- path di bucket nota-pengeluaran: {uid}/{nama-file}
  diisi_oleh       uuid not null default auth.uid() references public.staf (user_id),
  dibatalkan_at    timestamptz,
  dibatalkan_oleh  uuid,
  alasan_batal     text,
  created_at       timestamptz not null default now(),   -- waktu input
  updated_at       timestamptz not null default now(),
  constraint pengeluaran_alasan_batal_check
    check (dibatalkan_at is null or length(trim(coalesce(alasan_batal, ''))) > 0)
);
create index if not exists pengeluaran_tanggal_idx on public.pengeluaran (tanggal_at desc);
create index if not exists pengeluaran_kategori_idx on public.pengeluaran (kategori_id);
create index if not exists pengeluaran_diisi_idx on public.pengeluaran (diisi_oleh);

create or replace function public.pengeluaran_sebelum_simpan()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'UPDATE' then
    if old.dibatalkan_at is not null then
      raise exception 'Pengeluaran ini sudah dibatalkan dan tidak bisa diubah';
    end if;
    if new.diisi_oleh is distinct from old.diisi_oleh then
      raise exception 'Pengisi pengeluaran tidak boleh diganti';
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists pengeluaran_sebelum_simpan on public.pengeluaran;
create trigger pengeluaran_sebelum_simpan
  before insert or update on public.pengeluaran
  for each row execute function public.pengeluaran_sebelum_simpan();

create or replace function public.batalkan_pengeluaran(p_id uuid, p_alasan text)
returns void
language plpgsql
set search_path = public
as $$
begin
  if not private.is_staf_aktif() then
    raise exception 'Akun belum aktif atau tidak punya akses';
  end if;
  if p_alasan is null or length(trim(p_alasan)) < 3 then
    raise exception 'Alasan batal wajib diisi';
  end if;
  update public.pengeluaran
     set dibatalkan_at = now(), dibatalkan_oleh = auth.uid(), alasan_batal = trim(p_alasan)
   where id = p_id and dibatalkan_at is null;   -- RLS: kasir hanya bisa isiannya sendiri
  if not found then
    raise exception 'Pengeluaran tidak ditemukan atau sudah dibatalkan';
  end if;
end;
$$;

create or replace view public.v_pengeluaran
with (security_invoker = true) as
select
  e.id, e.tanggal_at, e.kategori_id, k.nama as kategori, k.termasuk_biaya,
  e.nominal, e.keterangan, e.foto_path, e.diisi_oleh,
  e.dibatalkan_at, e.alasan_batal, (e.dibatalkan_at is not null) as dibatalkan,
  (e.created_at - e.tanggal_at > interval '1 day') as diisi_terlambat,
  e.created_at, e.updated_at
from public.pengeluaran e
join public.kategori_pengeluaran k on k.id = e.kategori_id;

-- pengingat pengeluaran rutin bulanan (listrik, sewa, gaji)
create table if not exists public.pengeluaran_rutin (
  id                 smallint generated always as identity primary key,
  nama               text not null,
  kategori_id        smallint not null references public.kategori_pengeluaran (id),
  nominal_perkiraan  integer check (nominal_perkiraan is null or nominal_perkiraan > 0),
  tanggal_bulan      smallint not null default 1 check (tanggal_bulan between 1 and 28),
  aktif              boolean not null default true
);


-- =====================================================================
-- 5. PENGATURAN TOKO & TEMPLATE WA
-- =====================================================================
create table if not exists public.pengaturan_toko (
  id                  smallint primary key default 1 check (id = 1),
  nama_toko           text not null default 'Laundry Isih Express',
  alamat              text,
  no_wa               text,
  jam_buka            text not null default '08.00–20.00',
  hari_pengingat      smallint not null default 3 check (hari_pengingat between 1 and 60),
  template_nota       text not null default
    E'*{nama_toko}*\nNota #{nota} · {tanggal_masuk}\n{nama}\n{rincian}\n*Total: {total}* ({status_bayar})\nSelesai: {target_selesai}\nTerima kasih',
  template_selesai    text not null default
    E'Halo {nama}, cucian Anda dengan nota #{nota} sudah selesai dan siap diambil.\n{info_bayar}\nJam buka: {jam_buka}\n*{nama_toko}*',
  template_pengingat  text not null default
    E'Halo {nama}, kami mengingatkan cucian nota #{nota} sudah selesai sejak {tanggal_selesai} dan masih menunggu diambil. Terima kasih.\n*{nama_toko}*',
  updated_at          timestamptz not null default now()
);
comment on table public.pengaturan_toko is
  'Satu baris saja (id = 1). Placeholder template: {nama_toko} {nota} {tanggal_masuk} {nama} {rincian} {total} {status_bayar} {target_selesai} {info_bayar} {jam_buka} {tanggal_selesai}';

insert into public.pengaturan_toko (id) values (1) on conflict (id) do nothing;


-- =====================================================================
-- 6. RIWAYAT HARGA
-- =====================================================================
create table if not exists public.riwayat_harga (
  id           bigint generated always as identity primary key,
  sumber       text not null check (sumber in ('layanan', 'durasi')),
  ref_id       smallint not null,
  nama         text not null,
  kolom        text not null,            -- harga | biaya_tambah | jam
  nilai_lama   integer,
  nilai_baru   integer,
  diubah_oleh  uuid default auth.uid(),
  diubah_at    timestamptz not null default now()
);
create index if not exists riwayat_harga_ref_idx on public.riwayat_harga (sumber, ref_id, diubah_at desc);

create or replace function public.catat_riwayat_harga()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  if tg_table_name = 'layanan' then
    if tg_op = 'INSERT' or new.harga is distinct from old.harga then
      insert into public.riwayat_harga (sumber, ref_id, nama, kolom, nilai_lama, nilai_baru)
      values ('layanan', new.id, new.nama, 'harga', case when tg_op = 'UPDATE' then old.harga end, new.harga);
    end if;
  elsif tg_table_name = 'durasi' then
    if tg_op = 'INSERT' or new.biaya_tambah is distinct from old.biaya_tambah then
      insert into public.riwayat_harga (sumber, ref_id, nama, kolom, nilai_lama, nilai_baru)
      values ('durasi', new.id, new.nama, 'biaya_tambah', case when tg_op = 'UPDATE' then old.biaya_tambah end, new.biaya_tambah);
    end if;
    if tg_op = 'INSERT' or new.jam is distinct from old.jam then
      insert into public.riwayat_harga (sumber, ref_id, nama, kolom, nilai_lama, nilai_baru)
      values ('durasi', new.id, new.nama, 'jam', case when tg_op = 'UPDATE' then old.jam end, new.jam);
    end if;
  end if;
  if tg_op = 'UPDATE' then
    new.updated_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists catat_riwayat_harga on public.layanan;
create trigger catat_riwayat_harga
  before insert or update on public.layanan
  for each row execute function public.catat_riwayat_harga();

drop trigger if exists catat_riwayat_harga on public.durasi;
create trigger catat_riwayat_harga
  before insert or update on public.durasi
  for each row execute function public.catat_riwayat_harga();

-- titik awal riwayat: harga yang berlaku sekarang
insert into public.riwayat_harga (sumber, ref_id, nama, kolom, nilai_lama, nilai_baru, diubah_oleh)
select 'layanan', id, nama, 'harga', null, harga, null from public.layanan
where not exists (select 1 from public.riwayat_harga);
insert into public.riwayat_harga (sumber, ref_id, nama, kolom, nilai_lama, nilai_baru, diubah_oleh)
select 'durasi', id, nama, 'biaya_tambah', null, biaya_tambah, null from public.durasi
where not exists (select 1 from public.riwayat_harga where sumber = 'durasi');


-- =====================================================================
-- 7. LOG AKTIVITAS (tidak bisa diubah/dihapus siapa pun dari aplikasi)
-- =====================================================================
create table if not exists public.log_aktivitas (
  id         bigint generated always as identity primary key,
  tabel      text not null,
  data_id    text,
  aksi       text not null,        -- tambah | ubah | batal | kirim_wa | masuk | keluar | ekspor
  ringkasan  text,
  sebelum    jsonb,
  sesudah    jsonb,
  penting    boolean not null default false,   -- tampil sebagai peringatan untuk owner
  oleh       uuid default auth.uid(),
  waktu      timestamptz not null default now()
);
create index if not exists log_waktu_idx   on public.log_aktivitas (waktu desc);
create index if not exists log_data_idx    on public.log_aktivitas (tabel, data_id);
create index if not exists log_oleh_idx    on public.log_aktivitas (oleh, waktu desc);
create index if not exists log_penting_idx on public.log_aktivitas (waktu desc) where penting;

create or replace function public.catat_perubahan()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  v_lama    jsonb;
  v_baru    jsonb;
  v_sebelum jsonb := '{}'::jsonb;
  v_sesudah jsonb := '{}'::jsonb;
  v_aksi    text;
  v_ring    text;
  v_penting boolean := false;
  k         text;
begin
  v_baru := to_jsonb(new);

  if tg_op = 'INSERT' then
    v_aksi := 'tambah';
    v_sesudah := v_baru;
  else
    v_lama := to_jsonb(old);
    for k in select jsonb_object_keys(v_baru) loop
      continue when k in ('updated_at', 'diubah_oleh');
      if v_lama -> k is distinct from v_baru -> k then
        v_sebelum := v_sebelum || jsonb_build_object(k, v_lama -> k);
        v_sesudah := v_sesudah || jsonb_build_object(k, v_baru -> k);
      end if;
    end loop;
    if v_sesudah = '{}'::jsonb then
      return null;
    end if;

    if (v_lama ->> 'dibatalkan_at') is null and (v_baru ->> 'dibatalkan_at') is not null then
      v_aksi := 'batal';
    elsif (select bool_and(x in ('wa_konfirmasi_at', 'wa_selesai_at', 'wa_pengingat_at'))
             from jsonb_object_keys(v_sesudah) x) then
      v_aksi := 'kirim_wa';
    else
      v_aksi := 'ubah';
    end if;
  end if;

  if tg_table_name = 'transaksi' then
    v_ring := 'Nota #' || lpad(v_baru ->> 'no_nota', 4, '0');
    -- peringatan owner: nota dibatalkan, atau total diubah setelah lunas, oleh selain owner
    if not private.is_pemilik() and (
         v_aksi = 'batal'
         or (tg_op = 'UPDATE' and (v_lama ->> 'lunas')::boolean and v_sesudah ? 'total')) then
      v_penting := true;
    end if;
  elsif tg_table_name = 'pengeluaran' then
    v_ring := 'Pengeluaran Rp' || (v_baru ->> 'nominal');
    v_penting := (v_aksi = 'batal' and not private.is_pemilik());
  else
    v_ring := coalesce(v_baru ->> 'nama', v_baru ->> 'nama_toko', v_baru ->> 'kode');
  end if;

  insert into public.log_aktivitas (tabel, data_id, aksi, ringkasan, sebelum, sesudah, penting, oleh)
  values (tg_table_name, coalesce(v_baru ->> 'id', v_baru ->> 'user_id'), v_aksi, v_ring,
          case when tg_op = 'UPDATE' then v_sebelum end, v_sesudah, v_penting, auth.uid());
  return null;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['transaksi', 'pengeluaran', 'pelanggan', 'layanan', 'durasi',
                           'staf', 'pengaturan_toko', 'kategori_pengeluaran', 'pengeluaran_rutin'] loop
    execute format('drop trigger if exists catat_perubahan on public.%I', t);
    execute format('create trigger catat_perubahan after insert or update on public.%I
                    for each row execute function public.catat_perubahan()', t);
  end loop;
end $$;

-- dipanggil aplikasi untuk aktivitas yang tidak mengubah tabel (masuk, keluar, ekspor)
create or replace function public.catat_aktivitas(p_aksi text, p_ringkasan text default null)
returns void
language plpgsql security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Harus login';
  end if;
  if p_aksi is null or p_aksi not in ('masuk', 'keluar', 'ekspor') then
    raise exception 'Aksi tidak dikenal: %', p_aksi;
  end if;
  insert into public.log_aktivitas (tabel, data_id, aksi, ringkasan, oleh)
  values ('akun', auth.uid()::text, p_aksi, left(p_ringkasan, 200), auth.uid());
end;
$$;


-- =====================================================================
-- 8. FUNGSI LAPORAN (zona waktu Asia/Jakarta)
-- =====================================================================
drop function if exists public.ringkasan_hari_ini(text);

-- Beranda (owner & kasir). Asumsi: kasir boleh melihat uang masuk hari ini untuk cocokkan laci.
create or replace function public.ringkasan_hari_ini(p_zona text default 'Asia/Jakarta')
returns table (
  nota_masuk          integer,
  siap_diambil        integer,
  lewat_target        integer,
  diambil_belum_bayar integer,
  uang_masuk          integer
)
language plpgsql stable
set search_path = public
as $$
#variable_conflict use_column
declare
  v_hari date := (now() at time zone p_zona)::date;
begin
  if not private.is_staf_aktif() then
    raise exception 'Akun belum aktif atau tidak punya akses';
  end if;
  return query
  select
    (select count(*)::int from transaksi
      where dibatalkan_at is null and (masuk_at at time zone p_zona)::date = v_hari),
    (select count(*)::int from transaksi where dibatalkan_at is null and status = 'selesai'),
    (select count(*)::int from transaksi
      where dibatalkan_at is null and status = 'dicuci' and target_selesai_at < now()),
    (select count(*)::int from transaksi where dibatalkan_at is null and status = 'diambil' and not lunas),
    (select coalesce(sum(total), 0)::int from transaksi
      where dibatalkan_at is null and (dibayar_at at time zone p_zona)::date = v_hari);
end;
$$;

-- Ringkasan keuangan periode (owner)
create or replace function public.ringkasan_keuangan(p_dari date, p_sampai date)
returns table (
  omzet            bigint,
  jumlah_nota      integer,
  uang_masuk       bigint,
  pengeluaran      bigint,
  uang_keluar_lain bigint,
  laba             bigint,
  piutang          bigint,
  nota_belum_bayar integer
)
language plpgsql stable
set search_path = public
as $$
#variable_conflict use_column
declare
  z constant text := 'Asia/Jakarta';
begin
  if not private.is_pemilik() then
    raise exception 'Hanya owner yang bisa melihat laporan keuangan';
  end if;
  return query
  with
  o as (select coalesce(sum(total), 0)::bigint s, count(*)::int n from transaksi
         where dibatalkan_at is null and (masuk_at at time zone z)::date between p_dari and p_sampai),
  u as (select coalesce(sum(total), 0)::bigint s from transaksi
         where dibatalkan_at is null and (dibayar_at at time zone z)::date between p_dari and p_sampai),
  e as (select coalesce(sum(e.nominal) filter (where k.termasuk_biaya), 0)::bigint biaya,
               coalesce(sum(e.nominal) filter (where not k.termasuk_biaya), 0)::bigint lain
          from pengeluaran e join kategori_pengeluaran k on k.id = e.kategori_id
         where e.dibatalkan_at is null and (e.tanggal_at at time zone z)::date between p_dari and p_sampai),
  p as (select coalesce(sum(total), 0)::bigint s, count(*)::int n from transaksi
         where dibatalkan_at is null and not lunas)
  select o.s, o.n, u.s, e.biaya, e.lain, u.s - e.biaya, p.s, p.n from o, u, e, p;
end;
$$;

-- Rincian per hari (owner); app bisa menjumlah per minggu/bulan
create or replace function public.laporan_harian(p_dari date, p_sampai date)
returns table (
  tanggal      date,
  omzet        bigint,
  jumlah_nota  integer,
  uang_masuk   bigint,
  pengeluaran  bigint,
  laba         bigint
)
language plpgsql stable
set search_path = public
as $$
#variable_conflict use_column
declare
  z constant text := 'Asia/Jakarta';
begin
  if not private.is_pemilik() then
    raise exception 'Hanya owner yang bisa melihat laporan keuangan';
  end if;
  if p_sampai - p_dari > 400 then
    raise exception 'Rentang maksimal 400 hari';
  end if;
  return query
  with hari as (select generate_series(p_dari, p_sampai, interval '1 day')::date d),
  o as (select (masuk_at at time zone z)::date d, sum(total)::bigint s, count(*)::int n
          from transaksi where dibatalkan_at is null
           and (masuk_at at time zone z)::date between p_dari and p_sampai group by 1),
  u as (select (dibayar_at at time zone z)::date d, sum(total)::bigint s
          from transaksi where dibatalkan_at is null
           and (dibayar_at at time zone z)::date between p_dari and p_sampai group by 1),
  e as (select (e.tanggal_at at time zone z)::date d, sum(e.nominal)::bigint s
          from pengeluaran e join kategori_pengeluaran k on k.id = e.kategori_id
         where e.dibatalkan_at is null and k.termasuk_biaya
           and (e.tanggal_at at time zone z)::date between p_dari and p_sampai group by 1)
  select h.d, coalesce(o.s, 0), coalesce(o.n, 0), coalesce(u.s, 0), coalesce(e.s, 0),
         coalesce(u.s, 0) - coalesce(e.s, 0)
    from hari h
    left join o on o.d = h.d
    left join u on u.d = h.d
    left join e on e.d = h.d
   order by h.d;
end;
$$;

-- Grafik batang: omzet per bulan (owner)
create or replace function public.omzet_bulanan(p_dari date, p_sampai date)
returns table (
  bulan           date,
  omzet           bigint,
  jumlah_pesanan  integer,
  rata_rata       integer,
  berjalan        boolean
)
language plpgsql stable
set search_path = public
as $$
#variable_conflict use_column
declare
  z constant text := 'Asia/Jakarta';
  v_bulan_ini date := date_trunc('month', (now() at time zone z))::date;
begin
  if not private.is_pemilik() then
    raise exception 'Hanya owner yang bisa melihat laporan keuangan';
  end if;
  return query
  with bln as (
    select generate_series(date_trunc('month', p_dari), date_trunc('month', p_sampai), interval '1 month')::date b
  ),
  o as (
    select date_trunc('month', (masuk_at at time zone z))::date b, sum(total)::bigint s, count(*)::int n
      from transaksi
     where dibatalkan_at is null
       and (masuk_at at time zone z) >= date_trunc('month', p_dari)
       and (masuk_at at time zone z) <  date_trunc('month', p_sampai) + interval '1 month'
     group by 1
  )
  select bln.b, coalesce(o.s, 0), coalesce(o.n, 0),
         case when coalesce(o.n, 0) > 0 then round(o.s::numeric / o.n)::int else 0 end,
         bln.b = v_bulan_ini
    from bln left join o on o.b = bln.b
   order by bln.b;
end;
$$;

-- Periode pembanding: bulan berjalan dibandingkan dengan periode yang sama bulan lalu
create or replace function public.periode_banding(p_bulan date)
returns table (dari date, sampai date, dari_lalu date, sampai_lalu date, berjalan boolean)
language plpgsql stable
set search_path = public
as $$
#variable_conflict use_column
declare
  v_hari_ini date := (now() at time zone 'Asia/Jakarta')::date;
  v_awal     date := date_trunc('month', p_bulan)::date;
  v_akhir    date := (date_trunc('month', p_bulan) + interval '1 month - 1 day')::date;
  v_awal_l   date := (date_trunc('month', p_bulan) - interval '1 month')::date;
  v_jalan    boolean := v_awal = date_trunc('month', v_hari_ini)::date;
begin
  if v_jalan then
    return query select v_awal, v_hari_ini, v_awal_l,
                        least(v_awal_l + (v_hari_ini - v_awal), v_awal - 1), true;
  else
    return query select v_awal, v_akhir, v_awal_l, v_awal - 1, false;
  end if;
end;
$$;

-- Kartu perbandingan (owner)
create or replace function public.perbandingan_bulan(p_bulan date)
returns table (
  dari date, sampai date, dari_lalu date, sampai_lalu date, berjalan boolean,
  omzet bigint, omzet_lalu bigint, omzet_persen numeric,
  pesanan integer, pesanan_lalu integer, pesanan_persen numeric,
  rata_rata integer, rata_rata_lalu integer
)
language plpgsql stable
set search_path = public
as $$
#variable_conflict use_column
declare
  z constant text := 'Asia/Jakarta';
  pb record;
  o_ini bigint; n_ini int; o_lalu bigint; n_lalu int;
begin
  if not private.is_pemilik() then
    raise exception 'Hanya owner yang bisa melihat laporan keuangan';
  end if;
  select * into pb from public.periode_banding(p_bulan);

  select coalesce(sum(total), 0), count(*) into o_ini, n_ini from transaksi
   where dibatalkan_at is null and (masuk_at at time zone z)::date between pb.dari and pb.sampai;
  select coalesce(sum(total), 0), count(*) into o_lalu, n_lalu from transaksi
   where dibatalkan_at is null and (masuk_at at time zone z)::date between pb.dari_lalu and pb.sampai_lalu;

  return query select
    pb.dari, pb.sampai, pb.dari_lalu, pb.sampai_lalu, pb.berjalan,
    o_ini, o_lalu,
    case when o_lalu > 0 then round((o_ini - o_lalu)::numeric / o_lalu * 100, 1) end,
    n_ini, n_lalu,
    case when n_lalu > 0 then round((n_ini - n_lalu)::numeric / n_lalu * 100, 1) end,
    case when n_ini  > 0 then round(o_ini::numeric  / n_ini)::int  else 0 end,
    case when n_lalu > 0 then round(o_lalu::numeric / n_lalu)::int else 0 end;
end;
$$;

-- Grafik pie: pesanan per jenis (owner). urutan = indeks warna tetap.
create or replace function public.pesanan_per_jenis(p_bulan date)
returns table (
  jenis         text,
  urutan        integer,
  jumlah_nota   integer,
  omzet         bigint,
  persen_nota   numeric,
  persen_omzet  numeric
)
language plpgsql stable
set search_path = public
as $$
#variable_conflict use_column
declare
  z constant text := 'Asia/Jakarta';
  pb record;
begin
  if not private.is_pemilik() then
    raise exception 'Hanya owner yang bisa melihat laporan keuangan';
  end if;
  select * into pb from public.periode_banding(p_bulan);
  return query
  with daftar(nm, ur) as (
    values ('Cuci setrika Reguler', 1), ('Cuci setrika Express', 2), ('Kiloan lain', 3),
           ('Perlengkapan rumah', 4), ('Barang khusus', 5)
  ),
  t as (
    select public.jenis_pesanan(kelompok, pisah_durasi, nama_layanan, nama_durasi) j, count(*)::int n, sum(total)::bigint s
      from transaksi
     where dibatalkan_at is null and (masuk_at at time zone z)::date between pb.dari and pb.sampai
     group by 1
  ),
  gab as (
    select d.nm, d.ur from daftar d
    union all
    select t.j, 99 from t where t.j not in (select d2.nm from daftar d2)
  ),
  tot as (select coalesce(sum(n), 0) n, coalesce(sum(s), 0) s from t)
  select g.nm, g.ur::int, coalesce(t.n, 0), coalesce(t.s, 0),
         case when tot.n > 0 then round(coalesce(t.n, 0)::numeric / tot.n * 100, 1) else 0 end,
         case when tot.s > 0 then round(coalesce(t.s, 0)::numeric / tot.s * 100, 1) else 0 end
    from gab g left join t on t.j = g.nm cross join tot
   order by coalesce(t.n, 0) desc, g.ur;
end;
$$;

-- Rincian per layanan untuk tabel di bawah pie (owner). p_jenis null = semua.
create or replace function public.pesanan_per_layanan(p_bulan date, p_jenis text default null)
returns table (
  layanan_id     smallint,
  nama_layanan   text,
  jenis          text,
  label_satuan   text,
  jumlah_nota    integer,
  total_jumlah   numeric,
  omzet          bigint,
  jumlah_nota_lalu integer,
  omzet_lalu     bigint
)
language plpgsql stable
set search_path = public
as $$
#variable_conflict use_column
declare
  z constant text := 'Asia/Jakarta';
  pb record;
begin
  if not private.is_pemilik() then
    raise exception 'Hanya owner yang bisa melihat laporan keuangan';
  end if;
  select * into pb from public.periode_banding(p_bulan);
  return query
  with t as (
    select x.layanan_id, x.nama_layanan, public.jenis_pesanan(x.kelompok, x.pisah_durasi, x.nama_layanan, x.nama_durasi) j,
           coalesce(x.label_satuan, x.satuan::text) ls, x.jumlah, x.total,
           (x.masuk_at at time zone z)::date between pb.dari and pb.sampai as ini,
           (x.masuk_at at time zone z)::date between pb.dari_lalu and pb.sampai_lalu as lalu
      from transaksi x
     where x.dibatalkan_at is null
       and (x.masuk_at at time zone z)::date between pb.dari_lalu and pb.sampai
  )
  select t.layanan_id, max(t.nama_layanan), t.j, max(t.ls),
         (count(*) filter (where t.ini))::int,
         coalesce(sum(t.jumlah) filter (where t.ini), 0),
         coalesce(sum(t.total) filter (where t.ini), 0)::bigint,
         (count(*) filter (where t.lalu))::int,
         coalesce(sum(t.total) filter (where t.lalu), 0)::bigint
    from t
   where p_jenis is null or t.j = p_jenis
   group by t.layanan_id, t.j
  having count(*) filter (where t.ini) > 0 or count(*) filter (where t.lalu) > 0
   order by 5 desc;
end;
$$;


-- =====================================================================
-- 9. ROW LEVEL SECURITY PER PERAN
-- =====================================================================
alter table public.layanan              enable row level security;
alter table public.durasi               enable row level security;
alter table public.pelanggan            enable row level security;
alter table public.transaksi            enable row level security;
alter table public.kategori_pengeluaran enable row level security;
alter table public.pengeluaran          enable row level security;
alter table public.pengeluaran_rutin    enable row level security;
alter table public.pengaturan_toko      enable row level security;
alter table public.riwayat_harga        enable row level security;
alter table public.log_aktivitas        enable row level security;

-- hapus kebijakan lama "semua yang login boleh semua"
drop policy if exists "staf kelola layanan"   on public.layanan;
drop policy if exists "staf kelola durasi"    on public.durasi;
drop policy if exists "staf kelola pelanggan" on public.pelanggan;
drop policy if exists "staf kelola transaksi" on public.transaksi;
drop policy if exists "staf lihat layanan"     on public.layanan;
drop policy if exists "staf lihat durasi"      on public.durasi;
drop policy if exists "pemilik tambah layanan" on public.layanan;
drop policy if exists "pemilik ubah layanan"   on public.layanan;
drop policy if exists "pemilik tambah durasi"  on public.durasi;
drop policy if exists "pemilik ubah durasi"    on public.durasi;

do $$
declare r record;
begin
  -- bersihkan kebijakan dari migrasi ini bila dijalankan ulang
  for r in select policyname, tablename from pg_policies
            where schemaname = 'public' and policyname like 'p2 %' loop
    execute format('drop policy %I on public.%I', r.policyname, r.tablename);
  end loop;
end $$;

-- master harga: semua staf baca, hanya owner ubah
create policy "p2 layanan baca"   on public.layanan for select to authenticated using (private.is_staf_aktif());
create policy "p2 layanan tambah" on public.layanan for insert to authenticated with check (private.is_pemilik());
create policy "p2 layanan ubah"   on public.layanan for update to authenticated using (private.is_pemilik()) with check (private.is_pemilik());
create policy "p2 durasi baca"    on public.durasi  for select to authenticated using (private.is_staf_aktif());
create policy "p2 durasi tambah"  on public.durasi  for insert to authenticated with check (private.is_pemilik());
create policy "p2 durasi ubah"    on public.durasi  for update to authenticated using (private.is_pemilik()) with check (private.is_pemilik());

-- pelanggan & transaksi: semua staf aktif
create policy "p2 pelanggan baca"   on public.pelanggan for select to authenticated using (private.is_staf_aktif());
create policy "p2 pelanggan tambah" on public.pelanggan for insert to authenticated with check (private.is_staf_aktif());
create policy "p2 pelanggan ubah"   on public.pelanggan for update to authenticated using (private.is_staf_aktif()) with check (private.is_staf_aktif());
create policy "p2 transaksi baca"   on public.transaksi for select to authenticated using (private.is_staf_aktif());
create policy "p2 transaksi tambah" on public.transaksi for insert to authenticated with check (private.is_staf_aktif());
create policy "p2 transaksi ubah"   on public.transaksi for update to authenticated using (private.is_staf_aktif()) with check (private.is_staf_aktif());

-- pengeluaran: owner semua, kasir hanya isiannya sendiri
create policy "p2 kategori baca"   on public.kategori_pengeluaran for select to authenticated using (private.is_staf_aktif());
create policy "p2 kategori tambah" on public.kategori_pengeluaran for insert to authenticated with check (private.is_pemilik());
create policy "p2 kategori ubah"   on public.kategori_pengeluaran for update to authenticated using (private.is_pemilik()) with check (private.is_pemilik());
create policy "p2 pengeluaran baca" on public.pengeluaran for select to authenticated
  using (private.is_pemilik() or (private.is_staf_aktif() and diisi_oleh = auth.uid()));
create policy "p2 pengeluaran tambah" on public.pengeluaran for insert to authenticated
  with check (private.is_staf_aktif() and diisi_oleh = auth.uid());
create policy "p2 pengeluaran ubah" on public.pengeluaran for update to authenticated
  using (private.is_pemilik() or (private.is_staf_aktif() and diisi_oleh = auth.uid()))
  with check (private.is_pemilik() or (private.is_staf_aktif() and diisi_oleh = auth.uid()));
create policy "p2 rutin baca"   on public.pengeluaran_rutin for select to authenticated using (private.is_staf_aktif());
create policy "p2 rutin tambah" on public.pengeluaran_rutin for insert to authenticated with check (private.is_pemilik());
create policy "p2 rutin ubah"   on public.pengeluaran_rutin for update to authenticated using (private.is_pemilik()) with check (private.is_pemilik());
create policy "p2 rutin hapus"  on public.pengeluaran_rutin for delete to authenticated using (private.is_pemilik());

-- pengaturan toko: staf baca (untuk template WA), owner ubah
create policy "p2 toko baca" on public.pengaturan_toko for select to authenticated using (private.is_staf_aktif());
create policy "p2 toko ubah" on public.pengaturan_toko for update to authenticated
  using (private.is_pemilik()) with check (private.is_pemilik());

-- riwayat harga & log: hanya baca
create policy "p2 riwayat harga baca" on public.riwayat_harga for select to authenticated using (private.is_pemilik());
create policy "p2 log baca" on public.log_aktivitas for select to authenticated
  using (private.is_pemilik() or (private.is_staf_aktif() and oleh = auth.uid()));

-- hak tabel: tidak ada hapus permanen dari aplikasi; anon tidak bisa apa-apa
revoke all on public.layanan, public.durasi, public.pelanggan, public.transaksi,
              public.kategori_pengeluaran, public.pengeluaran, public.pengeluaran_rutin,
              public.pengaturan_toko, public.riwayat_harga, public.log_aktivitas,
              public.v_transaksi, public.v_pengeluaran
  from anon, authenticated;

-- staf: hak bawaan Supabase (INSERT/TRUNCATE/...) dicabut; TRUNCATE melewati RLS
revoke all on public.staf from anon, authenticated;
grant select, delete on public.staf to authenticated;
grant update (aktif, peran, nama) on public.staf to authenticated;

grant select, insert, update         on public.layanan, public.durasi to authenticated;
grant select, insert, update         on public.pelanggan, public.transaksi to authenticated;
grant select, insert, update         on public.kategori_pengeluaran, public.pengeluaran to authenticated;
grant select, insert, update, delete on public.pengeluaran_rutin    to authenticated;
grant select, update                 on public.pengaturan_toko      to authenticated;
grant select                         on public.riwayat_harga, public.log_aktivitas to authenticated;
grant select                         on public.v_transaksi, public.v_pengeluaran to authenticated;
grant usage on sequence public.nota_seq, public.layanan_id_seq, public.durasi_id_seq to authenticated;

-- hak fungsi
do $$
declare f text;
begin
  foreach f in array array[
    'public.simpan_transaksi(text, text, smallint, smallint, numeric, boolean, text, uuid, public.metode_bayar, timestamptz)',
    'public.batalkan_transaksi(uuid, text)', 'public.tandai_wa(uuid, text)',
    'public.batalkan_pengeluaran(uuid, text)', 'public.catat_aktivitas(text, text)',
    'public.ringkasan_hari_ini(text)', 'public.ringkasan_keuangan(date, date)',
    'public.laporan_harian(date, date)', 'public.omzet_bulanan(date, date)',
    'public.periode_banding(date)', 'public.perbandingan_bulan(date)',
    'public.pesanan_per_jenis(date)', 'public.pesanan_per_layanan(date, text)',
    'public.jenis_pesanan(text, boolean, text, text)', 'public.rapikan_wa(text)'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- fungsi trigger tidak boleh dipanggil langsung lewat API
revoke execute on function public.catat_riwayat_harga()       from public, anon, authenticated;
revoke execute on function public.catat_perubahan()           from public, anon, authenticated;
revoke execute on function public.transaksi_sebelum_simpan()  from public, anon, authenticated;
revoke execute on function public.pengeluaran_sebelum_simpan() from public, anon, authenticated;


-- =====================================================================
-- 10. STORAGE: foto nota pengeluaran (bucket privat, maks 500 KB)
-- =====================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('nota-pengeluaran', 'nota-pengeluaran', false, 524288,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "p2 foto nota unggah" on storage.objects;
drop policy if exists "p2 foto nota baca"   on storage.objects;

-- path wajib diawali id pengguna: {uid}/nama-file.jpg
create policy "p2 foto nota unggah" on storage.objects for insert to authenticated
  with check (bucket_id = 'nota-pengeluaran' and private.is_staf_aktif()
              and (storage.foldername(name))[1] = auth.uid()::text);
create policy "p2 foto nota baca" on storage.objects for select to authenticated
  using (bucket_id = 'nota-pengeluaran'
         and (private.is_pemilik() or (private.is_staf_aktif() and (storage.foldername(name))[1] = auth.uid()::text)));


-- =====================================================================
-- 11. REALTIME: daftar cucian & pengeluaran ikut ter-update di HP lain
-- =====================================================================
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin
      alter publication supabase_realtime add table public.pengeluaran;
    exception when duplicate_object then null; end;
  end if;
end $$;
