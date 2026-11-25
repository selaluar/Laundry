-- =====================================================================
-- Laundry Isih Express: hasil evaluasi UI/UX (25 Nov 2026)
-- Jalankan SETELAH 0007. Aman dijalankan ulang.
--
--   * Berat sampai 2 angka di belakang koma (mis. 4,85 kg): transaksi.jumlah numeric(7,2).
--   * Pelanggan diarsipkan, bukan dihapus: kolom pelanggan.aktif.
--     Pelanggan arsip yang datang lagi otomatis aktif kembali.
--   * View v_pelanggan: jumlah nota, total belanja, dan kunjungan terakhir per pelanggan.
-- =====================================================================

-- ---------- Arsip pelanggan ----------
alter table public.pelanggan add column if not exists aktif boolean not null default true;
comment on column public.pelanggan.aktif is 'false = diarsipkan (tidak tampil di daftar & saran), nota lama tetap ada';

-- ---------- Berat 2 desimal ----------
-- Kolom jumlah dipakai view v_transaksi dan kolom hitung total, jadi keduanya
-- dibuat ulang. Hanya dijalankan kalau skalanya belum 2.
do $$
begin
  if (select numeric_scale from information_schema.columns
       where table_schema = 'public' and table_name = 'transaksi' and column_name = 'jumlah') <> 2 then
    drop view if exists public.v_pelanggan;
    drop view if exists public.v_transaksi cascade;   -- ikut menghapus simpan_transaksi (dibuat ulang di bawah)
    alter table public.transaksi drop column total;
    alter table public.transaksi alter column jumlah type numeric(7, 2);
    alter table public.transaksi add column total integer generated always as
      (round((harga_satuan + biaya_tambah) * jumlah)::integer) stored;
  end if;
end $$;

drop function if exists public.simpan_transaksi(text, text, smallint, smallint, numeric, boolean, text, uuid, public.metode_bayar, timestamptz);
drop view if exists public.v_transaksi;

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
           no_wa = coalesce(nullif(trim(p_no_wa), ''), no_wa),
           aktif = true   -- pelanggan yang diarsipkan aktif lagi saat datang kembali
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

-- ---------- Ringkasan per pelanggan ----------
create or replace view public.v_pelanggan
with (security_invoker = true) as
select
  p.id, p.nama, p.no_wa, p.no_wa_angka, p.aktif, p.created_at,
  (count(t.id) filter (where t.dibatalkan_at is null))::int as jumlah_nota,
  (coalesce(sum(t.total) filter (where t.dibatalkan_at is null), 0))::bigint as total_belanja,
  max(t.masuk_at) filter (where t.dibatalkan_at is null) as terakhir_at
from public.pelanggan p
left join public.transaksi t on t.pelanggan_id = p.id
group by p.id;

-- ---------- Hak akses ----------
revoke all on public.v_transaksi, public.v_pelanggan from anon, authenticated;
grant select on public.v_transaksi, public.v_pelanggan to authenticated;
revoke execute on function public.simpan_transaksi(text, text, smallint, smallint, numeric, boolean, text, uuid, public.metode_bayar, timestamptz) from public, anon;
grant execute on function public.simpan_transaksi(text, text, smallint, smallint, numeric, boolean, text, uuid, public.metode_bayar, timestamptz) to authenticated;
