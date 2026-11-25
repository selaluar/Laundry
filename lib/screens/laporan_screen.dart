import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/nota_tile.dart';
import 'detail_screen.dart';

/// Riwayat (prototipe E, hanya pemilik): pendapatan, pengeluaran, dan laba per bulan,
/// grafik omzet 6 bulan, jenis pesanan terlaris, dan pengeluaran per kategori.
/// Semua angka dihitung database dari transaksi dan pengeluaran yang tercatat,
/// dan kartu Pendapatan / Pengeluaran bisa diketuk untuk melihat sumbernya.
class LaporanScreen extends StatefulWidget {
  const LaporanScreen({super.key});

  @override
  State<LaporanScreen> createState() => _LaporanScreenState();
}

class _LaporanScreenState extends State<LaporanScreen> {
  final _repo = LaundryRepository();

  /// Bulan yang dipilih (tanggal 1).
  late DateTime _bulan = _awalBulan(DateTime.now());

  List<BulanOmzet> _grafik = [];
  Keuangan _kini = Keuangan.kosong;
  Keuangan _lalu = Keuangan.kosong;
  List<JenisPesanan> _jenis = [];
  List<Pengeluaran> _pengeluaran = [];
  bool _memuat = true;
  String? _galat;

  static DateTime _awalBulan(DateTime d) => DateTime(d.year, d.month, 1);

  DateTime get _bulanIni => _awalBulan(DateTime.now());

  /// 6 bulan terakhir sampai bulan ini.
  DateTime get _bulanPertama => DateTime(_bulanIni.year, _bulanIni.month - 5, 1);

  bool get _berjalan => _bulan == _bulanIni;

  ({DateTime dari, DateTime sampai, DateTime dariLalu, DateTime sampaiLalu}) get _periode {
    final now = DateTime.now();
    final dari = _bulan;
    final akhirBulan = DateTime(_bulan.year, _bulan.month + 1, 0);
    final sampai = _berjalan ? DateTime(now.year, now.month, now.day) : akhirBulan;
    final dariLalu = DateTime(_bulan.year, _bulan.month - 1, 1);
    final akhirLalu = DateTime(_bulan.year, _bulan.month, 0);
    var sampaiLalu = akhirLalu;
    if (_berjalan) {
      final sama = DateTime(dariLalu.year, dariLalu.month, now.day);
      sampaiLalu = sama.isBefore(akhirLalu) ? sama : akhirLalu;
    }
    return (dari: dari, sampai: sampai, dariLalu: dariLalu, sampaiLalu: sampaiLalu);
  }

  @override
  void initState() {
    super.initState();
    _muat(grafikJuga: true);
  }

