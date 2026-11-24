---
title: "Rancangan Aplikasi Kasir & Laporan Omzet — Laundry Isih Express"
date: "12 November 2026"
---

> Catatan 24 November 2026: Tahap 2 (skema Supabase) sudah selesai. Lihat `status-database-supabase.md` untuk keadaan database terbaru dan asumsi sementara atas hal yang belum diputuskan. Peran disimpan di tabel `staf` (bukan `profil`), dan kelompok layanan memakai kode `kiloan` / `rumah` / `barang`.

## Ringkasan

Aplikasi ini adalah aplikasi Flutter untuk satu toko Laundry Isih Express. Isinya dua sisi: admin/kasir mengurus pesanan cucian dari masuk sampai diambil, lalu mengirim nota ke WhatsApp pelanggan; owner melihat omzet, pengeluaran, dan laba toko, termasuk grafik pie jenis pesanan dan grafik batang omzet per bulan yang dibandingkan dengan bulan sebelumnya, serta mengatur harga layanan.

Rancangan ini disusun dari jawaban pemilik aplikasi (12 November 2026), ide awal aplikasi pencatatan riwayat transaksi laundry, dan skema database Supabase yang sudah ada di project (`skema-database-supabase.sql`). Yang sudah ada: tabel layanan, lama pengerjaan, pelanggan, transaksi, dan fungsi simpan transaksi. Yang belum ada: peran owner dan kasir, pencatatan pengeluaran, laporan laba, dan kode aplikasi.

Bagian terakhir memuat hal yang masih menunggu keputusan.

## Latar belakang

Pencatatan laundry yang manual (buku nota atau kertas) biasanya membuat owner sulit menjawab pertanyaan sederhana: berapa uang masuk hari ini, cucian mana yang belum diambil, dan apakah bulan ini untung. Aplikasi ini ingin menyelesaikan hal berikut:

- **Omzet tidak terlihat langsung.** Owner harus menjumlah nota satu per satu untuk tahu penghasilan harian atau bulanan.
- **Laba tidak diketahui.** Pengeluaran seperti deterjen, pewangi, plastik, listrik, air, dan gaji tidak dicatat berdampingan dengan pemasukan.
- **Status cucian tidak jelas.** Kasir harus mengingat cucian mana yang masih dicuci, sudah selesai, atau sudah diambil.
- **Pelanggan tidak dikabari.** Pelanggan tidak menerima nota dan tidak tahu kapan cuciannya selesai, sehingga sering bertanya lewat chat.
- **Harga berubah tanpa jejak.** Kalau harga naik, nota lama bisa ikut terhitung dengan harga baru.

Cara toko mencatat saat ini (buku, Excel, atau aplikasi lain) belum dikonfirmasi, dan masuk daftar hal yang belum diputuskan.

## Istilah dan alur bisnis

| Istilah | Arti |
|:-------------------|:---------------------------------------------------------------|
| Nota / transaksi | Satu kali pelanggan menitipkan cucian. Nomor nota dibuat otomatis berurutan (0001, 0002, ...) |
| Layanan | Jenis pekerjaan, dari kiloan (cuci setrika, cuci kering, setrika saja) sampai satuan (sprei, bed cover, sepatu, tas, dll.). Satuannya kg, pcs, atau m² |
| Kelompok layanan | Pengelompokan layanan untuk laporan: Kiloan, Perlengkapan rumah, Barang khusus |
| Lama pengerjaan | Reguler (2 hari) atau Express (1 hari). Express punya biaya tambahan per satuan |
| Jenis pesanan | Kelompok yang dipakai di grafik pie: gabungan layanan dan lama pengerjaan (lihat bagian Visualisasi data) |
| Target selesai | Waktu masuk ditambah lama pengerjaan; dihitung otomatis |
| Status cucian | **Dicuci** (baru masuk dan sedang dikerjakan), **Selesai** (siap diambil), **Diambil** (sudah diserahkan ke pelanggan) |
| Status bayar | **Lunas** atau **Belum bayar**. Pelanggan bisa membayar saat menitipkan atau saat mengambil |
| Omzet | Nilai seluruh nota yang masuk pada suatu periode, sudah dibayar atau belum |
| Uang masuk | Pembayaran yang benar-benar diterima pada suatu periode |
| Piutang | Nota yang belum dibayar |
| Pengeluaran | Uang keluar untuk operasional toko: bahan, listrik, air, gaji, sewa, perawatan mesin, dll. |
| Laba | Uang masuk dikurangi pengeluaran pada periode yang sama |

Alur satu cucian:

