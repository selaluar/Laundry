import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models/models.dart';

/// Semua komunikasi aplikasi dengan database Supabase ada di sini.
/// Layar-layar cukup memanggil fungsi di kelas ini.
class LaundryRepository {
  LaundryRepository([SupabaseClient? client]) : _db = client ?? Supabase.instance.client;

  final SupabaseClient _db;

  // ---------- Master data ----------

  /// [semua] = true juga mengambil yang dinonaktifkan (untuk halaman kelola).
  Future<List<Layanan>> daftarLayanan({bool semua = false}) async {
    var q = _db.from('layanan').select();
    if (!semua) q = q.eq('aktif', true);
    final rows = await q.order('urutan').order('id');
    return rows.map(Layanan.fromMap).toList();
  }

  Future<List<Durasi>> daftarDurasi({bool semua = false}) async {
    var q = _db.from('durasi').select();
    if (!semua) q = q.eq('aktif', true);
    final rows = await q.order('urutan').order('id');
    return rows.map(Durasi.fromMap).toList();
  }

  /// Tambah layanan baru (id null) atau ubah layanan. Hanya pemilik yang diizinkan database.
  Future<void> simpanLayanan({
    int? id,
    required String nama,
    required int harga,
    required String satuan,
    required bool aktif,
    String? kelompok,
    bool? bolehExpress,
    int? urutan,
  }) async {
    final data = <String, dynamic>{'nama': nama, 'harga': harga, 'satuan': satuan, 'aktif': aktif};
    if (bolehExpress != null) data['boleh_express'] = bolehExpress;
    if (kelompok != null) data['kelompok'] = kelompok;
    if (urutan != null) data['urutan'] = urutan;
    if (id == null) {
      await _db.from('layanan').insert(data);
    } else {
      await _db.from('layanan').update(data).eq('id', id);
    }
  }

  /// Tambah atau ubah lama pengerjaan (misal Reguler 2 hari).
  Future<void> simpanDurasi({
    int? id,
    required String nama,
    required int jam,
    required int biayaTambah,
    required bool aktif,
    int? urutan,
  }) async {
    final data = <String, dynamic>{'nama': nama, 'jam': jam, 'biaya_tambah': biayaTambah, 'aktif': aktif};
    if (urutan != null) data['urutan'] = urutan;
    if (id == null) {
      await _db.from('durasi').insert(data);
    } else {
      await _db.from('durasi').update(data).eq('id', id);
    }
  }

  /// Pelanggan aktif untuk saran nama di formulir nota.
  Future<List<Pelanggan>> daftarPelanggan() async {
    final rows = await _db.from('pelanggan').select('id, nama, no_wa, aktif').eq('aktif', true).order('nama');
    return rows.map(Pelanggan.fromMap).toList();
  }

  /// Pelanggan beserta jumlah nota & total belanja (halaman Pelanggan).
  Future<List<Pelanggan>> daftarPelangganLengkap({bool arsip = false, String cari = ''}) async {
    var q = _db.from('v_pelanggan').select().eq('aktif', !arsip);
    final kata = cari.replaceAll(RegExp(r'[,()*%\\]'), ' ').trim();
    if (kata.isNotEmpty) {
      final angka = kata.replaceAll(RegExp(r'\D'), '');
      q = q.or([
        'nama.ilike.*$kata*',
        if (angka.isNotEmpty) 'no_wa_angka.ilike.*$angka*',
      ].join(','));
    }
    final rows = await q.order('terakhir_at', ascending: false, nullsFirst: false).order('nama').limit(500);
    return rows.map(Pelanggan.fromMap).toList();
  }

  /// Tambah pelanggan baru (id null) atau ubah nama & nomor WA.
  Future<void> simpanPelanggan({String? id, required String nama, String? noWa}) async {
    final data = <String, dynamic>{'nama': nama.trim(), 'no_wa': (noWa ?? '').trim().isEmpty ? null : noWa!.trim()};
    if (id == null) {
      await _db.from('pelanggan').insert(data);
    } else {
      await _db.from('pelanggan').update(data).eq('id', id);
    }
  }

  /// Arsipkan (aktif = false) atau pulihkan pelanggan. Nota lama tetap ada.
  Future<void> aturAktifPelanggan(String id, bool aktif) async {
    await _db.from('pelanggan').update({'aktif': aktif}).eq('id', id);
  }

