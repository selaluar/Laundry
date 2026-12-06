import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/nota_tile.dart';
import 'detail_screen.dart';

/// Dashboard (prototipe A): pesanan hari ini, uang hari ini, tombol cepat,
/// pesanan yang perlu perhatian, dan transaksi terbaru.
class BerandaScreen extends StatefulWidget {
  const BerandaScreen({
    super.key,
    required this.staf,
    required this.onTransaksiBaru,
    required this.onLihatPesanan,
    required this.onPengeluaran,
    required this.onPengaturan,
    this.onRiwayat,
  });

  final Staf staf;
  final Future<void> Function() onTransaksiBaru;

  /// Pindah ke daftar Pesanan dengan saringan ('semua', 'dicuci', 'selesai', 'belum').
  final void Function(String filter) onLihatPesanan;
  final VoidCallback onPengeluaran;
  final VoidCallback onPengaturan;

  /// Hanya untuk pemilik: buka halaman Riwayat (pendapatan & jenis pesanan).
  final VoidCallback? onRiwayat;

  @override
  State<BerandaScreen> createState() => _BerandaScreenState();
}

class _BerandaScreenState extends State<BerandaScreen> {
  final _repo = LaundryRepository();
  RealtimeChannel? _channel;
  Timer? _detak;

  Ringkasan? _ringkasan;
  List<Transaksi> _dicuci = [];
  List<Transaksi> _siap = [];
  List<Transaksi> _terbaru = [];
  int _belumLunasTotal = 0;
  int _belumLunasJumlah = 0;
  int _keluarHariIni = 0;
  String? _galat;
  bool _memuat = true;

  @override
  void initState() {
    super.initState();
    _muat();
    _channel = _repo.pantauTransaksi(_muat);
    // perbarui teks "lewat target" setiap menit
    _detak = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _detak?.cancel();
    if (_channel != null) unawaited(_repo.berhentiPantau(_channel!));
    super.dispose();
  }

  Future<void> _muat() async {
    final hariIni = DateTime.now();
    try {
      final hasil = await Future.wait<Object>([
        _repo.ringkasanHariIni(),
        _repo.daftarTransaksi(filter: 'dicuci', batas: 100),
        _repo.daftarTransaksi(filter: 'selesai', batas: 100),
        _repo.daftarTransaksi(batas: 4),
        _repo.belumLunas(),
        _repo.daftarPengeluaran(hariIni, hariIni),
      ]);
      if (!mounted) return;
      final dicuci = List<Transaksi>.of(hasil[1] as List<Transaksi>)
        ..sort((a, b) => a.targetSelesaiAt.compareTo(b.targetSelesaiAt));
      final belum = hasil[4] as ({int total, int jumlah});
      final keluar = (hasil[5] as List<Pengeluaran>)
          .where((p) => p.termasukBiaya)
          .fold<int>(0, (a, p) => a + p.nominal);
      setState(() {
        _ringkasan = hasil[0] as Ringkasan;
        _dicuci = dicuci;
        _siap = hasil[2] as List<Transaksi>;
        _terbaru = hasil[3] as List<Transaksi>;
        _belumLunasTotal = belum.total;
        _belumLunasJumlah = belum.jumlah;
        _keluarHariIni = keluar;
        _galat = null;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galat = 'Gagal memuat data. Periksa internet, lalu tarik layar ke bawah untuk mencoba lagi.';
        _memuat = false;
      });
    }
  }