1. Pelanggan datang membawa cucian. Kasir mencari pelanggan dari nomor WA, atau membuat pelanggan baru.
2. Kasir memilih layanan dan lama pengerjaan, menimbang atau menghitung cucian, lalu mengisi jumlahnya. Total dan target selesai dihitung otomatis.
3. Kasir menandai **Lunas** bila pelanggan langsung membayar, atau membiarkan **Belum bayar**.
4. Nota tersimpan dengan status **Dicuci**. Kasir menekan **Kirim nota ke WA**; WhatsApp terbuka dengan pesan nota yang sudah terisi, lalu kasir menekan Kirim.
5. Setelah cucian selesai, kasir mengubah status menjadi **Selesai** dan menekan **Kabari pelanggan**; WhatsApp terbuka dengan pesan "cucian sudah selesai" beserta total yang harus dibayar bila belum lunas.
6. Saat pelanggan mengambil, kasir menandai **Lunas** (bila belum) dan mengubah status menjadi **Diambil**.

Contoh: pelanggan menitipkan 5 kg cuci setrika Express pada Senin pukul 09.00. Total = (Rp7.000 + Rp5.000) × 5 = Rp60.000, sama dengan tarif Express Rp12.000 per kg. Target selesai Selasa pukul 09.00.

## Rumus perhitungan

Semua angka laporan dihitung dari transaksi dan pengeluaran, tidak disimpan sebagai angka jadi, supaya tidak ada angka yang "lupa diperbarui".

**1. Total nota.** Total = (harga per satuan + biaya tambahan lama pengerjaan) × jumlah. Harga yang dipakai adalah harga saat nota dibuat; kalau owner mengubah harga, nota lama tidak ikut berubah. Rumus ini sudah ada di skema database (kolom `total` dihitung otomatis).

**2. Omzet periode.** Jumlah total semua nota yang **masuk** pada periode itu, tidak termasuk nota yang dibatalkan.

**3. Uang masuk periode.** Jumlah total nota yang **dibayar** pada periode itu, menurut tanggal bayar, bukan tanggal masuk. Contoh: nota masuk 30 November tetapi dibayar 2 Desember dihitung sebagai uang masuk bulan Desember.

**4. Piutang.** Jumlah total nota yang belum dibayar, dari semua tanggal.

**5. Laba periode.** Laba = uang masuk − pengeluaran pada periode yang sama.

Contoh satu hari: 12 nota masuk senilai Rp540.000; 9 di antaranya dibayar hari itu senilai Rp410.000, ditambah 2 nota kemarin yang dibayar hari ini senilai Rp95.000. Pengeluaran hari itu deterjen Rp85.000 dan plastik Rp30.000.

- Omzet = Rp540.000
- Uang masuk = Rp410.000 + Rp95.000 = Rp505.000
- Pengeluaran = Rp115.000
- Laba = Rp505.000 − Rp115.000 = Rp390.000

Laba di sini adalah laba kas sederhana. Penyusutan mesin cuci dan modal awal tidak dihitung, jadi di aplikasi diberi nama "Laba (uang masuk − pengeluaran)".

Pengeluaran besar yang berlaku untuk sebulan (sewa toko, gaji bulanan) dicatat pada tanggal dibayar. Akibatnya laba harian bisa minus pada hari pembayaran itu; karena itu laporan owner menonjolkan laba **bulanan**.

## Pengguna dan hak akses

Ada dua peran. Owner mengatur toko dan melihat keuangan; admin/kasir menjalankan pesanan harian.

| Hal | Owner | Admin / kasir |
|:-------------------------------------|:-------------|:-------------|
| Membuat dan mengubah nota, status cucian, status bayar | Ya | Ya |
| Kirim nota dan kabar selesai ke WA pelanggan | Ya | Ya |
| Membatalkan nota | Ya | Ya, wajib isi alasan; owner diberi tahu |
| Mengatur harga layanan dan lama pengerjaan | Ya | Tidak (hanya melihat) |
| Mencatat pengeluaran | Ya | Ya (pengeluaran harian kecil, mis. beli plastik) |
| Melihat laporan omzet, pengeluaran, dan laba | Semua periode | Hanya ringkasan hari ini (lihat bagian belum diputuskan) |
| Membuat dan menonaktifkan akun kasir | Ya | Tidak |
| Mengubah template pesan WA dan data toko | Ya | Tidak |
| Melihat riwayat aktivitas | Semua | Hanya isian sendiri |

Hak akses dijalankan di database dengan Row Level Security berdasarkan peran di tabel `profil`, bukan hanya disembunyikan di tampilan. Skema yang sekarang masih mengizinkan semua pengguna yang login mengubah semua tabel, jadi aturan ini perlu ditambahkan.

