/// Model data yang cocok dengan tabel & view di Supabase.
library;

enum StatusCucian {
  dicuci('Dicuci'),
  selesai('Selesai'),
  diambil('Diambil');

  const StatusCucian(this.label);
  final String label;

  static StatusCucian dari(String nilai) =>
      StatusCucian.values.firstWhere((s) => s.name == nilai, orElse: () => StatusCucian.dicuci);
}

class Layanan {
  const Layanan({
    required this.id,
    required this.kode,
    required this.nama,
    required this.harga,
    required this.satuan,
    this.aktif = true,
    this.urutan = 0,
    this.kelompok,
    this.bolehExpress = false,
  });

  final int id;
  final String kode;
  final String nama;
  final int harga;
  final String satuan; // 'kg', 'pcs', 'pasang', atau 'm2'
  final bool aktif;
  final int urutan;

  /// 'kiloan', 'rumah', atau 'barang' (lihat [pilihanKelompok]). Bisa kosong.
  final String? kelompok;

  /// Satuan yang bisa dipilih pemilik saat membuat layanan.
  static const pilihanSatuan = ['kg', 'pcs', 'pasang', 'm2'];

  /// Kelompok layanan untuk formulir dan laporan.
  static const pilihanKelompok = <String, String>{
    'kiloan': 'Kiloan',
    'rumah': 'Perlengkapan rumah',
    'barang': 'Barang khusus',
  };

  String get namaKelompok => pilihanKelompok[kelompok] ?? 'Layanan lain';

  /// true = pilihan Express (biaya tambah per satuan) muncul saat transaksi.
  final bool bolehExpress;

  /// Berat & luas boleh desimal (mis. 4,85 kg); yang lain dihitung per buah.
  bool get bolehPecahan => satuan == 'kg' || satuan == 'm2';

  factory Layanan.fromMap(Map<String, dynamic> m) => Layanan(
        id: (m['id'] as num).toInt(),
        kode: m['kode'] as String,
        nama: m['nama'] as String,
        harga: (m['harga'] as num).toInt(),
        satuan: m['satuan'] as String,
        aktif: (m['aktif'] as bool?) ?? true,
        urutan: (m['urutan'] as num?)?.toInt() ?? 0,
        kelompok: m['kelompok'] as String?,
        bolehExpress: (m['boleh_express'] as bool?) ?? false,
      );
}

class Durasi {
  const Durasi({
    required this.id,
    required this.kode,
    required this.nama,
    required this.jam,
    required this.biayaTambah,
    this.aktif = true,
    this.urutan = 0,
  });

  final int id;
  final String kode;
  final String nama;
  final int jam;
  final int biayaTambah;
  final bool aktif;
  final int urutan;

  /// 48 -> "2 hari", 6 -> "6 jam"
  String get lama => jam % 24 == 0 ? '${jam ~/ 24} hari' : '$jam jam';

  factory Durasi.fromMap(Map<String, dynamic> m) => Durasi(
        id: (m['id'] as num).toInt(),
        kode: m['kode'] as String,
        nama: m['nama'] as String,
        jam: (m['jam'] as num).toInt(),
        biayaTambah: (m['biaya_tambah'] as num).toInt(),
        aktif: (m['aktif'] as bool?) ?? true,
        urutan: (m['urutan'] as num?)?.toInt() ?? 0,
      );
}

class Pelanggan {
  const Pelanggan({
    required this.id,
    required this.nama,
    this.noWa,
    this.aktif = true,
    this.jumlahNota = 0,
    this.totalBelanja = 0,
    this.terakhirAt,
  });

  final String id;
  final String nama;
  final String? noWa;

  /// false = diarsipkan (tidak tampil di daftar & saran nama).
  final bool aktif;

  /// Diisi kalau dibaca dari view v_pelanggan.
  final int jumlahNota;
  final int totalBelanja;
  final DateTime? terakhirAt;

