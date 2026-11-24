# Laundry Isih Express: aplikasi Flutter + Supabase

Aplikasi kasir laundry untuk mencatat transaksi (tambah, lihat, edit, batalkan),
memantau status cucian dengan timer, dan mengirim nota ke WhatsApp.
Datanya disimpan di **Supabase** (database PostgreSQL di internet), jadi bisa
dipakai di beberapa HP sekaligus dan tidak hilang kalau HP rusak.

```
Laundry/
├── assets/                       ← logo & ikon yang dipakai aplikasi
├── desain/                       ← gambar desain tiap layar (prototipe) & file logo
├── docs/                         ← rancangan aplikasi & status database
├── supabase/
│   ├── migrations/0001…0007_*.sql          ← tabel, aturan keamanan, fungsi laporan
│   └── contoh_data.sql                     ← (opsional) 4 transaksi contoh
├── lib/
│   ├── main.dart                 ← titik awal aplikasi + cek login
│   ├── config.dart               ← TEMPAT MENGISI URL & KUNCI SUPABASE
│   ├── theme.dart                ← warna & font sesuai desain
│   ├── models/models.dart        ← bentuk data (Transaksi, Layanan, dll.)
│   ├── data/laundry_repository.dart  ← semua perintah ke database
│   ├── utils/format.dart         ← format Rupiah, tanggal, durasi
│   ├── widgets/                  ← kartu nota & timeline status
│   └── screens/                  ← Login, Beranda, Riwayat, Detail, Form
└── test/widget_test.dart
```

---

## Bagian A. Menyiapkan Supabase (sekali saja, ±15 menit)

### 1. Buat project
1. Buka **supabase.com** → Sign in (bisa pakai akun GitHub/Google).
2. Klik **New project**. Isi nama `laundry-jemur`, buat **Database Password**
   (simpan baik-baik), pilih **Region: Southeast Asia (Singapore)** supaya cepat.
3. Tunggu sampai project selesai dibuat (1–2 menit).

### 2. Buat tabel dan aturan keamanan
1. Di menu kiri, buka **SQL Editor** → **New query**.
2. Buka file `supabase/migrations/0001_skema_laundry.sql`, salin **seluruh**
   isinya, tempel, lalu klik **Run**. Harus muncul "Success. No rows returned".
3. (Opsional) Ulangi dengan isi `supabase/contoh_data.sql` kalau ingin ada data
   contoh untuk dicoba.
4. Cek di **Table Editor**: harus ada tabel `layanan`, `durasi`, `pelanggan`,
   `transaksi`.

Lalu jalankan juga, satu per satu dan berurutan, dengan cara yang sama:
`0002_staf_dan_pendaftaran.sql` (daftar akun & persetujuan staf),
`0003_satuan_tambahan.sql` (satuan pasang & m2), dan
`0004_kelola_layanan.sql` (pemilik mengelola layanan & harga),
`0005_catatan_whatsapp.sql` (catatan pesan WhatsApp ke pelanggan),
`0006_harga_rancangan.sql` (harga sesuai rancangan: Reguler Rp7.000/kg,
Express 1 hari Rp12.000/kg, Kilat tidak dipakai, plus layanan sprei, bed cover,
selimut, gorden, karpet, sepatu, tas, boneka, dan jas yang dikelompokkan),
`0007_peran_pengeluaran_laporan.sql` (hak akses pemilik/kasir di semua tabel,
nota dibatalkan bukan dihapus, waktu & metode bayar, nomor WA format 62,
pengeluaran, riwayat harga, log aktivitas, pengaturan toko & template WA,
dan fungsi laporan untuk grafik).

Rincian tabel dan fungsi ada di `docs/status-database-supabase.md`.

File SQL ini aman dijalankan ulang; tabel yang sudah ada tidak akan terhapus.

### 3. Akun pemilik & staf
- Akun **pemilik** pertama bisa dibuat lewat tombol **Daftar** di aplikasi
  (orang pertama yang mendaftar otomatis jadi pemilik).
- Pemilik membuat akun kasir dari aplikasi: ketuk lingkaran nama di pojok kanan
  atas Beranda → **Kelola staf** → **Tambah staf**. Akun kasir langsung aktif.
  Fitur ini memakai Edge Function `supabase/functions/buat-staf`
  (pasang lewat Supabase CLI: `supabase functions deploy buat-staf`).
- Orang yang mendaftar sendiri lewat **Daftar** berstatus *menunggu* dan baru
  bisa memakai aplikasi setelah pemilik menekan **Setujui**.
- Setiap akun bisa mengganti kata sandinya lewat menu **Ganti kata sandi**.

Di Supabase (**Authentication → Sign In / Providers → Email**):
- Matikan **Confirm email** supaya akun hasil pendaftaran bisa langsung dipakai.
- Kalau pemilik selalu membuatkan akun lewat **Tambah staf**, kamu boleh
  mematikan **Allow new users to sign up**. Tombol Tambah staf tetap berfungsi.