## Pengaturan harga oleh owner

Owner mengatur daftar harga sendiri dari aplikasi, tanpa mengubah kode:

1. **Layanan:** tambah, ubah nama, ubah harga per kg atau per pcs, ubah urutan tampil, dan nonaktifkan layanan yang tidak dijual lagi. Layanan tidak dihapus permanen supaya nota lama tetap terbaca.
2. **Lama pengerjaan:** ubah durasi (jam) dan biaya tambahan per satuan.
3. **Berlaku sejak:** perubahan harga berlaku untuk nota baru sejak disimpan. Nota lama tetap memakai harga lama karena harga disalin ke nota saat dibuat.
4. **Riwayat harga:** setiap perubahan harga tercatat (harga lama, harga baru, siapa, kapan), sehingga owner bisa melihat kapan harga naik.

Harga awal (12 November 2026). Tarif cuci setrika ditetapkan pemilik: Reguler Rp7.000/kg dan Express 1 hari Rp12.000/kg. Layanan lain adalah usulan berdasarkan layanan yang umum di laundry lain, dan bisa diubah owner kapan saja dari aplikasi.

Harga tiap layanan disimpan sebagai harga Reguler, lalu lama pengerjaan menambah biaya per satuan, sehingga Express Rp12.000 = Rp7.000 + Rp5.000.

| Lama pengerjaan | Durasi | Biaya tambahan per satuan | Status |
|:------------------|:------------|------------:|:------------------|
| Reguler | 2 hari | Rp0 | Ditetapkan |
| Express | 1 hari | Rp5.000 | Ditetapkan |

| Kelompok | Layanan | Satuan | Reguler | Express |
|:----------------|:------------------------|:--------|---------:|---------:|
| Kiloan | Cuci setrika | per kg | Rp7.000 | Rp12.000 |
| Kiloan | Cuci kering lipat | per kg | Rp5.000 | Rp10.000 |
| Kiloan | Setrika saja | per kg | Rp5.000 | Rp10.000 |
| Perlengkapan rumah | Sprei + sarung bantal | per set | Rp12.000 | Rp17.000 |
| Perlengkapan rumah | Bed cover | per pcs | Rp25.000 | Rp30.000 |
| Perlengkapan rumah | Selimut | per pcs | Rp15.000 | Rp20.000 |
| Perlengkapan rumah | Gorden | per kg | Rp12.000 | Rp17.000 |
| Perlengkapan rumah | Karpet | per m² | Rp15.000 | Rp20.000 |
| Barang khusus | Cuci sepatu | per pasang | Rp25.000 | Rp30.000 |
| Barang khusus | Cuci tas | per pcs | Rp30.000 | Rp35.000 |
| Barang khusus | Boneka | per pcs | Rp20.000 | Rp25.000 |
| Barang khusus | Jas / blazer | per pcs | Rp25.000 | Rp30.000 |

Catatan harga:

- Hanya ada dua pilihan lama pengerjaan: Reguler dan Express. Layanan Kilat (6 jam) tidak dipakai, dan baris Kilat di skema database yang lama dihapus.
- Karpet memakai satuan m², jadi pilihan satuan di database bertambah dari kg dan pcs menjadi kg, pcs, dan m². Sepatu dan sprei disimpan sebagai pcs, dengan nama satuan tampil "pasang" dan "set".
- Harga di skema database yang lama (cuci setrika Rp8.000, Express +Rp4.000) diganti dengan tabel ini saat skema diperbarui.

## Kirim nota lewat WhatsApp

Nota dikirim dengan tombol yang membuka WhatsApp di HP kasir, dengan pesan sudah terisi. Kasir tinggal menekan Kirim. Cara ini gratis, tidak butuh layanan pihak ketiga, dan memakai nomor WhatsApp toko yang sudah dikenal pelanggan.

Cara kerja:

1. Nomor pelanggan dirapikan otomatis ke format internasional: 0812-3456-7890 → 6281234567890.
2. Aplikasi membuka tautan `https://wa.me/6281234567890?text=...` lewat paket `url_launcher`. Di HP, tautan ini langsung membuka aplikasi WhatsApp atau WhatsApp Business.
3. Setelah tombol ditekan, aplikasi mencatat "nota dibuka di WA pada ..." di nota itu. Aplikasi tidak bisa memastikan pesan benar-benar terkirim, jadi tulisannya "dibuka di WA", bukan "terkirim".

Ada tiga jenis pesan, dan isinya diatur owner sebagai template:

