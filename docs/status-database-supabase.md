# Status database Supabase — Laundry Isih Express

Diperbarui 25 November 2026 (migrasi 0008 dan semua layar prototipe baru). Project Supabase: `laundry-jemur` (ref `ogartahimgholgaxzozh`, region Singapura).

## Urutan migrasi

File di `supabase/migrations/` dijalankan berurutan di SQL Editor. Semuanya aman dijalankan ulang, dan sudah diuji dari database kosong (0001 sampai 0008).

| File | Isi |
|:--|:--|
| `0001_skema_laundry.sql` | Tabel layanan, durasi, pelanggan, transaksi, fungsi simpan transaksi |
| `0002_staf_dan_pendaftaran.sql` | Tabel `staf` (pemilik/kasir), `is_pemilik()`, `is_staf_aktif()` (dipindah ke skema `private`) |
| `0003_satuan_tambahan.sql` | Satuan pasang & m2 |
| `0004_kelola_layanan.sql` | Pemilik mengelola layanan & harga |
| `0005_catatan_whatsapp.sql` | Kolom `wa_konfirmasi_at`, `wa_selesai_at` |
| `0006_harga_rancangan.sql` | Harga rancangan, kelompok kiloan / rumah / barang |
| `0007_peran_pengeluaran_laporan.sql` | Semua isi Tahap 2 di bawah |
| `0008_arsip_pelanggan_berat_desimal.sql` | `pelanggan.aktif` (arsip), `transaksi.jumlah` jadi `numeric(7,2)`, view `v_pelanggan` |

Database live sudah berada di keadaan yang sama dengan hasil 0001–0007. Di riwayat migrasi Supabase, perubahan 24 Nov tercatat dengan nama `tahap2_peran_pengeluaran_laporan`, `rapikan_nomor_wa_62`, dan `selaraskan_dengan_aplikasi`. Isinya sama dengan file 0007. Migrasi 25 Nov tercatat sebagai `arsip_pelanggan_berat_desimal` (= file 0008).

## Peran

- Tabel `staf`: `user_id`, `nama`, `email`, `peran` (`pemilik` / `kasir`), `aktif`.
- Akun pertama otomatis pemilik aktif. Akun berikutnya menjadi kasir **nonaktif** sampai disetujui pemilik.
- Pemilik bisa menghapus akun (misalnya menolak pendaftar asing). Akun yang sudah pernah mencatat pengeluaran tidak bisa dihapus, cukup dinonaktifkan.
- Pemilik tidak bisa menghapus atau menurunkan akunnya sendiri.

## Tabel

| Tabel | Isi | Siapa boleh |
|:--|:--|:--|
| layanan | 12 layanan; `kelompok` (kiloan/rumah/barang), `pisah_durasi` (Cuci setrika = true), `label_satuan` (set, m²) | Semua staf baca; pemilik tambah/ubah |
| durasi | Reguler 48 jam Rp0, Express 24 jam +Rp5.000 (Kilat dihapus) | Semua staf baca; pemilik tambah/ubah |
| pelanggan | Nama, no_wa, `no_wa_angka` (format 62…, unik), `aktif` (false = diarsipkan; aktif lagi otomatis bila datang dengan nomor WA yang sama) | Semua staf |
| transaksi | + `metode_bayar`, `dibayar_at`, `dibatalkan_at`, `alasan_batal`, `wa_pengingat_at`, `kelompok`, `pisah_durasi`, `diubah_oleh` | Semua staf; tidak bisa dihapus |
| kategori_pengeluaran | 9 kategori biaya + "Ambil pribadi owner", "Setor ke bank" (bukan biaya) | Staf baca; pemilik ubah |
| pengeluaran | Tanggal kejadian, kategori, nominal, keterangan, foto, diisi oleh, batal | Pemilik semua; kasir hanya isiannya sendiri |
| pengeluaran_rutin | Pengingat bulanan (nama, kategori, perkiraan, tanggal) | Staf baca; pemilik kelola |
| pengaturan_toko | Satu baris: nama toko, alamat, WA toko, jam buka, `hari_pengingat` (3), 3 template WA | Staf baca; pemilik ubah |
| riwayat_harga | Otomatis setiap harga, biaya tambah, atau jam berubah | Pemilik baca |
| log_aktivitas | Otomatis setiap tambah/ubah/batal/kirim WA; `penting` = peringatan untuk pemilik | Pemilik semua; kasir isian sendiri; tidak ada yang bisa ubah/hapus |

Storage: bucket privat `nota-pengeluaran` (maks 500 KB, jpg/png/webp). Path wajib `{user_id}/nama-file.jpg`.

## Fungsi yang dipanggil aplikasi (`supabase.rpc(...)`)