### 4. Ambil alamat dan kunci
Buka **Project Settings → API** (di versi baru: **Data API** dan **API Keys**):
- **Project URL**, contoh `https://abcdxyz.supabase.co`
- **anon public key** (atau **publishable key** yang diawali `sb_publishable_`)

Jangan pakai **service_role / secret key** di aplikasi. Kunci itu bisa
melewati semua aturan keamanan.

---

## Bagian B. Menjalankan aplikasi Flutter

### 1. Pasang Flutter
Ikuti panduan resmi di **docs.flutter.dev/get-started/install** (pilih Windows
dan Android). Cek dengan perintah `flutter doctor`.

### 2. Lengkapi folder Android/iOS
Folder ini hanya berisi kode aplikasi. Buka terminal **di dalam folder
`jemur_laundry`**, lalu jalankan:

```bash
flutter create --org com.jemur --project-name jemur_laundry .
flutter pub get
```

Perintah pertama hanya menambahkan file yang belum ada (folder `android/`,
`ios/`, dll.); kode di `lib/` tidak ditimpa.

### 3. Izin internet & WhatsApp di Android
Buka `android/app/src/main/AndroidManifest.xml`, lalu:

- Tepat di atas baris `<application`, tambahkan:
  ```xml
  <uses-permission android:name="android.permission.INTERNET"/>
  ```
- Di dalam bagian `<queries>` (kalau belum ada, buat sebelum `</manifest>`):
  ```xml
  <queries>
      <intent>
          <action android:name="android.intent.action.VIEW" />
          <data android:scheme="https" />
      </intent>
  </queries>
  ```

### 4. Isi alamat & kunci Supabase
Buka `lib/config.dart`, ganti `ISI_PROJECT_URL_DI_SINI` dan
`ISI_ANON_KEY_DI_SINI` dengan nilai dari langkah A4 (untuk project laundry-jemur sudah terisi).

Cara lain tanpa mengubah file (lebih aman kalau kode diunggah ke GitHub):
```bash
flutter run --dart-define=SUPABASE_URL=https://abcdxyz.supabase.co --dart-define=SUPABASE_ANON_KEY=kunci_anon_anda
```

### 5. Jalankan
Sambungkan HP Android (aktifkan *USB debugging*) atau buka emulator, lalu:
```bash
flutter run
```
Tekan **Daftar** untuk membuat akun pertama (otomatis jadi pemilik).

### 6. Pasang ikon aplikasi (sekali saja)
Supaya ikon di HP/Chrome memakai logo baru (mesin cuci + gelembung), jalankan:
```
dart run flutter_launcher_icons
```

---

## Desain
Tampilan aplikasi mengikuti prototipe UI/UX "Laundry Isih Express – Prinsip UI/UX"
(4 layar: Beranda, Daftar nota, Nota baru, Detail nota) dan memakai logo
**Laundry App – Cepat, Bersih, Praktis**.

| Prinsip | Di aplikasi |
|---|---|
| Status sistem terlihat | Tanda "Tersinkron" di Beranda, progres Dicuci → Selesai → Diambil, total dihitung langsung, tombol "Menyimpan…" |
| Bahasa sehari-hari | Sedang dicuci, Siap diambil, Sudah diambil, Belum bayar |
| Kendali pengguna | Tombol **Urungkan** setelah ubah status atau status bayar; menutup formulir yang sudah diisi minta konfirmasi |
| Konsisten | Kartu nota sama di Beranda dan Daftar nota; warna status tetap |
| Mencegah kesalahan | Layanan & lama pengerjaan dipilih, berat pakai − / +, tombol Simpan aktif kalau isian benar (alasannya tertulis), peringatan sebelum menyerahkan cucian yang belum dibayar |
| Mengenali, bukan mengingat | Ketik nama → pelanggan lama muncul dan nomor WA terisi sendiri |
| Efisien | Tombol Nota baru di tengah menu bawah, kartu "Siap diambil" langsung membuka daftar tersaring, ketuk angka berat untuk mengetik hasil timbangan |
| Minimalis & aksesibel | Kontras teks minimal 4,5:1, tombol minimal 44 px, status ditulis dengan teks (bukan hanya warna) |

Folder `desain/logo` berisi logo baru (`logo-laundry-app.png`) dan ikon
aplikasi; logo lama Isih Express disimpan di `desain/logo/lama`. Folder
`desain/layar` berisi gambar layar versi sebelumnya.

---

## Cara kerjanya