  Future<void> _bukaDetail(Transaksi t) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(id: t.id)));
    _muat();
  }

  @override
  Widget build(BuildContext context) {
    final sekarang = DateTime.now();
    final lewat = _dicuci.where((t) => t.lewatTarget(sekarang)).toList();
    final siapBelumBayar = _siap.where((t) => !t.lunas).toList();
    final r = _ringkasan;

    return RefreshIndicator(
      onRefresh: _muat,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Kepala(staf: widget.staf, sekarang: sekarang, onPengaturan: widget.onPengaturan),
          Transform.translate(
            offset: Offset.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_memuat)
                    const _Kotak(
                      child: SizedBox(height: 160, child: Center(child: CircularProgressIndicator())),
                    )
                  else if (_galat != null)
                    _Kotak(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(_galat!, style: const TextStyle(fontSize: 14, color: Warna.merah)),
                          const SizedBox(height: 12),
                          FilledButton(onPressed: _muat, child: const Text('Coba lagi')),
                        ],
                      ),
                    )
                  else ...[
                    _Kotak(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _JudulBagian('Pesanan hari ini'),
                          const SizedBox(height: 12),
                          GridView.count(
                            crossAxisCount: 2,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 1.6,
                            children: [
                              _Ubin(
                                judul: 'Sedang dicuci',
                                ikon: Icons.schedule_rounded,
                                angka: '${_dicuci.length}',
                                ket: lewat.isEmpty ? 'sesuai jadwal' : '${lewat.length} lewat target',
                                ketMerah: lewat.isNotEmpty,
                                latar: Warna.biruMuda,
                                warna: Warna.biruTinta,
                                onTap: () => widget.onLihatPesanan('dicuci'),
                              ),
                              _Ubin(
                                judul: 'Siap diambil',
                                ikon: Icons.check_circle_outline,
                                angka: '${_siap.length}',
                                ket: 'menunggu pelanggan',
                                latar: Warna.hijauMuda,
                                warna: Warna.hijau,
                                onTap: () => widget.onLihatPesanan('selesai'),
                              ),
                              _Ubin(
                                judul: 'Nota masuk',
                                ikon: Icons.assignment_outlined,
                                angka: '${r?.notaMasuk ?? 0}',
                                ket: 'hari ini',
                                latar: Warna.latar,
                                warna: Warna.biruTinta,
                                onTap: () => widget.onLihatPesanan('semua'),
                              ),
                              _Ubin(
                                judul: 'Belum bayar',
                                ikon: Icons.error_outline_rounded,
                                angka: '$_belumLunasJumlah',
                                ket: 'nota · lihat daftarnya',
                                latar: Warna.oranyeMuda,
                                warna: Warna.oranye,
                                onTap: () => widget.onLihatPesanan('belum'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _KartuUang(
                      diterima: r?.uangMasuk ?? 0,
                      keluar: _keluarHariIni,
                      belumLunas: _belumLunasTotal,
                      pemilik: widget.staf.pemilik,
                      onRincian: widget.onRiwayat,
                      onKeluar: widget.onPengeluaran,
                      onBelumLunas: () => widget.onLihatPesanan('belum'),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: widget.onTransaksiBaru,
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Transaksi baru'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: widget.onPengeluaran,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              foregroundColor: Warna.navy,
                              side: const BorderSide(color: Warna.navy, width: 1.5),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            child: const Text('Catat\npengeluaran',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.2)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _KartuPerhatian(
                      lewat: lewat,
                      siapBelumBayar: siapBelumBayar,
                      sekarang: sekarang,
                      onBuka: _bukaDetail,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Expanded(child: _JudulBagian('Transaksi terbaru')),
                        TextButton(
                          onPressed: () => widget.onLihatPesanan('semua'),
                          child: const Text('Lihat semua'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (_terbaru.isEmpty)
                      const _Kotak(
                        child: Text(
                          'Belum ada transaksi. Tekan Transaksi baru untuk membuat nota pertama.',
                          style: TextStyle(fontSize: 14, color: Warna.redup),
                        ),
                      )
                    else
                      for (final t in _terbaru) ...[
                        NotaTile(transaksi: t, sekarang: sekarang, onTap: () => _bukaDetail(t)),
                        const SizedBox(height: 10),
                      ],
                    if (widget.onRiwayat != null) ...[
                      const SizedBox(height: 6),
                      Material(
                        color: Warna.biruMuda,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: widget.onRiwayat,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            child: Row(
                              children: [
                                Icon(Icons.history_rounded, color: Warna.navy),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Pendapatan bulanan & jenis pesanan',
                                          style: TextStyle(
                                              fontSize: 14, fontWeight: FontWeight.w700, color: Warna.navy)),
                                      SizedBox(height: 2),
                                      Text('Lihat di halaman Riwayat',
                                          style: TextStyle(fontSize: 13, color: Warna.biruTinta)),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right_rounded, color: Warna.navy),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Komponen ----------

class _Kepala extends StatelessWidget {
  const _Kepala({required this.staf, required this.sekarang, required this.onPengaturan});

  final Staf staf;
  final DateTime sekarang;
  final VoidCallback onPengaturan;

  @override
  Widget build(BuildContext context) {
    final peran = staf.pemilik ? 'Pemilik' : 'Kasir';
    final nama = staf.nama.trim().isEmpty || staf.nama.trim().toLowerCase() == peran.toLowerCase()
        ? peran
        : '${staf.nama} ($peran)';
    return Container(
      color: Warna.navy,
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 20, 20, 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tanggalPanjang(sekarang), style: const TextStyle(fontSize: 13, color: Warna.teksNavy)),
                const SizedBox(height: 4),
                const Text('Laundry Isih Express',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 4),
                Text('Masuk sebagai $nama', style: const TextStyle(fontSize: 13, color: Warna.teksNavy)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Pengaturan',
            onPressed: onPengaturan,
            style: IconButton.styleFrom(
              backgroundColor: const Color(0x1FFFFFFF),
              foregroundColor: Colors.white,
              fixedSize: const Size(44, 44),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
    );
  }
}

class _Kotak extends StatelessWidget {
  const _Kotak({required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Color(0x140F2C59), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: child,
      );
}

class _JudulBagian extends StatelessWidget {
  const _JudulBagian(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(teks, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );
}

/// Ubin angka di kartu "Pesanan hari ini". Bisa diketuk untuk membuka daftar yang sudah disaring.
class _Ubin extends StatelessWidget {
  const _Ubin({
    required this.judul,
    required this.ikon,
    required this.angka,
    required this.ket,
    required this.latar,
    required this.warna,
    required this.onTap,
    this.ketMerah = false,
  });

  final String judul;
  final IconData ikon;
  final String angka;
  final String ket;
  final Color latar;
  final Color warna;
  final VoidCallback onTap;
  final bool ketMerah;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$judul: $angka, $ket',
      excludeSemantics: true,
      child: Material(
        color: latar,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(ikon, size: 16, color: warna),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(judul,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: warna)),
                    ),
                  ],
                ),
                Text(angka, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: warna)),
                Text(ket,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: ketMerah ? FontWeight.w700 : FontWeight.w500,
                      color: ketMerah ? Warna.merah : Warna.redup,
                    )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ringkasan uang hari ini: diterima, keluar, belum lunas, dan laba kotor.
class _KartuUang extends StatelessWidget {
  const _KartuUang({
    required this.diterima,
    required this.keluar,
    required this.belumLunas,
    required this.pemilik,
    required this.onKeluar,
    required this.onBelumLunas,
    this.onRincian,
  });

  final int diterima;
  final int keluar;
  final int belumLunas;
  final bool pemilik;
  final VoidCallback onKeluar;
  final VoidCallback onBelumLunas;
  final VoidCallback? onRincian;

  @override
  Widget build(BuildContext context) {
    Widget kolom(String label, int nilai, Color warna, VoidCallback? onTap) => Expanded(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 12, color: Warna.redup)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(rupiah(nilai),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: warna)),
                  ),
                ],
              ),
            ),
          ),
        );

    return _Kotak(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: _JudulBagian('Uang hari ini')),
              if (onRincian != null) TextButton(onPressed: onRincian, child: const Text('Rincian')),
            ],
          ),
          Row(
            children: [
              kolom('Diterima', diterima, Warna.hijau, null),
              const SizedBox(width: 8),
              kolom(pemilik ? 'Keluar' : 'Keluar (isianmu)', keluar, Warna.merah, onKeluar),
              const SizedBox(width: 8),
              kolom('Belum lunas', belumLunas, Warna.oranye, onBelumLunas),
            ],
          ),
          const Divider(height: 20),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Laba kotor hari ini '),
              TextSpan(text: rupiah(diterima - keluar), style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.tinta)),
              const TextSpan(text: ' (diterima − keluar)'),
            ]),
            style: const TextStyle(fontSize: 13, color: Warna.redup),
          ),
        ],
      ),
    );
  }
}