  factory Pelanggan.fromMap(Map<String, dynamic> m) => Pelanggan(
        id: m['id'] as String,
        nama: m['nama'] as String,
        noWa: m['no_wa'] as String?,
        aktif: (m['aktif'] as bool?) ?? true,
        jumlahNota: (m['jumlah_nota'] as num?)?.toInt() ?? 0,
        totalBelanja: (m['total_belanja'] as num?)?.toInt() ?? 0,
        terakhirAt: m['terakhir_at'] == null ? null : DateTime.parse(m['terakhir_at'] as String).toLocal(),
      );
}

class Transaksi {
  const Transaksi({
    required this.id,
    required this.noNota,
    required this.nota,
    required this.pelangganId,
    required this.namaPelanggan,
    required this.noWa,
    required this.layananId,
    required this.namaLayanan,
    required this.satuan,
    required this.hargaSatuan,
    required this.durasiId,
    required this.namaDurasi,
    required this.durasiJam,
    required this.biayaTambah,
    required this.jumlah,
    required this.total,
    required this.status,
    required this.lunas,
    required this.catatan,
    required this.masukAt,
    required this.targetSelesaiAt,
    required this.selesaiAt,
    required this.diambilAt,
    this.waKonfirmasiAt,
    this.waSelesaiAt,
    this.metodeBayar,
    this.dibatalkan = false,
    this.alasanBatal,
    this.dibayarAt,
    this.jenisPesanan,
  });

  final String id;
  final int noNota;
  final String nota; // "0127"
  final String pelangganId;
  final String namaPelanggan;
  final String? noWa;
  final int layananId;
  final String namaLayanan;
  final String satuan;
  final int hargaSatuan;
  final int durasiId;
  final String namaDurasi;
  final int durasiJam;
  final int biayaTambah;
  final double jumlah;
  final int total;
  final StatusCucian status;
  final bool lunas;
  final String? catatan;
  final DateTime masukAt;
  final DateTime targetSelesaiAt;
  final DateTime? selesaiAt;
  final DateTime? diambilAt;

  /// Kapan kasir mengirim pesan konfirmasi / pesan selesai lewat WhatsApp.
  final DateTime? waKonfirmasiAt;
  final DateTime? waSelesaiAt;

  /// 'tunai', 'qris', atau 'transfer' (kosong kalau belum bayar).
  final String? metodeBayar;

  /// Nota yang dibatalkan tidak bisa diubah lagi.
  final bool dibatalkan;
  final String? alasanBatal;

  /// Waktu pembayaran (uang masuk dihitung menurut tanggal ini).
  final DateTime? dibayarAt;

  /// Kelompok untuk grafik: "Cuci setrika Reguler", "Kiloan lain", dst.
  final String? jenisPesanan;

  /// "Tunai" / "QRIS" / "Transfer", atau null kalau belum bayar.
  String? get namaMetode => switch (metodeBayar) {
        'tunai' => 'Tunai',
        'qris' => 'QRIS',
        'transfer' => 'Transfer',
        _ => null,
      };

  String get lamaDurasi => durasiJam % 24 == 0 ? '${durasiJam ~/ 24} hari' : '$durasiJam jam';

  bool lewatTarget(DateTime sekarang) =>
      status == StatusCucian.dicuci && sekarang.isAfter(targetSelesaiAt);