| Di aplikasi | Yang terjadi di Supabase |
|---|---|
| Simpan transaksi baru | Fungsi `simpan_transaksi` membuat/memakai ulang pelanggan (berdasarkan nomor WA), lalu membuat nota dengan nomor urut otomatis |
| Harga & total | Disalin dari tabel `layanan` + `durasi` saat nota dibuat, jadi riwayat tidak berubah kalau harga dinaikkan |
| Keterangan waktu | `target_selesai_at` = waktu masuk + jam pengerjaan (Reguler 48 jam, Express 24 jam) |
| Tandai selesai / diambil | Kolom `status` diubah; waktu `selesai_at` / `diambil_at` dicatat otomatis |
| Beranda | Fungsi `ringkasan_hari_ini` menghitung nota masuk, siap diambil, dan uang masuk hari ini (WIB) |
| HP kasir lain menambah nota | Daftar ikut ter-update (fitur Realtime) |
| Orang tanpa login | Ditolak oleh aturan Row Level Security |

### Kabar ke pelanggan lewat WhatsApp
- Begitu pesanan disimpan, WhatsApp pelanggan **langsung terbuka** dengan pesan
  konfirmasi berisi nomor nota, layanan, jumlah, total biaya, status bayar,
  dan perkiraan selesai.
- Tombol **Selesai & kabari pelanggan** mengubah status jadi selesai lalu
  membuka WhatsApp dengan pesan "cucian sudah selesai, siap diambil".
- Kartu **Kabar ke pelanggan** di halaman detail menunjukkan pesan mana yang
  sudah dikirim dan kapan, serta tombol untuk mengirim ulang.
- WhatsApp dibuka dengan pesan yang sudah terisi; kasir tinggal menekan
  **Kirim**. Pengiriman otomatis tanpa membuka WhatsApp butuh WhatsApp
  Business API (berbayar), belum dipakai di sini.
- Teks pesan bisa diubah di `lib/utils/whatsapp.dart`, nama toko di
  `lib/config.dart` (`namaToko`).

### Mengubah harga atau menambah layanan
Masuk sebagai **pemilik**, ketuk lingkaran nama di pojok kanan atas Beranda →
**Kelola layanan & harga**. Di sana pemilik bisa:
- mengubah harga layanan dan biaya tambahan Express,
- menambah layanan baru (misal Cuci sepatu per pasang, Cuci karpet per m2),
- menyembunyikan layanan tanpa menghapus riwayat nota.

Di formulir nota, layanan aktif tampil berkelompok (Kiloan, Perlengkapan rumah,
Barang khusus) sesuai kelompok yang dipilih pemilik. Kasir hanya bisa melihat
harga, tidak bisa mengubahnya. Harga baru hanya berlaku untuk nota baru.

### Tabel
- **staf**: akun pemilik & kasir (kasir baru aktif setelah disetujui pemilik)
- **layanan**: kode, nama, harga per satuan, satuan (kg/pcs/pasang/m2), kelompok
  (kiloan/rumah/barang)
- **durasi**: Reguler/Express, jam pengerjaan, biaya tambahan per satuan
- **pelanggan**: nama, nomor WA (unik, dirapikan ke format 62)
- **transaksi**: nomor nota, pelanggan, layanan, durasi, jumlah, total,
  status (dicuci/selesai/diambil), lunas, metode & waktu bayar, catatan,
  waktu masuk/target/selesai/diambil, dibatalkan + alasan
- **pengeluaran**, **kategori_pengeluaran**, **pengeluaran_rutin**: uang keluar
  toko untuk menghitung laba
- **pengaturan_toko**: nama toko, jam buka, template pesan WA
- **riwayat_harga**, **log_aktivitas**: catatan otomatis, tidak bisa diubah
- **v_transaksi**, **v_pengeluaran** (view): dipakai aplikasi

### Hak akses
| | Pemilik | Kasir |
|---|---|---|
| Nota, status, bayar, kirim WA | Ya | Ya |
| Batalkan nota (wajib alasan) | Ya | Ya, pemilik mendapat peringatan |
| Ubah harga & layanan | Ya | Tidak |
| Pengeluaran | Semua | Hanya isiannya sendiri |
| Laporan keuangan | Ya | Hanya ringkasan hari ini |
| Kelola staf | Ya | Tidak |

---

## Tahap berikutnya (belum dibuat)
- Halaman **Pelanggan** (daftar & riwayat per pelanggan)
- Halaman **Laporan** untuk pemilik (grafik pie jenis pesanan, grafik batang
  omzet per bulan dibanding bulan lalu, pengeluaran & laba, ekspor Excel)
- Halaman **Pengeluaran** dan **Pengaturan toko** di aplikasi (tabel & fungsinya sudah ada di database)
- Login dengan akun Google, lewat Google Cloud Console (OAuth) + Supabase Auth
- Notifikasi ke HP saat cucian lewat target, lewat Firebase Cloud Messaging
- Cetak struk ke printer bluetooth