| Pesan | Kapan | Isi |
|:----------------|:-------------------|:------------------------------------------------|
| Nota masuk | Setelah nota disimpan | Nama toko, nomor nota, tanggal masuk, layanan, jumlah, total, status bayar, target selesai |
| Cucian selesai | Setelah status diubah ke Selesai | Nomor nota, cucian siap diambil, total yang harus dibayar bila belum lunas, jam buka toko |
| Pengingat ambil | Cucian Selesai tapi belum diambil beberapa hari | Pengingat sopan dengan nomor nota |

Contoh pesan nota masuk:

> | \*LAUNDRY ISIH EXPRESS\*
> | Nota #0123 · Kam, 12 Nov 2026 09.00
> | Budi
> | Cuci setrika (Express) 5 kg × Rp12.000
> | \*Total: Rp60.000\* (Belum bayar)
> | Selesai: Jum, 13 Nov 2026 09.00
> | Terima kasih

Bila pelanggan tidak punya nomor WA, tombol kirim disembunyikan dan nota tetap bisa dibuat.

Pengiriman otomatis tanpa menekan Kirim (WhatsApp Business API atau gateway seperti Fonnte/Wablas) tidak dipakai di versi pertama karena berbayar dan butuh nomor khusus. Bisa ditambahkan nanti tanpa mengubah alur, karena isi pesan sudah berupa template.

## Pengeluaran dan laba

Pengeluaran dicatat supaya owner bisa melihat laba, bukan hanya omzet.

- **Isian:** tanggal, kategori, nominal, keterangan, dan foto nota (opsional).
- **Kategori awal** (bisa ditambah owner): Bahan cuci (deterjen, pewangi, pelembut), Plastik & kemasan, Listrik, Air, Gas, Gaji, Sewa tempat, Perawatan & servis mesin, Lain-lain.
- **Kategori bukan biaya:** owner bisa menandai kategori seperti "Ambil pribadi owner" atau "Setor ke bank" sebagai bukan biaya, supaya tidak mengurangi laba tetapi tetap tercatat sebagai uang keluar dari laci.
- **Pengeluaran rutin:** listrik, sewa, dan gaji bisa dibuat sebagai pengingat bulanan; owner atau kasir tinggal mengonfirmasi nominalnya saat dibayar.

## Visualisasi data di laporan owner

Laporan owner punya dua grafik utama: grafik pie jumlah pesanan per jenis, dan grafik batang omzet per bulan yang bisa dibandingkan dengan bulan sebelumnya. Keduanya ada di Beranda owner (versi ringkas) dan di halaman Laporan (versi lengkap). Kasir tidak melihat grafik ini.

### Kontrol di atas grafik

Satu baris di atas kedua grafik berisi pilihan **bulan** (bawaan: bulan ini) dan pilihan **tahun**. Mengganti bulan mengubah grafik pie, kartu perbandingan, dan bar yang disorot di grafik batang sekaligus, supaya semua angka di layar membahas periode yang sama.

### Kartu perbandingan

Di atas grafik ada tiga kartu untuk bulan terpilih:

| Kartu | Isi | Perbandingan |
|:-----------------|:------------------------------------|:--------------------------------------|
| Omzet | Total nilai nota bulan ini | Selisih Rp dan persen terhadap bulan lalu |
| Jumlah pesanan | Banyaknya nota bulan ini | Selisih nota dan persen terhadap bulan lalu |
| Rata-rata per nota | Omzet ÷ jumlah pesanan | Selisih terhadap bulan lalu |

Rumus perubahan: (bulan ini − bulan lalu) ÷ bulan lalu × 100%. Naik ditulis hijau dengan tanda ▲, turun merah dengan tanda ▼, jadi arti angka tidak hanya bergantung pada warna. Bila bulan lalu nol (bulan pertama toko memakai aplikasi), kartu menulis "belum ada pembanding".

**Bulan yang masih berjalan dibandingkan dengan periode yang sama bulan lalu.** Pada 12 November, omzet 1–12 November dibandingkan dengan omzet 1–12 Oktober, bukan dengan Oktober penuh. Tanpa aturan ini, bulan berjalan hampir selalu terlihat turun. Kartunya diberi keterangan "1–12 Nov vs 1–12 Okt".

### Grafik batang: omzet per bulan