  static DateTime? _tgl(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();

  factory Transaksi.fromMap(Map<String, dynamic> m) => Transaksi(
        id: m['id'] as String,
        noNota: (m['no_nota'] as num).toInt(),
        nota: m['nota'] as String,
        pelangganId: m['pelanggan_id'] as String,
        namaPelanggan: m['nama_pelanggan'] as String,
        noWa: m['no_wa'] as String?,
        layananId: (m['layanan_id'] as num).toInt(),
        namaLayanan: m['nama_layanan'] as String,
        satuan: m['satuan'] as String,
        hargaSatuan: (m['harga_satuan'] as num).toInt(),
        durasiId: (m['durasi_id'] as num).toInt(),
        namaDurasi: m['nama_durasi'] as String,
        durasiJam: (m['durasi_jam'] as num).toInt(),
        biayaTambah: (m['biaya_tambah'] as num).toInt(),
        jumlah: (m['jumlah'] as num).toDouble(),
        total: (m['total'] as num).toInt(),
        status: StatusCucian.dari(m['status'] as String),
        lunas: m['lunas'] as bool,
        catatan: m['catatan'] as String?,
        masukAt: _tgl(m['masuk_at'])!,
        targetSelesaiAt: _tgl(m['target_selesai_at'])!,
        selesaiAt: _tgl(m['selesai_at']),
        diambilAt: _tgl(m['diambil_at']),
        waKonfirmasiAt: _tgl(m['wa_konfirmasi_at']),
        waSelesaiAt: _tgl(m['wa_selesai_at']),
        metodeBayar: m['metode_bayar'] as String?,
        dibatalkan: (m['dibatalkan'] as bool?) ?? false,
        alasanBatal: m['alasan_batal'] as String?,
        dibayarAt: _tgl(m['dibayar_at']),
        jenisPesanan: m['jenis_pesanan'] as String?,
      );
}

/// Ringkasan Beranda dari fungsi database ringkasan_hari_ini().
class Ringkasan {
  const Ringkasan({
    required this.notaMasuk,
    required this.siapDiambil,
    required this.uangMasuk,
    this.lewatTarget = 0,
    this.diambilBelumBayar = 0,
  });

  final int notaMasuk;
  final int siapDiambil;
  final int uangMasuk;
  final int lewatTarget;
  final int diambilBelumBayar;

  factory Ringkasan.fromMap(Map<String, dynamic> m) => Ringkasan(
        notaMasuk: (m['nota_masuk'] as num).toInt(),
        siapDiambil: (m['siap_diambil'] as num).toInt(),
        uangMasuk: (m['uang_masuk'] as num).toInt(),
        lewatTarget: (m['lewat_target'] as num?)?.toInt() ?? 0,
        diambilBelumBayar: (m['diambil_belum_bayar'] as num?)?.toInt() ?? 0,
      );
}

/// Kategori pengeluaran (Bahan cuci, Listrik, ...).
class KategoriPengeluaran {
  const KategoriPengeluaran({required this.id, required this.nama, required this.termasukBiaya});

  final int id;
  final String nama;

  /// false: uang keluar laci tetapi tidak mengurangi laba (ambil pribadi, setor bank).
  final bool termasukBiaya;

  factory KategoriPengeluaran.fromMap(Map<String, dynamic> m) => KategoriPengeluaran(
        id: (m['id'] as num).toInt(),
        nama: m['nama'] as String,
        termasukBiaya: (m['termasuk_biaya'] as bool?) ?? true,
      );
}

/// Satu catatan pengeluaran (dari view v_pengeluaran).
class Pengeluaran {
  const Pengeluaran({
    required this.id,
    required this.tanggalAt,
    required this.kategoriId,
    required this.kategori,
    required this.termasukBiaya,
    required this.nominal,
    this.keterangan,
    this.diisiOleh,
    this.diisiTerlambat = false,
  });

  final String id;
  final DateTime tanggalAt;
  final int kategoriId;
  final String kategori;
  final bool termasukBiaya;
  final int nominal;
  final String? keterangan;
  final String? diisiOleh;
  final bool diisiTerlambat;

  factory Pengeluaran.fromMap(Map<String, dynamic> m) => Pengeluaran(
        id: m['id'] as String,
        tanggalAt: DateTime.parse(m['tanggal_at'] as String).toLocal(),
        kategoriId: (m['kategori_id'] as num).toInt(),
        kategori: m['kategori'] as String,
        termasukBiaya: (m['termasuk_biaya'] as bool?) ?? true,
        nominal: (m['nominal'] as num).toInt(),
        keterangan: m['keterangan'] as String?,
        diisiOleh: m['diisi_oleh'] as String?,
        diisiTerlambat: (m['diisi_terlambat'] as bool?) ?? false,
      );
}

/// Ringkasan keuangan satu periode (hanya pemilik).
class Keuangan {
  const Keuangan({
    required this.omzet,
    required this.jumlahNota,
    required this.uangMasuk,
    required this.pengeluaran,
    required this.uangKeluarLain,
    required this.laba,
    required this.piutang,
    required this.notaBelumBayar,
  });