  Future<void> _muat({bool grafikJuga = false}) async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    final p = _periode;
    try {
      final hasil = await Future.wait<Object>([
        _repo.ringkasanKeuangan(p.dari, p.sampai),
        _repo.ringkasanKeuangan(p.dariLalu, p.sampaiLalu),
        _repo.pesananPerJenis(_bulan),
        _repo.daftarPengeluaran(p.dari, p.sampai, batas: 1000),
        if (grafikJuga || _grafik.isEmpty) _repo.omzetBulanan(_bulanPertama, _bulanIni),
      ]);
      if (!mounted) return;
      setState(() {
        _kini = hasil[0] as Keuangan;
        _lalu = hasil[1] as Keuangan;
        _jenis = hasil[2] as List<JenisPesanan>;
        _pengeluaran = hasil[3] as List<Pengeluaran>;
        if (hasil.length > 4) _grafik = hasil[4] as List<BulanOmzet>;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galat = 'Gagal memuat laporan. Periksa internet, lalu coba lagi.';
        _memuat = false;
      });
    }
  }

  void _pilihBulan(DateTime b) {
    if (b.isBefore(_bulanPertama) || b.isAfter(_bulanIni)) return;
    setState(() => _bulan = b);
    _muat();
  }

  String get _rentang {
    final p = _periode;
    final teks = '${p.dari.day}–${tanggalPendek(p.sampai)} ${p.sampai.year}';
    return _berjalan ? '$teks · bulan berjalan' : teks;
  }

  String get _pembanding {
    final p = _periode;
    return _berjalan
        ? 'dari ${p.dariLalu.day}–${tanggalPendek(p.sampaiLalu)}'
        : 'dari ${namaBulan(p.dariLalu).split(' ').first}';
  }

  Future<void> _rinciPendapatan() async {
    final p = _periode;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LembarSumber(
        judul: 'Sumber pendapatan',
        ket: '$_rentang · total ${rupiah(_kini.uangMasuk)}',
        muat: () => _repo.pembayaran(p.dari, p.sampai, batas: 100),
      ),
    );
  }

  Future<void> _rinciPengeluaran() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            const Text('Daftar pengeluaran', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('$_rentang · total ${rupiah(_kini.pengeluaran)}',
                style: const TextStyle(fontSize: 13, color: Warna.redup)),
            const SizedBox(height: 12),
            if (_pengeluaran.isEmpty)
              const Text('Belum ada pengeluaran di bulan ini.', style: TextStyle(fontSize: 14, color: Warna.redup))
            else
              for (final e in _pengeluaran)
                _BarisSumber(
                  judul: e.kategori,
                  ket: [
                    if ((e.keterangan ?? '').isNotEmpty) e.keterangan!,
                    tanggalJam(e.tanggalAt),
                    if (!e.termasukBiaya) 'bukan biaya',
                  ].join(' · '),
                  nilai: rupiah(e.nominal),
                ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Warna.navy,
          padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Riwayat', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 2),
              const Text('Pendapatan bulanan & jenis pesanan',
                  style: TextStyle(fontSize: 13, color: Warna.teksNavy)),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Bulan sebelumnya',
                      onPressed: _bulan.isAfter(_bulanPertama)
                          ? () => _pilihBulan(DateTime(_bulan.year, _bulan.month - 1, 1))
                          : null,
                      color: Colors.white,
                      disabledColor: const Color(0x59FFFFFF),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Semantics(
                            liveRegion: true,
                            child: Text(namaBulan(_bulan),
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
                          ),
                          Text(_rentang, style: const TextStyle(fontSize: 12, color: Warna.teksNavy)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bulan berikutnya',
                      onPressed: _bulan.isBefore(_bulanIni)
                          ? () => _pilihBulan(DateTime(_bulan.year, _bulan.month + 1, 1))
                          : null,
                      color: Colors.white,
                      disabledColor: const Color(0x59FFFFFF),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _muat(grafikJuga: true),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: _memuat
                  ? const [SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))]
                  : _galat != null
                      ? [
                          Text(_galat!, style: const TextStyle(fontSize: 14, color: Warna.merah)),
                          const SizedBox(height: 12),
                          FilledButton(onPressed: () => _muat(grafikJuga: true), child: const Text('Coba lagi')),
                        ]
                      : _isi(),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _isi() {
    final rata = _kini.jumlahNota > 0 ? (_kini.omzet / _kini.jumlahNota).round() : 0;
    return [
      _Kartu(
        onTap: _rinciPendapatan,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Expanded(
                  child: Text('Pendapatan (uang masuk)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Warna.redup)),
                ),
                Text('Lihat sumber ›', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Warna.biruTinta)),
              ],
            ),
            const SizedBox(height: 4),
            Text(rupiah(_kini.uangMasuk),
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Warna.navy)),
            const SizedBox(height: 2),
            _Banding(kini: _kini.uangMasuk, lalu: _lalu.uangMasuk, naikBaik: true, akhiran: ' $_pembanding'),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _Kecil(
              judul: 'Pengeluaran ›',
              nilai: rupiah(_kini.pengeluaran),
              banding: _Banding(kini: _kini.pengeluaran, lalu: _lalu.pengeluaran, naikBaik: false),
              onTap: _rinciPengeluaran,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Kecil(
              judul: 'Laba',
              nilai: rupiah(_kini.laba),
              warna: _kini.laba < 0 ? Warna.merah : Warna.hijau,
              banding: _Banding(kini: _kini.laba, lalu: _lalu.laba, naikBaik: true),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _Kecil(
              judul: 'Total transaksi',
              nilai: '${_kini.jumlahNota} nota',
              banding: _Banding(kini: _kini.jumlahNota, lalu: _lalu.jumlahNota, naikBaik: true),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Kecil(
              judul: 'Rata-rata per nota',
              nilai: rupiah(rata),
              keterangan: 'omzet ÷ nota',
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        'Laba = pendapatan − pengeluaran. Ambil pribadi dan setor bank tidak dihitung sebagai pengeluaran. '
        'Belum lunas (semua tanggal): ${rupiah(_kini.piutang)} dari ${_kini.notaBelumBayar} nota.',
        style: const TextStyle(fontSize: 12, color: Warna.redup, height: 1.5),
      ),
      const SizedBox(height: 16),
      _Kartu(child: _grafikBulanan()),
      const SizedBox(height: 16),
      _Kartu(child: _jenisPesanan()),
      const SizedBox(height: 16),
      _Kartu(child: _perKategori()),
    ];
  }

  Widget _grafikBulanan() {
    final maks = _grafik.fold<int>(0, (a, b) => math.max(a, b.omzet));
    final sebelum = DateTime(_bulan.year, _bulan.month - 1, 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Omzet per bulan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text('${bulanPendek(_bulanPertama)}–${bulanPendek(_bulanIni)} ${_bulanIni.year} · nilai nota masuk · ketuk batang untuk memilih bulan',
            style: const TextStyle(fontSize: 13, color: Warna.redup)),
        const SizedBox(height: 12),
        SizedBox(
          height: 170,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final b in _grafik)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: b.bulan == _bulan,
                    label: '${namaBulan(b.bulan)}: ${rupiah(b.omzet)}',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () => _pilihBulan(_awalBulan(b.bulan)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(ringkasRupiah(b.omzet),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: b.bulan == _bulan ? Warna.navy : Warna.redup,
                                  )),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: maks == 0 ? 2 : math.max(2, 120 * b.omzet / maks).toDouble(),
                              constraints: const BoxConstraints(maxWidth: 36),
                              decoration: BoxDecoration(
                                color: b.bulan == _bulan
                                    ? Warna.navy
                                    : (b.bulan == sebelum ? const Color(0xFF7FA3D3) : const Color(0xFFC9D8EE)),
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final b in _grafik)
              Expanded(
                child: Text(
                  '${bulanPendek(b.bulan)}${b.berjalan ? '*' : ''}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: b.bulan == _bulan ? FontWeight.w700 : FontWeight.w500,
                    color: b.bulan == _bulan ? Warna.navy : Warna.redup,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            _Legenda(warna: Warna.navy, teks: 'Bulan dipilih'),
            _Legenda(warna: Color(0xFF7FA3D3), teks: 'Bulan sebelumnya'),
            Text('* bulan berjalan', style: TextStyle(fontSize: 12, color: Warna.redup)),
          ],
        ),
      ],
    );
  }

  static const _warnaJenis = <int, Color>{
    1: Color(0xFF0F2C59),
    2: Color(0xFF3B6FB6),
    3: Color(0xFF9CC0EA),
    4: Color(0xFFD97706),
    5: Color(0xFF16A34A),
  };

  Widget _jenisPesanan() {
    final total = _jenis.fold<int>(0, (a, j) => a + j.jumlahNota);
    final ada = _jenis.where((j) => j.jumlahNota > 0).toList();
    final maks = ada.fold<int>(0, (a, j) => math.max(a, j.jumlahNota));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Jenis pesanan terlaris', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text('Menurut jumlah nota, ${namaBulan(_bulan)}', style: const TextStyle(fontSize: 13, color: Warna.redup)),
        const SizedBox(height: 14),
        if (total == 0)
          const Text('Belum ada nota di bulan ini.', style: TextStyle(fontSize: 14, color: Warna.redup))
        else ...[
          Row(
            children: [
              SizedBox(
                width: 132,
                height: 132,
                child: Semantics(
                  label: 'Diagram jenis pesanan: ${ada.map((j) => '${j.jenis} ${angkaDesimal(j.persenNota)}%').join(', ')}',
                  child: CustomPaint(
                    painter: _Donat(
                      irisan: [for (final j in ada) (j.jumlahNota / total, _warnaJenis[j.urutan] ?? Warna.redup)],
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('$total',
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Warna.navy)),
                          const Text('nota', style: TextStyle(fontSize: 12, color: Warna.redup)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    for (final j in ada)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: _warnaJenis[j.urutan] ?? Warna.redup,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(j.jenis, style: const TextStyle(fontSize: 13))),
                            Text('${angkaDesimal(j.persenNota)}%',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          for (final (i, j) in ada.indexed) ...[
            Row(
              children: [
                Expanded(
                  child: Text('${i + 1}. ${j.jenis}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                Text('${j.jumlahNota} nota · ${angkaDesimal(j.persenNota)}%',
                    style: const TextStyle(fontSize: 13, color: Warna.redup)),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: maks == 0 ? 0 : j.jumlahNota / maks,
                minHeight: 8,
                backgroundColor: Warna.pemisah,
                color: _warnaJenis[j.urutan] ?? Warna.redup,
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }

  Widget _perKategori() {
    final kelompok = <String, int>{};
    for (final e in _pengeluaran) {
      kelompok[e.kategori] = (kelompok[e.kategori] ?? 0) + e.nominal;
    }
    final urut = kelompok.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Pengeluaran per kategori', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            TextButton(onPressed: _rinciPengeluaran, child: const Text('Lihat semua')),
          ],
        ),
        if (urut.isEmpty)
          const Text('Belum ada pengeluaran di bulan ini.', style: TextStyle(fontSize: 14, color: Warna.redup))
        else
          for (final e in urut)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Warna.pemisah))),
              child: Row(
                children: [
                  Expanded(child: Text(e.key, style: const TextStyle(fontSize: 14))),
                  Text(rupiah(e.value), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
      ],
    );
  }
}

// ---------- Komponen ----------

class _Kartu extends StatelessWidget {
  const _Kartu({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      );
}

class _Kecil extends StatelessWidget {
  const _Kecil({
    required this.judul,
    required this.nilai,
    this.banding,
    this.keterangan,
    this.warna = Warna.tinta,
    this.onTap,
  });

  final String judul;
  final String nilai;
  final Widget? banding;
  final String? keterangan;
  final Color warna;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _Kartu(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(judul, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Warna.redup)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(nilai, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: warna)),
            ),
            const SizedBox(height: 2),
            if (banding != null) banding!,
            if (keterangan != null) Text(keterangan!, style: const TextStyle(fontSize: 12, color: Warna.redup)),
          ],
        ),
      );
}

/// "▲ 5,5%" hijau / "▼ 3%" merah, dengan tanda panah supaya tidak hanya mengandalkan warna.
class _Banding extends StatelessWidget {
  const _Banding({required this.kini, required this.lalu, required this.naikBaik, this.akhiran = ''});

  final int kini;
  final int lalu;

  /// true untuk pendapatan & laba (naik = baik); false untuk pengeluaran.
  final bool naikBaik;
  final String akhiran;

  @override
  Widget build(BuildContext context) {
    if (lalu == 0) {
      return Text('belum ada pembanding$akhiran', style: const TextStyle(fontSize: 12, color: Warna.redup));
    }
    final persen = ((kini - lalu) / lalu.abs() * 1000).round() / 10;
    final naik = persen >= 0;
    final baik = naikBaik ? naik : !naik;
    return Text.rich(
      TextSpan(children: [
        TextSpan(
          text: '${naik ? '▲' : '▼'} ${angkaDesimal(persen.abs())}%',
          style: TextStyle(fontWeight: FontWeight.w700, color: baik ? Warna.hijau : Warna.merah),
        ),
        TextSpan(text: akhiran),
      ]),
      style: const TextStyle(fontSize: 12, color: Warna.redup),
    );
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda({required this.warna, required this.teks});

  final Color warna;
  final String teks;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: warna, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(teks, style: const TextStyle(fontSize: 12, color: Warna.redup)),
        ],
      );
}

/// Diagram donat sederhana tanpa paket tambahan.
class _Donat extends CustomPainter {
  _Donat({required this.irisan});

  /// (bagian 0–1, warna)
  final List<(double, Color)> irisan;

  @override
  void paint(Canvas canvas, Size size) {
    const tebal = 22.0;
    final kotak = Rect.fromLTWH(tebal / 2, tebal / 2, size.width - tebal, size.height - tebal);
    var mulai = -math.pi / 2;
    for (final (bagian, warna) in irisan) {
      final sudut = bagian * 2 * math.pi;
      final kuas = Paint()
        ..color = warna
        ..style = PaintingStyle.stroke
        ..strokeWidth = tebal;
      canvas.drawArc(kotak, mulai, sudut, false, kuas);
      mulai += sudut;
    }
  }

  @override
  bool shouldRepaint(covariant _Donat old) => old.irisan != irisan;
}

/// Lembar daftar nota yang dibayar pada periode terpilih.
class _LembarSumber extends StatefulWidget {
  const _LembarSumber({required this.judul, required this.ket, required this.muat});

  final String judul;
  final String ket;
  final Future<List<Transaksi>> Function() muat;

  @override
  State<_LembarSumber> createState() => _LembarSumberState();
}

class _LembarSumberState extends State<_LembarSumber> {
  late final Future<List<Transaksi>> _data = widget.muat();

  @override
  Widget build(BuildContext context) {
    final sekarang = DateTime.now();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      builder: (ctx, scroll) => FutureBuilder<List<Transaksi>>(
        future: _data,
        builder: (ctx, snap) {
          final data = snap.data ?? const <Transaksi>[];
          return ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Text(widget.judul, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(widget.ket, style: const TextStyle(fontSize: 13, color: Warna.redup)),
              const SizedBox(height: 12),
              if (snap.connectionState != ConnectionState.done)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else if (snap.hasError)
                const Text('Gagal memuat. Periksa internet, lalu coba lagi.', style: TextStyle(color: Warna.merah))
              else if (data.isEmpty)
                const Text('Belum ada pembayaran di periode ini.', style: TextStyle(fontSize: 14, color: Warna.redup))
              else ...[
                for (final t in data) ...[
                  NotaTile(
                    transaksi: t,
                    sekarang: sekarang,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(id: t.id))),
                  ),
                  const SizedBox(height: 8),
                ],
                if (data.length >= 100)
                  const Text('Menampilkan 100 pembayaran terbaru.', style: TextStyle(fontSize: 12, color: Warna.redup)),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _BarisSumber extends StatelessWidget {
  const _BarisSumber({required this.judul, required this.ket, required this.nilai});

  final String judul;
  final String ket;
  final String nilai;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Warna.pemisah))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(ket, style: const TextStyle(fontSize: 12, color: Warna.redup)),
                ],
              ),
            ),
            Text(nilai, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}