- **Isi:** satu batang per bulan, 12 bulan terakhir (atau sejak data pertama bila belum 12 bulan). Tinggi batang = omzet bulan itu (rumus 2).
- **Penyorotan:** batang bulan terpilih memakai warna utama; batang bulan sebelumnya memakai warna yang sama tetapi lebih muda; batang lain abu-abu. Jadi perbandingan dua bulan langsung terlihat tanpa grafik kedua.
- **Bulan berjalan:** batangnya diberi garis putus-putus dan label "s.d. 12 Nov", karena belum lengkap.
- **Label:** nilai omzet ditulis di atas batang dalam juta (mis. 15,5 jt). Di HP yang sempit, label hanya untuk bulan terpilih dan bulan lalu.
- **Sentuh/arahkan:** menampilkan nama bulan, omzet lengkap dalam Rp, jumlah pesanan, dan perubahan dibanding bulan sebelumnya. Menyentuh batang juga memilih bulan itu.
- **Garis bantu:** sumbu Y mulai dari Rp0 supaya tinggi batang jujur; garis kisi tipis.
- **Satu sumbu saja:** jumlah pesanan tidak digambar di grafik yang sama dengan omzet, karena satuannya berbeda. Jumlah pesanan ada di kartu dan di tooltip.

### Grafik pie: jumlah pesanan per jenis

12 layanan terlalu banyak untuk satu pie (irisan kecil tidak terbaca), jadi grafik memakai lima jenis pesanan. Cuci setrika dipisah Reguler dan Express karena keduanya layanan utama dan harganya berbeda.

| Jenis pesanan (irisan) | Layanan yang masuk |
|:------------------------------|:------------------------------------------|
| Cuci setrika Reguler | Cuci setrika dengan lama pengerjaan Reguler |
| Cuci setrika Express | Cuci setrika dengan lama pengerjaan Express |
| Kiloan lain | Cuci kering lipat, setrika saja |
| Perlengkapan rumah | Sprei, bed cover, selimut, gorden, karpet |
| Barang khusus | Sepatu, tas, boneka, jas/blazer |

- **Yang dihitung:** jumlah nota (bukan kg dan bukan Rp) pada bulan terpilih, tidak termasuk nota yang dibatalkan.
- **Bentuk:** donat (pie berlubang) dengan total pesanan di tengahnya, irisan diurutkan dari terbesar searah jarum jam.
- **Label:** setiap irisan punya legenda berisi nama, jumlah nota, dan persen. Warna tiap jenis tetap sama di semua bulan, jadi "Barang khusus" selalu berwarna sama walaupun urutannya berubah.
- **Pilihan tampilan:** tombol kecil "Jumlah nota / Omzet" untuk melihat pembagian yang sama menurut omzet. Bawaannya jumlah nota, sesuai permintaan.
- **Rincian:** menyentuh irisan membuka tabel rincian per layanan di bawahnya: layanan, jumlah nota, total kg/pcs, omzet, dan perubahan dibanding bulan lalu.

### Contoh tampilan dengan data contoh

Angka berikut berasal dari data pesanan buatan (bukan data toko) dengan harga di atas, hanya untuk menggambarkan isi layar:

- Omzet Oktober 2026 Rp15.090.500 dibanding September Rp13.777.000: ▲ Rp1.313.500 (+9,5%).
- Jumlah pesanan Oktober 395 nota dibanding September 359: ▲ 36 nota (+10,0%).
- Pie Oktober: Cuci setrika Reguler 29%, Perlengkapan rumah 23%, Kiloan lain 19%, Cuci setrika Express 17%, Barang khusus 12%.

### Cara data dihitung

Angka grafik dihitung di database, bukan di HP, supaya sama dengan laporan lain:

| Fungsi Supabase (usulan) | Hasil |
|:--------------------------------|:------------------------------------------------|
| `omzet_bulanan(p_dari, p_sampai)` | Satu baris per bulan: bulan, omzet, jumlah pesanan, rata-rata per nota |
| `perbandingan_bulan(p_bulan)` | Angka bulan terpilih dan pembandingnya (bulan lalu penuh, atau periode yang sama bila bulan berjalan) |
| `pesanan_per_jenis(p_bulan)` | Satu baris per jenis pesanan: jumlah nota, omzet, persen |
| `pesanan_per_layanan(p_bulan, p_jenis)` | Rincian per layanan untuk tabel di bawah pie |

Jenis pesanan ditentukan dari kolom baru `kelompok` di tabel layanan ditambah lama pengerjaan. Bila owner menambah layanan baru, ia memilih kelompoknya, dan layanan itu otomatis masuk irisan yang benar.

Di Flutter, kedua grafik dibuat dengan paket `fl_chart` (`PieChart` dan `BarChart`).

## Riwayat aktivitas

Setiap perubahan disimpan: siapa, kapan, data apa, nilai sebelum dan sesudahnya.