  /// Nota milik satu pelanggan, terbaru dulu.
  Future<List<Transaksi>> transaksiPelanggan(String pelangganId) async {
    final rows = await _db
        .from('v_transaksi')
        .select()
        .eq('pelanggan_id', pelangganId)
        .eq('dibatalkan', false)
        .order('no_nota', ascending: false)
        .limit(100);
    return rows.map(Transaksi.fromMap).toList();
  }

  // ---------- Transaksi: baca ----------

  /// filter: 'semua' | 'dicuci' | 'selesai' | 'diambil' | 'belum'
  Future<List<Transaksi>> daftarTransaksi({
    String filter = 'semua',
    String cari = '',
    int batas = 200,
  }) async {
    // nota yang dibatalkan tidak tampil di daftar (tetap tercatat di riwayat aktivitas)
    var query = _db.from('v_transaksi').select().eq('dibatalkan', false);

    switch (filter) {
      case 'dicuci':
      case 'selesai':
      case 'diambil':
        query = query.eq('status', filter);
      case 'belum':
        query = query.eq('lunas', false);
    }

    // buang karakter yang punya arti khusus di filter PostgREST
    final kata = cari.replaceAll(RegExp(r'[,()*%\\]'), ' ').trim();
    if (kata.isNotEmpty) {
      final angka = kata.replaceAll(RegExp(r'\D'), '');
      final syarat = <String>[
        'nama_pelanggan.ilike.*$kata*',
        'nota.ilike.*$kata*',
        if (angka.isNotEmpty) 'no_wa_angka.ilike.*$angka*',
      ];
      query = query.or(syarat.join(','));
    }

    final rows = await query.order('no_nota', ascending: false).limit(batas);
    return rows.map(Transaksi.fromMap).toList();
  }

  Future<Transaksi?> ambilTransaksi(String id) async {
    final row = await _db.from('v_transaksi').select().eq('id', id).maybeSingle();
    return row == null ? null : Transaksi.fromMap(row);
  }

  Future<Ringkasan> ringkasanHariIni() async {
    final rows = await _db.rpc('ringkasan_hari_ini', params: {'p_zona': AppConfig.zonaWaktu});
    final list = (rows as List).cast<Map<String, dynamic>>();
    return list.isEmpty
        ? const Ringkasan(notaMasuk: 0, siapDiambil: 0, uangMasuk: 0)
        : Ringkasan.fromMap(list.first);
  }

  // ---------- Transaksi: tambah / edit ----------

  /// Membuat transaksi baru (id null) atau mengedit transaksi (id diisi).
  /// Pelanggan otomatis dibuat atau dipakai ulang berdasarkan nomor WA.
  Future<Transaksi> simpanTransaksi({
    String? id,
    required String nama,
    required String noWa,
    required int layananId,
    required int durasiId,
    required double jumlah,
    required bool lunas,
    String? catatan,
    String? metodeBayar, // 'tunai' | 'qris' | 'transfer'; kosong = tunai bila lunas
  }) async {
    final hasil = await _db.rpc('simpan_transaksi', params: {
      'p_nama': nama,
      'p_no_wa': noWa,
      'p_layanan_id': layananId,
      'p_durasi_id': durasiId,
      'p_jumlah': jumlah,
      'p_lunas': lunas,
      'p_catatan': catatan,
      'p_id': id,
      if (metodeBayar != null) 'p_metode_bayar': metodeBayar,
    });
    return Transaksi.fromMap(Map<String, dynamic>.from(hasil as Map));
  }

  // ---------- Transaksi: ubah status / lunas / batal ----------

  /// Waktu selesai & diambil dicatat otomatis oleh database.
  Future<void> ubahStatus(String id, StatusCucian status) async {
    await _db.from('transaksi').update({'status': status.name}).eq('id', id);
  }

  /// Catat bahwa pesan WhatsApp sudah dikirim. [jenis]: 'konfirmasi' atau 'selesai'.
  Future<void> catatWhatsApp(String id, String jenis) async {
    await _db.rpc('tandai_wa', params: {'p_id': id, 'p_jenis': jenis == 'selesai' ? 'selesai' : 'nota'});
  }

  Future<void> tandaiLunas(String id, {String metode = 'tunai'}) => aturLunas(id, true, metode: metode);