| Fungsi | Untuk |
|:--|:--|
| `simpan_transaksi(p_nama, p_no_wa, p_layanan_id, p_durasi_id, p_jumlah, p_lunas, p_catatan, p_id, p_metode_bayar, p_masuk_at)` | Nota baru / edit; pelanggan dicari dari nomor WA. Dua parameter terakhir opsional |
| `batalkan_transaksi(p_id, p_alasan)` | Pengganti hapus nota |
| `tandai_wa(p_id, p_jenis)` | `nota` / `selesai` / `pengingat` setelah tombol WA ditekan |
| `batalkan_pengeluaran(p_id, p_alasan)` | Pengganti hapus pengeluaran |
| `catat_aktivitas(p_aksi, p_ringkasan)` | `masuk` / `keluar` / `ekspor` |
| `ringkasan_hari_ini()` | Beranda: nota masuk, siap diambil, lewat target, diambil belum bayar, uang masuk hari ini |
| `ringkasan_keuangan(p_dari, p_sampai)` | Pemilik: omzet, uang masuk, pengeluaran, uang keluar lain, laba, piutang |
| `laporan_harian(p_dari, p_sampai)` | Pemilik: per hari (dijumlah per minggu/bulan di aplikasi) |
| `omzet_bulanan(p_dari, p_sampai)` | Grafik batang |
| `perbandingan_bulan(p_bulan)` | Kartu perbandingan; bulan berjalan dibanding periode yang sama bulan lalu |
| `pesanan_per_jenis(p_bulan)` | Grafik pie (5 jenis, `urutan` = warna tetap) |
| `pesanan_per_layanan(p_bulan, p_jenis)` | Tabel rincian di bawah pie |

Daftar dibaca dari view `v_pelanggan` (jumlah nota, total belanja, nota terakhir), `v_transaksi` (kolom siap pakai: `nota`, `jenis_pesanan`, `label_satuan`, `lewat_target`, `diisi_terlambat`, `dibatalkan`) dan `v_pengeluaran`.

Placeholder template WA: `{nama_toko} {nota} {tanggal_masuk} {nama} {rincian} {total} {status_bayar} {target_selesai} {info_bayar} {jam_buka} {tanggal_selesai}`.

## Perubahan di aplikasi Flutter (24 Nov)

- Tombol **Hapus nota** diganti **Batalkan nota** (wajib isi alasan). Nota batal hilang dari daftar, terkunci, dan diberi tanda di halaman detail.
- Catatan kirim WA memakai fungsi `tandai_wa`.
- Model `Transaksi` membaca `metode_bayar`, `dibatalkan`, `alasan_batal`.
- `simpanTransaksi` menerima `metodeBayar` (opsional).

## Perubahan di aplikasi Flutter (25 Nov)

Semua layar mengikuti prototipe baru: Beranda, Pesanan, Transaksi, Detail, Pelanggan, Riwayat (pemilik), Pengeluaran, Pengaturan. File baru: `pelanggan_screen.dart`, `laporan_screen.dart`, `pengeluaran_screen.dart`, `pengaturan_screen.dart`. Ekspor, foto nota pengeluaran, printer, dan tema gelap belum dibuat.

## Asumsi sementara untuk hal yang belum diputuskan

Asumsi ini dipakai supaya Tahap 2 bisa berjalan. Semuanya bisa diubah tanpa membongkar skema.

1. **Laporan kasir:** kasir melihat uang masuk hari ini (untuk mencocokkan laci), tetapi tidak bisa membuka laporan keuangan lain.
2. **Metode bayar:** dicatat tunai/QRIS/transfer, bawaannya tunai.
3. **DP:** diputuskan TIDAK dipakai (24 Nov). Status bayar tetap Lunas / Belum bayar.
4. **Harga layanan selain cuci setrika:** memakai usulan rancangan; tidak ada biaya minimum atau diskon.
5. **Pengingat ambil:** 3 hari (diatur di `pengaturan_toko.hari_pengingat`).
6. **Nama toko:** Laundry Isih Express.

## Keputusan dari evaluasi UI/UX (24 Nov)

Prototipe: https://claude.ai/artifact/UwJviLmGQp2UD416TYQWYB

- Dashboard menampilkan ringkasan uang hari ini (diterima, keluar, belum lunas, laba kotor); grafik bulanan dan jenis pesanan terlaris ada di halaman Riwayat.
- Pembayaran sebagian (DP) tidak dipakai.
- Pelanggan diarsipkan, tidak dihapus → kolom `pelanggan.aktif` (0008, sudah).
- Berat bisa sampai 2 angka desimal (mis. 4,85 kg) → `transaksi.jumlah` jadi `numeric(7,2)` (0008, sudah). Uji: 4,85 kg Cuci setrika Reguler = Rp58.200.
- Tema gelap dan printer ditunda.

## Sudah diuji (24 Nov, semua data uji dibatalkan)

- **Nota & pelanggan:** nota baru dan total Express (5 kg = Rp60.000), tandai lunas dengan QRIS, nomor `0812…` dan `+62 812…` dikenali sebagai pelanggan yang sama.
- **Batal & hapus:** nota batal tidak bisa diubah, hapus nota ditolak.
- **Harga:** kenaikan harga tidak mengubah nota lama dan tercatat di riwayat harga. Pemilik bisa menambah layanan dan mengubah kelompoknya dari aplikasi.
- **Laporan:** laba memisahkan kategori bukan biaya, semua fungsi laporan berjalan.
- **Kasir dibatasi:** tidak bisa mengubah harga, membuka laporan keuangan, melihat pengeluaran orang lain, menghapus pemilik, atau menjadikan dirinya pemilik.
- **Peringatan:** pembatalan dan perubahan total setelah lunas oleh kasir muncul sebagai peringatan pemilik.

## Pengaturan yang perlu dilakukan di Dashboard Supabase

- Authentication > Sign In / Providers: matikan "Allow new users to sign up" bila akun kasir selalu dibuat lewat **Tambah staf**. Bila dibiarkan menyala, akun baru tetap tidak bisa melakukan apa pun sampai disetujui pemilik.
- Authentication > Passwords: nyalakan "Leaked password protection" (opsional; fitur paket Pro).
- Project gratis dijeda otomatis bila 7 hari tidak dipakai; aktifkan lagi dari dashboard.