| Yang dicatat | Cakupan |
|:---------------------------|:-------------------------------------------|
| Buat, ubah, batal nota | Termasuk perubahan jumlah, layanan, status cucian, status bayar |
| Perubahan harga dan lama pengerjaan | Harga lama, harga baru, siapa, kapan |
| Tambah, ubah, batal pengeluaran | Semua kategori |
| Tombol kirim WA ditekan | Jenis pesan dan waktunya |
| Masuk dan keluar akun | Owner dan kasir |

Aturan yang membuat riwayat ini bisa dipercaya:

- Nota dan pengeluaran tidak pernah dihapus permanen; yang salah dibatalkan dengan alasan dan tetap terlihat di riwayat.
- Riwayat tidak bisa diubah atau dihapus oleh siapa pun.
- Owner diberi tahu bila kasir membatalkan nota atau mengubah total nota yang sudah lunas, karena dua hal ini paling rawan selisih uang.

## Modul dan layar

| Modul | Isi | Siapa |
|:----------------|:-------------------------------------------------|:-----------|
| Pembuka dan masuk | Logo Laundry Isih Express, login email dan kata sandi, tampilan menyesuaikan peran | Semua |
| Beranda kasir | Nota masuk hari ini, cucian siap diambil, cucian lewat target, tombol besar **+ Nota baru** | Kasir |
| Beranda owner | Omzet, uang masuk, pengeluaran, dan laba hari ini dan bulan ini; kartu perbandingan dengan bulan lalu; grafik batang omzet per bulan dan pie jenis pesanan versi ringkas; piutang; cucian lewat target | Owner |
| Nota baru / ubah nota | Cari pelanggan dari nomor WA atau nama, pilih layanan dan lama pengerjaan, jumlah, lunas atau belum, catatan; total dan target selesai tampil langsung | Semua |
| Daftar cucian | Tab Dicuci / Selesai / Diambil, pencarian nomor nota, nama, atau nomor WA; saringan belum bayar dan lewat target | Semua |
| Detail nota | Rincian nota, ubah status, tandai lunas, tombol **Kirim nota ke WA** dan **Kabari pelanggan**, riwayat perubahan | Semua |
| Pelanggan | Daftar pelanggan, riwayat nota per pelanggan, total belanja, ubah nomor WA | Semua |
| Pengeluaran | Catat pengeluaran dengan foto nota, daftar per hari dan per kategori | Semua (kasir hanya isiannya sendiri) |
| Laporan | Grafik batang omzet per bulan dengan perbandingan bulan lalu, grafik pie jumlah pesanan per jenis dengan rincian per layanan; omzet, uang masuk, pengeluaran, laba per hari, minggu, bulan; nota belum bayar; ekspor PDF dan Excel | Owner |
| Harga & layanan | Atur layanan, harga, lama pengerjaan, riwayat harga | Owner |
| Pengaturan toko | Nama, alamat, nomor WA toko, jam buka, template pesan WA, kategori pengeluaran, akun kasir | Owner |
| Riwayat aktivitas | Siapa mengubah apa dan kapan | Owner (kasir: isian sendiri) |
| Akun | Profil, ubah kata sandi, tema terang/gelap, keluar | Semua |

**Konfirmasi dan batalkan.** Setiap simpan yang menyangkut uang (tandai lunas, batal nota, pengeluaran) memakai konfirmasi singkat, lalu tombol "Batalkan" selama beberapa detik setelahnya.

**Isi terlambat.** Nota dan pengeluaran menyimpan dua waktu: waktu kejadian (bisa dipilih kasir, misalnya pengeluaran kemarin yang lupa dicatat) dan waktu input (otomatis). Laporan disusun menurut waktu kejadian. Isian yang terlambat lebih dari satu hari diberi tanda "diisi terlambat" di laporan owner.

## Rancangan data (usulan)

Tabel yang bertanda *sudah ada* sudah ada di `skema-database-supabase.sql`; sisanya usulan tambahan.