  /// Ubah status bayar (dipakai juga untuk tombol "Urungkan").
  /// [metode]: 'tunai' | 'qris' | 'transfer' (dipakai saat lunas).
  Future<void> aturLunas(String id, bool lunas, {String? metode}) async {
    final data = <String, dynamic>{'lunas': lunas};
    if (lunas && metode != null) data['metode_bayar'] = metode;
    await _db.from('transaksi').update(data).eq('id', id);
  }

  /// Total nota yang belum dibayar (semua tanggal) dan jumlah notanya.
  Future<({int total, int jumlah})> belumLunas() async {
    final rows = await _db
        .from('v_transaksi')
        .select('total')
        .eq('lunas', false)
        .eq('dibatalkan', false)
        .limit(2000);
    var total = 0;
    for (final r in rows) {
      total += (r['total'] as num).toInt();
    }
    return (total: total, jumlah: rows.length);
  }

  /// Nota yang dibayar pada rentang tanggal (sumber angka pendapatan).
  Future<List<Transaksi>> pembayaran(DateTime dari, DateTime sampai, {int batas = 50}) async {
    final rows = await _db
        .from('v_transaksi')
        .select()
        .eq('dibatalkan', false)
        .gte('dibayar_at', _awalHari(dari).toUtc().toIso8601String())
        .lt('dibayar_at', _awalHari(sampai).add(const Duration(days: 1)).toUtc().toIso8601String())
        .order('dibayar_at', ascending: false)
        .limit(batas);
    return rows.map(Transaksi.fromMap).toList();
  }

  // ---------- Pengeluaran ----------

  Future<List<KategoriPengeluaran>> kategoriPengeluaran() async {
    final rows = await _db.from('kategori_pengeluaran').select().eq('aktif', true).order('urutan').order('id');
    return rows.map(KategoriPengeluaran.fromMap).toList();
  }

  /// Pengeluaran pada rentang tanggal. Kasir hanya melihat isiannya sendiri (diatur database).
  Future<List<Pengeluaran>> daftarPengeluaran(DateTime dari, DateTime sampai, {int batas = 300}) async {
    final rows = await _db
        .from('v_pengeluaran')
        .select()
        .eq('dibatalkan', false)
        .gte('tanggal_at', _awalHari(dari).toUtc().toIso8601String())
        .lt('tanggal_at', _awalHari(sampai).add(const Duration(days: 1)).toUtc().toIso8601String())
        .order('tanggal_at', ascending: false)
        .limit(batas);
    return rows.map(Pengeluaran.fromMap).toList();
  }

  /// Catat pengeluaran. [tanggal] boleh kemarin (ditandai "diisi terlambat").
  Future<void> tambahPengeluaran({
    required int kategoriId,
    required int nominal,
    required DateTime tanggal,
    String? keterangan,
  }) async {
    await _db.from('pengeluaran').insert({
      'kategori_id': kategoriId,
      'nominal': nominal,
      'tanggal_at': tanggal.toUtc().toIso8601String(),
      'keterangan': (keterangan ?? '').trim().isEmpty ? null : keterangan!.trim(),
    });
  }

  Future<void> batalkanPengeluaran(String id, String alasan) async {
    await _db.rpc('batalkan_pengeluaran', params: {'p_id': id, 'p_alasan': alasan});
  }

  // ---------- Laporan (hanya pemilik) ----------