/// Pesanan lewat target dan cucian siap diambil yang belum dibayar.
class _KartuPerhatian extends StatelessWidget {
  const _KartuPerhatian({
    required this.lewat,
    required this.siapBelumBayar,
    required this.sekarang,
    required this.onBuka,
  });

  final List<Transaksi> lewat;
  final List<Transaksi> siapBelumBayar;
  final DateTime sekarang;
  final void Function(Transaksi) onBuka;

  @override
  Widget build(BuildContext context) {
    final baris = <Widget>[];
    for (final t in lewat.take(3)) {
      baris.add(_BarisPerhatian(
        judul: 'Nota #${t.nota} lewat target ${lamaWaktu(sekarang.difference(t.targetSelesaiAt))}',
        ket: '${t.namaPelanggan} · ${t.namaLayanan} ${jumlahText(t.jumlah, namaSatuan(t.satuan))}',
        ikon: Icons.schedule_rounded,
        latar: Warna.merahMuda,
        warna: const Color(0xFF7F1D1D),
        onTap: () => onBuka(t),
      ));
    }
    for (final t in siapBelumBayar.take(3)) {
      baris.add(_BarisPerhatian(
        judul: 'Nota #${t.nota} siap diambil, belum bayar',
        ket: '${t.namaPelanggan} · ${rupiah(t.total)}',
        ikon: Icons.error_outline_rounded,
        latar: Warna.oranyeLatar,
        warna: const Color(0xFF78350F),
        onTap: () => onBuka(t),
      ));
    }
    return _Kotak(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _JudulBagian('Perlu perhatian'),
          const SizedBox(height: 10),
          if (baris.isEmpty)
            const Row(
              children: [
                Icon(Icons.check_circle_outline, size: 18, color: Warna.hijau),
                SizedBox(width: 8),
                Expanded(
                  child: Text('Tidak ada pesanan terlambat atau belum dibayar yang siap diambil.',
                      style: TextStyle(fontSize: 14, color: Warna.redup)),
                ),
              ],
            )
          else
            for (var i = 0; i < baris.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              baris[i],
            ],
        ],
      ),
    );
  }
}

class _BarisPerhatian extends StatelessWidget {
  const _BarisPerhatian({
    required this.judul,
    required this.ket,
    required this.ikon,
    required this.latar,
    required this.warna,
    required this.onTap,
  });

  final String judul;
  final String ket;
  final IconData ikon;
  final Color latar;
  final Color warna;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: latar,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(ikon, size: 18, color: warna),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(judul, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: warna)),
                      const SizedBox(height: 2),
                      Text(ket, style: TextStyle(fontSize: 13, color: warna)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