| Tabel | Isi utama | Status |
|:--------------------|:------------------------------------------------|:-------------|
| layanan | Kode, nama, harga, satuan (kg/pcs), aktif, urutan | Sudah ada; tambah kolom `kelompok`, dan satuan `m2` |
| durasi | Reguler / Express, jam, biaya tambahan | Sudah ada; baris Kilat dihapus |
| pelanggan | Nama, nomor WA (dirapikan otomatis, tidak boleh ganda) | Sudah ada |
| transaksi | No. nota, pelanggan, salinan harga, jumlah, total, status cucian, lunas, waktu masuk/selesai/diambil | Sudah ada; perlu tambahan kolom di bawah |
| profil | Akun pengguna, nama, peran (owner / kasir), aktif | Baru |
| pengeluaran | Tanggal kejadian, kategori, nominal, keterangan, foto, diisi oleh, batal + alasan | Baru |
| kategori_pengeluaran | Nama, termasuk biaya atau bukan, aktif | Baru |
| riwayat_harga | Layanan/durasi, harga lama, harga baru, diubah oleh, waktu | Baru |
| log_aktivitas | Tabel, id data, aksi, nilai sebelum dan sesudah, oleh, waktu | Baru |
| pengaturan_toko | Nama toko, alamat, nomor WA toko, jam buka, template pesan WA | Baru |

Tambahan kolom di `transaksi`:

- `dibayar_at`: waktu pembayaran, supaya uang masuk dihitung menurut tanggal bayar.
- `dibatalkan_at`, `alasan_batal`: pengganti hapus.
- `wa_nota_at`, `wa_selesai_at`: kapan tombol kirim WA terakhir ditekan.

Aturan penting:

- Nomor nota berurutan dan tidak pernah dipakai ulang, termasuk nota yang dibatalkan.
- Pelanggan dicari dari nomor WA; nomor yang sama tidak bisa menjadi dua pelanggan.
- Laporan dihitung di database (view atau fungsi), bukan di HP, supaya angka owner dan kasir selalu sama.

## Pemeriksaan otomatis: logika dan AI

Semua yang menyangkut angka memakai logika biasa, bukan AI, supaya hasilnya selalu sama dan bisa ditelusuri.

| Pemeriksaan | Pakai | Ditampilkan ke |
|:--------------------------------------|:--------------|:---------------|
| Cucian lewat target selesai tapi masih Dicuci | Logika | Kasir dan owner |
| Cucian Selesai belum diambil lebih dari 7 hari | Logika | Kasir (dengan tombol pengingat WA) |
| Nota Diambil tapi belum lunas | Logika | Kasir dan owner |
| Nota dibatalkan atau total diubah setelah lunas | Logika | Owner |
| Pengeluaran jauh di atas rata-rata kategorinya | Logika | Owner |
| Nomor WA tidak wajar (terlalu pendek, bukan angka) | Logika | Kasir saat mengisi |
| Ringkasan harian dalam kalimat untuk owner | AI (opsional, tahap akhir) | Owner |

AI hanya merangkum angka yang sudah dihitung logika, tidak mengubah angka. Fitur ini butuh internet dan ada biaya per pemakaian, jadi dikerjakan paling akhir bila memang diinginkan.

## Teknologi dan tampilan

Satu kode Flutter (Dart) untuk HP Android, dengan Supabase sebagai backend.

| Bagian | Pilihan |
|:----------------------|:------------------------------------------------|
| Aplikasi | Flutter, utamanya HP Android; versi web untuk owner di laptop opsional |
| Backend | Supabase project terpisah (`laundry-jemur`): PostgreSQL, Auth, Storage, Row Level Security |
| Kirim WA | `url_launcher` membuka tautan `wa.me` dengan pesan terisi |
| Grafik omzet dan jenis pesanan | `fl_chart` (`BarChart`, `PieChart`) |
| Ekspor laporan | `pdf` + `printing` untuk PDF, `excel` untuk Excel, share sheet untuk kirim ke WhatsApp atau Drive |
| Foto nota pengeluaran | Supabase Storage (bucket privat), dikompres di HP sekitar 150 KB |
| Notifikasi ke owner (opsional) | Firebase Cloud Messaging |
| Ringkasan AI (opsional) | Gemini API lewat Supabase Edge Function; kunci API hanya di server |
| Kode sumber | Repo GitHub `selaluar/Laundry` |

Bagian opsional di atas (notifikasi, ringkasan AI) diatur lewat Google Cloud Console / Firebase. Google Maps belum dibutuhkan karena tidak ada layanan antar-jemput.

State management belum dipilih (Provider, Riverpod, atau BLoC).

## Susunan menu

Di HP, menu bawah berbeda per peran, dan menu yang tidak boleh dibuka seseorang tidak ditampilkan.

- **Kasir:** Beranda, Cucian, + Nota baru (tombol tengah), Pengeluaran, Akun.
- **Owner:** Beranda, Laporan, Cucian, Harga, Menu. Halaman Menu berisi Pelanggan, Pengeluaran, Pengaturan toko, Akun kasir, Riwayat aktivitas, dan Akun.

## Pedoman desain