  static String _tgl(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime _awalHari(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<Keuangan> ringkasanKeuangan(DateTime dari, DateTime sampai) async {
    final rows = await _db.rpc('ringkasan_keuangan', params: {'p_dari': _tgl(dari), 'p_sampai': _tgl(sampai)});
    final list = (rows as List).cast<Map<String, dynamic>>();
    return list.isEmpty ? Keuangan.kosong : Keuangan.fromMap(list.first);
  }

  Future<List<BulanOmzet>> omzetBulanan(DateTime dari, DateTime sampai) async {
    final rows = await _db.rpc('omzet_bulanan', params: {'p_dari': _tgl(dari), 'p_sampai': _tgl(sampai)});
    return (rows as List).cast<Map<String, dynamic>>().map(BulanOmzet.fromMap).toList();
  }

  Future<List<JenisPesanan>> pesananPerJenis(DateTime bulan) async {
    final rows = await _db.rpc('pesanan_per_jenis', params: {'p_bulan': _tgl(bulan)});
    return (rows as List).cast<Map<String, dynamic>>().map(JenisPesanan.fromMap).toList();
  }

  // ---------- Pengaturan toko ----------

  Future<PengaturanToko?> pengaturanToko() async {
    final row = await _db.from('pengaturan_toko').select().eq('id', 1).maybeSingle();
    return row == null ? null : PengaturanToko.fromMap(row);
  }

  /// Hanya pemilik yang diizinkan database.
  Future<void> simpanProfilToko({String? namaToko, String? alamat, String? noWa, String? jamBuka}) async {
    await _db.from('pengaturan_toko').update({
      if ((namaToko ?? '').trim().isNotEmpty) 'nama_toko': namaToko!.trim(),
      'alamat': (alamat ?? '').trim().isEmpty ? null : alamat!.trim(),
      'no_wa': (noWa ?? '').trim().isEmpty ? null : noWa!.trim(),
      if ((jamBuka ?? '').trim().isNotEmpty) 'jam_buka': jamBuka!.trim(),
    }).eq('id', 1);
  }

  Future<void> keluar() => _db.auth.signOut();

  /// Nota tidak bisa dihapus; nota yang salah dibatalkan dengan alasan.
  /// Nomor nota tidak dipakai ulang dan pembatalan tercatat di riwayat aktivitas.
  Future<void> batalkanTransaksi(String id, String alasan) async {
    await _db.rpc('batalkan_transaksi', params: {'p_id': id, 'p_alasan': alasan});
  }

  // ---------- Akun & staf ----------

  /// Mendaftarkan akun baru. Orang pertama menjadi pemilik; berikutnya
  /// menunggu persetujuan pemilik. Mengembalikan true kalau langsung masuk,
  /// false kalau harus konfirmasi email dulu.
  Future<bool> daftar({required String nama, required String email, required String sandi}) async {
    final res = await _db.auth.signUp(
      email: email,
      password: sandi,
      data: {'nama': nama},
    );
    return res.session != null;
  }

  /// Status akun yang sedang login (null kalau datanya belum ada).
  Future<Staf?> stafSaya() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await _db.from('staf').select().eq('user_id', uid).maybeSingle();
    return row == null ? null : Staf.fromMap(row);
  }

  /// Daftar semua staf (hanya bisa dibaca pemilik).
  Future<List<Staf>> daftarStaf() async {
    final rows = await _db.from('staf').select().order('created_at');
    return rows.map(Staf.fromMap).toList();
  }

  Future<void> aturAktifStaf(String userId, bool aktif) async {
    await _db.from('staf').update({'aktif': aktif}).eq('user_id', userId);
  }

  /// Pemilik membuat akun kasir baru (langsung aktif) lewat Edge Function.
  /// Melempar [Exception] berisi pesan yang siap ditampilkan kalau gagal.
  Future<void> buatStaf({required String nama, required String email, required String sandi}) async {
    try {
      await _db.functions.invoke('buat-staf', body: {'nama': nama, 'email': email, 'sandi': sandi});
    } on FunctionException catch (e) {
      final d = e.details;
      final pesan = d is Map && d['error'] != null ? d['error'].toString() : 'Gagal membuat akun staf.';
      throw Exception(pesan);
    }
  }

  /// Mengganti kata sandi akun yang sedang login.
  Future<void> gantiSandi(String sandiBaru) async {
    await _db.auth.updateUser(UserAttributes(password: sandiBaru));
  }

  /// Akun yang sudah pernah mencatat pengeluaran tidak bisa dihapus, cukup dinonaktifkan.
  Future<void> hapusStaf(String userId) async {
    await _db.from('staf').delete().eq('user_id', userId);
  }

  // ---------- Realtime ----------

  /// Memanggil [onBerubah] setiap ada transaksi ditambah, diubah, atau dihapus
  /// (misalnya oleh kasir lain). Panggil `removeChannel` saat tidak dipakai.
  RealtimeChannel pantauTransaksi(void Function() onBerubah) {
    return _db
        .channel('transaksi-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'transaksi',
          callback: (_) => onBerubah(),
        )
        .subscribe();
  }

  Future<void> berhentiPantau(RealtimeChannel channel) => _db.removeChannel(channel);
}
