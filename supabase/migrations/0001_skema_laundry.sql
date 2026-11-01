-- =====================================================================
-- Laundry Jemur: skema database untuk Supabase (PostgreSQL)
-- Jalankan sekali di Supabase: Dashboard > SQL Editor > New query >
-- tempel seluruh isi file ini > Run.
-- =====================================================================

-- ---------- Tipe data ----------
do $$ begin
  create type public.status_cucian as enum ('dicuci', 'selesai', 'diambil');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.satuan as enum ('kg', 'pcs');
exception when duplicate_object then null; end $$;


-- ---------- Master data: layanan & lama pengerjaan ----------
create table if not exists public.layanan (
  id       smallint generated always as identity primary key,
  kode     text not null unique,
  nama     text not null,
  harga    integer not null check (harga >= 0),        -- rupiah per satuan
  satuan   public.satuan not null default 'kg',
  aktif    boolean not null default true,
  urutan   smallint not null default 0
);
comment on table public.layanan is 'Jenis layanan: cuci setrika, cuci kering, dll.';

create table if not exists public.durasi (
  id            smallint generated always as identity primary key,
  kode          text not null unique,
  nama          text not null,                         -- Reguler, Express, Kilat
  jam           integer not null check (jam > 0),      -- lama pengerjaan dalam jam
  biaya_tambah  integer not null default 0 check (biaya_tambah >= 0), -- rupiah per satuan
  aktif         boolean not null default true,
  urutan        smallint not null default 0
);
comment on table public.durasi is 'Lama pengerjaan: Reguler 2 hari, Express 1 hari, Kilat 6 jam.';


-- ---------- Pelanggan ----------
create table if not exists public.pelanggan (
  id            uuid primary key default gen_random_uuid(),
  nama          text not null check (length(trim(nama)) > 0),
  no_wa         text,
  -- nomor WA versi angka saja, dipakai untuk mencegah pelanggan ganda & pencarian
  no_wa_angka   text generated always as (nullif(regexp_replace(coalesce(no_wa, ''), '\D', '', 'g'), '')) stored,
  created_at    timestamptz not null default now()
);
create unique index if not exists pelanggan_no_wa_angka_key
  on public.pelanggan (no_wa_angka) where no_wa_angka is not null;
create index if not exists pelanggan_nama_idx on public.pelanggan (lower(nama));


-- ---------- Transaksi (nota) ----------
create sequence if not exists public.nota_seq start 1;