- Tombol **+ Nota baru** selalu terlihat dan bisa dicapai jempol; membuat satu nota maksimal sekitar 30 detik untuk pelanggan lama.
- Status cucian memakai warna tetap: biru = Dicuci, hijau = Selesai, abu-abu = Diambil. Merah hanya untuk lewat target atau belum bayar.
- Angka uang selalu ditulis lengkap dengan format Rp dan titik ribuan.
- Isian jumlah memakai keyboard angka, dengan desimal untuk kg (mis. 3,5 kg).
- Huruf cukup besar untuk dibaca di meja kasir; tema terang sebagai bawaan.

## Keamanan dan privasi data

- Nomor WA dan nama pelanggan hanya bisa dibaca owner dan kasir yang login; pengunjung tanpa login tidak bisa membaca apa pun (sudah diatur di skema).
- Kasir yang berhenti cukup dinonaktifkan oleh owner; isian lamanya tetap ada.
- Kunci API (Gemini, FCM) tidak disimpan di aplikasi, hanya di server Supabase.
- Backup: ekspor data bulanan ke Excel oleh owner sebagai cadangan di luar Supabase.

## Tahapan pengerjaan

Urutan ini mendahulukan data yang benar sebelum tampilan tambahan. Belum ada tanggal target.

1. Kunci jawaban atas hal yang belum diputuskan.
2. Perbarui skema Supabase: tabel `profil` dan peran, Row Level Security per peran, kolom tambahan di `transaksi`, kelompok dan daftar harga baru di `layanan`, tabel pengeluaran, riwayat harga, log aktivitas, pengaturan toko. **(Selesai 24 Nov 2026.)**
3. Bangun login, beranda kasir, nota baru, daftar cucian, dan detail nota.
4. Tambahkan tombol kirim nota dan kabar selesai ke WhatsApp dengan template pesan.
5. Bangun pengeluaran, lalu beranda owner dan laporan omzet, uang masuk, pengeluaran, dan laba, termasuk fungsi database dan grafik batang serta pie (diuji dulu dengan data contoh).
6. Bangun pengaturan harga dan layanan, pengaturan toko, akun kasir, dan riwayat aktivitas.
7. Tambahkan ekspor PDF/Excel dan pemeriksaan otomatis.
8. Uji coba di toko: kasir membuat 3 nota, mengirim nota ke WA, mengubah status sampai diambil; owner mengubah satu harga dan membaca laporan. Catat di mana mereka bingung, lalu perbaiki.
9. Opsional: notifikasi ke owner, ringkasan AI, pengiriman WA otomatis.

## Hal yang belum diputuskan

1. **Laporan untuk kasir.** Apakah kasir boleh melihat total uang masuk hari ini (untuk mencocokkan uang di laci), atau hanya jumlah nota tanpa nominal?
2. **Metode bayar.** Apakah pembayaran perlu dibedakan tunai, QRIS, dan transfer di laporan? Ini penting bila owner ingin mencocokkan uang di laci dengan saldo rekening.
3. **Bayar sebagian (DP).** Apakah pelanggan boleh membayar sebagian di depan? Kalau ya, status bayar perlu tiga pilihan dan pembayaran dicatat terpisah.
4. **Pencatatan saat ini.** Toko sekarang mencatat dengan apa (buku, Excel, aplikasi lain)? Kalau ada data lama, perlu impor atau tidak?
5. **Jumlah kasir.** Berapa orang kasir, dan apakah mereka bergantian dalam satu HP atau masing-masing punya HP?
6. **Harga layanan lain dan aturan harga.** Harga sprei, bed cover, sepatu, dan layanan lain masih usulan. Apakah ada biaya minimum (mis. minimal 3 kg) atau diskon/member?
7. **Cetak nota kertas.** Apakah tetap butuh nota kertas dengan printer thermal Bluetooth, atau cukup nota WhatsApp?
8. **Pengingat ambil.** Setelah berapa hari cucian yang belum diambil diingatkan, dan apakah ada kebijakan cucian yang tidak diambil terlalu lama?
9. **Laptop.** Apakah owner perlu versi web di laptop, atau cukup HP?
10. **Jenis pesanan di pie.** Apakah lima jenis pesanan (Cuci setrika Reguler, Cuci setrika Express, Kiloan lain, Perlengkapan rumah, Barang khusus) sudah sesuai, atau ada layanan yang ingin dipisah sendiri?
11. **Nama project.** Supabase dan repo memakai nama "Laundry Jemur", sementara logo memakai "Laundry Isih Express". Apakah nama toko di aplikasi dan nota adalah Laundry Isih Express?
