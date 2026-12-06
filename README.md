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
dan fungsi laporan untuk grafik),
`0008_arsip_pelanggan_berat_desimal.sql` (pelanggan bisa diarsipkan, berat
sampai 2 angka desimal seperti 4,85 kg, dan view `v_pelanggan`).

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
Tampilan mengikuti prototipe baru (8 layar) yang sudah memakai masukan dari
dokumen *Evaluasi UI/UX*: warna navy, font Inter, angka besar, dan status
ditulis dengan teks, bukan hanya warna.

| Menu | Isi |
|---|---|
| Beranda | Pesanan hari ini (dicuci, siap diambil, nota masuk, belum bayar), uang hari ini (diterima, keluar, belum lunas, laba kotor), hal yang perlu perhatian, transaksi terbaru |
| Pesanan | Daftar nota dengan filter status dan pencarian |
| Transaksi (tombol tengah) | Nota baru; berat sampai 2 angka desimal (−/+ naik 0,1 kg), pilih Bayar nanti / Tunai / QRIS / Transfer, lihat ringkasan sebelum simpan |
| Pelanggan | Cari, tambah, ubah, arsipkan (tidak dihapus), riwayat nota dan total belanja per pelanggan, buat transaksi langsung |
| Riwayat (pemilik) | Pendapatan, pengeluaran, laba per bulan dibanding bulan lalu; grafik omzet 6 bulan; jenis pesanan terlaris; pengeluaran per kategori |
| Pengeluaran | Catat uang keluar (kategori, nominal, hari ini/kemarin), batalkan dengan alasan. Kasir membukanya dari menu bawah, pemilik dari Beranda |
| Pengaturan (ikon gerigi) | Profil usaha, layanan & harga, akun & staf, contoh pesan WA, ganti kata sandi, bantuan, keluar |

Tema gelap, foto nota pengeluaran, dan ekspor Excel ditandai "segera hadir".

### Printer struk (Bluetooth, khusus Android)
Pengaturan → **Printer struk**: nyalakan/matikan fitur, pilih printer thermal
yang sudah dipasangkan di Bluetooth HP, ukuran kertas 58/80 mm, cetak otomatis
setiap transaksi baru, dan tes cetak. Saat aktif, tombol cetak muncul di
halaman detail nota. Pengaturan ini disimpan per HP.

Salin manifest yang sudah berisi izin internet, WhatsApp, dan Bluetooth:
```powershell
Copy-Item docs\AndroidManifest.xml android\app\src\main\AndroidManifest.xml -Force
```

Folder `desain/logo` berisi logo dan ikon aplikasi.

---

## Tahap berikutnya (belum dibuat)
- Ekspor laporan ke Excel/PDF
- Foto nota pengeluaran (bucket `nota-pengeluaran` sudah ada)
- Mengubah template pesan WA dari aplikasi
- Login dengan akun Google, lewat Google Cloud Console (OAuth) + Supabase Auth
- Notifikasi ke HP saat cucian lewat target, lewat Firebase Cloud Messaging
- Tema gelap