create table if not exists public.transaksi (
  id                 uuid primary key default gen_random_uuid(),
  no_nota            integer not null unique default nextval('public.nota_seq'),
  pelanggan_id       uuid not null references public.pelanggan (id) on delete restrict,
  layanan_id         smallint not null references public.layanan (id),
  durasi_id          smallint not null references public.durasi (id),

  -- salinan harga saat transaksi dibuat (diisi otomatis oleh trigger),
  -- supaya riwayat tidak berubah kalau harga layanan diganti nanti
  nama_layanan       text not null default '',
  satuan             public.satuan not null default 'kg',
  harga_satuan       integer not null default 0,
  nama_durasi        text not null default '',
  durasi_jam         integer not null default 48,
  biaya_tambah       integer not null default 0,

  jumlah             numeric(6, 1) not null check (jumlah > 0),   -- kg atau pcs
  total              integer generated always as
                       (round((harga_satuan + biaya_tambah) * jumlah)::integer) stored,

  status             public.status_cucian not null default 'dicuci',
  lunas              boolean not null default false,
  catatan            text,

  masuk_at           timestamptz not null default now(),
  target_selesai_at  timestamptz,                                  -- diisi trigger
  selesai_at         timestamptz,
  diambil_at         timestamptz,

  dibuat_oleh        uuid default auth.uid(),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
alter sequence public.nota_seq owned by public.transaksi.no_nota;

create index if not exists transaksi_masuk_idx     on public.transaksi (masuk_at desc);
create index if not exists transaksi_status_idx    on public.transaksi (status);
create index if not exists transaksi_pelanggan_idx on public.transaksi (pelanggan_id);


-- ---------- Trigger: isi harga, target selesai, dan waktu status ----------
create or replace function public.transaksi_sebelum_simpan()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  l public.layanan%rowtype;
  d public.durasi%rowtype;
begin
  -- salin harga layanan saat dibuat atau saat layanan diganti
  if tg_op = 'INSERT' or new.layanan_id is distinct from old.layanan_id then
    select * into l from public.layanan where id = new.layanan_id;
    new.nama_layanan := l.nama;
    new.satuan       := l.satuan;
    new.harga_satuan := l.harga;
  end if;

  -- salin lama pengerjaan & biaya tambahan, hitung target selesai
  if tg_op = 'INSERT' or new.durasi_id is distinct from old.durasi_id
     or new.masuk_at is distinct from old.masuk_at then
    select * into d from public.durasi where id = new.durasi_id;
    new.nama_durasi       := d.nama;
    new.durasi_jam        := d.jam;
    new.biaya_tambah      := d.biaya_tambah;
    new.target_selesai_at := new.masuk_at + make_interval(hours => d.jam);
  end if;

  -- catat waktu saat status berubah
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

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists transaksi_sebelum_simpan on public.transaksi;
create trigger transaksi_sebelum_simpan
  before insert or update on public.transaksi
  for each row execute function public.transaksi_sebelum_simpan();


-- ---------- View untuk daftar & detail (sudah digabung nama pelanggan) ----------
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
  t.created_at, t.updated_at
from public.transaksi t
join public.pelanggan p on p.id = t.pelanggan_id;


-- ---------- Fungsi: simpan transaksi (baru atau edit) sekaligus pelanggan ----------
-- Aplikasi cukup memanggil satu fungsi ini. Kalau nomor WA sudah pernah ada,
-- pelanggan lama dipakai (namanya diperbarui), jadi tidak ada data ganda.
create or replace function public.simpan_transaksi(
  p_nama        text,
  p_no_wa       text,
  p_layanan_id  smallint,
  p_durasi_id   smallint,
  p_jumlah      numeric,
  p_lunas       boolean,
  p_catatan     text default null,
  p_id          uuid default null        -- isi untuk edit, kosongkan untuk baru
)
returns public.v_transaksi
language plpgsql
set search_path = public
as $$
declare
  v_pelanggan uuid;
  v_wa        text := nullif(regexp_replace(coalesce(p_no_wa, ''), '\D', '', 'g'), '');
  v_id        uuid;
  hasil       public.v_transaksi;
begin
  if p_nama is null or length(trim(p_nama)) = 0 then
    raise exception 'Nama pelanggan wajib diisi';
  end if;

  if v_wa is not null then
    select id into v_pelanggan from public.pelanggan where no_wa_angka = v_wa;
  end if;

  if v_pelanggan is null and p_id is not null then
    -- edit transaksi tanpa nomor WA yang cocok: pakai pelanggan nota itu
    select pelanggan_id into v_pelanggan from public.transaksi where id = p_id;
  end if;

  if v_pelanggan is null then
    insert into public.pelanggan (nama, no_wa)
    values (trim(p_nama), nullif(trim(p_no_wa), ''))
    returning id into v_pelanggan;
  else
    update public.pelanggan
       set nama = trim(p_nama),
           no_wa = coalesce(nullif(trim(p_no_wa), ''), no_wa)
     where id = v_pelanggan;
  end if;

  if p_id is null then
    insert into public.transaksi (pelanggan_id, layanan_id, durasi_id, jumlah, lunas, catatan)
    values (v_pelanggan, p_layanan_id, p_durasi_id, p_jumlah, coalesce(p_lunas, false), nullif(trim(p_catatan), ''))
    returning id into v_id;
  else
    update public.transaksi
       set pelanggan_id = v_pelanggan,
           layanan_id   = p_layanan_id,
           durasi_id    = p_durasi_id,
           jumlah       = p_jumlah,
           lunas        = coalesce(p_lunas, lunas),
           catatan      = nullif(trim(p_catatan), '')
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


-- ---------- Fungsi: ringkasan hari ini untuk Beranda ----------
create or replace function public.ringkasan_hari_ini(p_zona text default 'Asia/Jakarta')
returns table (nota_masuk integer, siap_diambil integer, uang_masuk integer)
language sql
stable
set search_path = public
as $$
  select
    (select count(*)::int from transaksi
      where (masuk_at at time zone p_zona)::date = (now() at time zone p_zona)::date),
    (select count(*)::int from transaksi where status = 'selesai'),
    (select coalesce(sum(total), 0)::int from transaksi
      where lunas
        and (masuk_at at time zone p_zona)::date = (now() at time zone p_zona)::date);
$$;


-- ---------- Keamanan (Row Level Security) ----------
-- Hanya pengguna yang sudah login (pemilik/kasir) yang boleh membaca & mengubah data.
-- Pengunjung tanpa login (anon) tidak bisa melihat apa pun.
alter table public.layanan   enable row level security;
alter table public.durasi    enable row level security;
alter table public.pelanggan enable row level security;
alter table public.transaksi enable row level security;

drop policy if exists "staf kelola layanan"   on public.layanan;
drop policy if exists "staf kelola durasi"    on public.durasi;
drop policy if exists "staf kelola pelanggan" on public.pelanggan;
drop policy if exists "staf kelola transaksi" on public.transaksi;

create policy "staf kelola layanan"   on public.layanan   for all to authenticated using (true) with check (true);
create policy "staf kelola durasi"    on public.durasi    for all to authenticated using (true) with check (true);
create policy "staf kelola pelanggan" on public.pelanggan for all to authenticated using (true) with check (true);
create policy "staf kelola transaksi" on public.transaksi for all to authenticated using (true) with check (true);

revoke all on public.layanan, public.durasi, public.pelanggan, public.transaksi, public.v_transaksi from anon;
grant select, insert, update, delete on public.layanan, public.durasi, public.pelanggan, public.transaksi to authenticated;
grant select on public.v_transaksi to authenticated;
grant usage on sequence public.nota_seq to authenticated;

revoke execute on function public.simpan_transaksi(text, text, smallint, smallint, numeric, boolean, text, uuid) from public, anon;
revoke execute on function public.ringkasan_hari_ini(text) from public, anon;
grant execute on function public.simpan_transaksi(text, text, smallint, smallint, numeric, boolean, text, uuid) to authenticated;
grant execute on function public.ringkasan_hari_ini(text) to authenticated;


-- ---------- Realtime (opsional): daftar di HP kasir lain ikut ter-update ----------
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.transaksi;
  end if;
exception when duplicate_object then null; end $$;


-- ---------- Data awal: layanan & lama pengerjaan ----------
insert into public.layanan (kode, nama, harga, satuan, urutan) values
  ('cs', 'Cuci setrika', 8000,  'kg',  1),
  ('ck', 'Cuci kering',  6000,  'kg',  2),
  ('st', 'Setrika saja', 5000,  'kg',  3),
  ('bc', 'Bed cover',    25000, 'pcs', 4)
on conflict (kode) do nothing;

insert into public.durasi (kode, nama, jam, biaya_tambah, urutan) values
  ('reg', 'Reguler', 48, 0,    1),
  ('exp', 'Express', 24, 4000, 2),
  ('kil', 'Kilat',   6,  8000, 3)
on conflict (kode) do nothing;
