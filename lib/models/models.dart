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

  /// Berat & luas bisa setengah (0,5); yang lain dihitung per buah.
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
  const Pelanggan({required this.id, required this.nama, this.noWa});

  final String id;
  final String nama;
  final String? noWa;

  factory Pelanggan.fromMap(Map<String, dynamic> m) => Pelanggan(
        id: m['id'] as String,
        nama: m['nama'] as String,
        noWa: m['no_wa'] as String?,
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
      );
}

class Ringkasan {
  const Ringkasan({required this.notaMasuk, required this.siapDiambil, required this.uangMasuk});

  final int notaMasuk;
  final int siapDiambil;
  final int uangMasuk;

  factory Ringkasan.fromMap(Map<String, dynamic> m) => Ringkasan(
        notaMasuk: (m['nota_masuk'] as num).toInt(),
        siapDiambil: (m['siap_diambil'] as num).toInt(),
        uangMasuk: (m['uang_masuk'] as num).toInt(),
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