  final int omzet;
  final int jumlahNota;
  final int uangMasuk;
  final int pengeluaran;
  final int uangKeluarLain;
  final int laba;
  final int piutang;
  final int notaBelumBayar;

  static const kosong = Keuangan(
      omzet: 0, jumlahNota: 0, uangMasuk: 0, pengeluaran: 0, uangKeluarLain: 0, laba: 0, piutang: 0, notaBelumBayar: 0);

  static int _i(dynamic v) => (v as num?)?.toInt() ?? 0;

  factory Keuangan.fromMap(Map<String, dynamic> m) => Keuangan(
        omzet: _i(m['omzet']),
        jumlahNota: _i(m['jumlah_nota']),
        uangMasuk: _i(m['uang_masuk']),
        pengeluaran: _i(m['pengeluaran']),
        uangKeluarLain: _i(m['uang_keluar_lain']),
        laba: _i(m['laba']),
        piutang: _i(m['piutang']),
        notaBelumBayar: _i(m['nota_belum_bayar']),
      );
}

/// Satu batang grafik pendapatan per bulan.
class BulanOmzet {
  const BulanOmzet({required this.bulan, required this.omzet, required this.jumlahPesanan, required this.berjalan});

  final DateTime bulan;
  final int omzet;
  final int jumlahPesanan;

  /// true untuk bulan yang sedang berjalan (belum lengkap).
  final bool berjalan;

  factory BulanOmzet.fromMap(Map<String, dynamic> m) => BulanOmzet(
        bulan: DateTime.parse(m['bulan'] as String),
        omzet: (m['omzet'] as num).toInt(),
        jumlahPesanan: (m['jumlah_pesanan'] as num).toInt(),
        berjalan: (m['berjalan'] as bool?) ?? false,
      );
}

/// Satu irisan grafik jenis pesanan.
class JenisPesanan {
  const JenisPesanan({
    required this.jenis,
    required this.urutan,
    required this.jumlahNota,
    required this.omzet,
    required this.persenNota,
  });

  final String jenis;

  /// Indeks warna tetap (1–5), supaya warna tiap jenis sama di semua bulan.
  final int urutan;
  final int jumlahNota;
  final int omzet;
  final double persenNota;

  factory JenisPesanan.fromMap(Map<String, dynamic> m) => JenisPesanan(
        jenis: m['jenis'] as String,
        urutan: (m['urutan'] as num).toInt(),
        jumlahNota: (m['jumlah_nota'] as num).toInt(),
        omzet: (m['omzet'] as num).toInt(),
        persenNota: (m['persen_nota'] as num).toDouble(),
      );
}

/// Profil toko dan template WhatsApp (satu baris).
class PengaturanToko {
  const PengaturanToko({
    required this.namaToko,
    this.alamat,
    this.noWa,
    required this.jamBuka,
    required this.templateNota,
  });

  final String namaToko;
  final String? alamat;
  final String? noWa;
  final String jamBuka;
  final String templateNota;

  factory PengaturanToko.fromMap(Map<String, dynamic> m) => PengaturanToko(
        namaToko: (m['nama_toko'] as String?) ?? 'Laundry Isih Express',
        alamat: m['alamat'] as String?,
        noWa: m['no_wa'] as String?,
        jamBuka: (m['jam_buka'] as String?) ?? '08.00–20.00',
        templateNota: (m['template_nota'] as String?) ?? '',
      );
}

/// Akun pemakai aplikasi (pemilik atau kasir).
class Staf {
  const Staf({
    required this.userId,
    required this.nama,
    required this.email,
    required this.peran,
    required this.aktif,
  });

  final String userId;
  final String nama;
  final String? email;
  final String peran; // 'pemilik' atau 'kasir'
  final bool aktif;

  bool get pemilik => peran == 'pemilik';

  factory Staf.fromMap(Map<String, dynamic> m) => Staf(
        userId: m['user_id'] as String,
        nama: (m['nama'] as String?) ?? '',
        email: m['email'] as String?,
        peran: m['peran'] as String,
        aktif: m['aktif'] as bool,
      );
}
