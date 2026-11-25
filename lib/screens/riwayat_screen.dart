import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/nota_tile.dart';
import 'detail_screen.dart';

/// Status pesanan (prototipe C): cari nama / nomor nota / nomor WA, lalu saring
/// menurut status. Setiap saringan menunjukkan jumlah notanya.
class RiwayatScreen extends StatefulWidget {
  const RiwayatScreen({super.key, required this.filter, this.onPengaturan});

  /// Saringan yang sedang aktif. Bisa diubah dari Beranda.
  final ValueNotifier<String> filter;

  /// Tombol roda gigi di kepala halaman.
  final VoidCallback? onPengaturan;

  @override
  State<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends State<RiwayatScreen> {
  static const _pilihan = <(String, String)>[
    ('semua', 'Semua'),
    ('dicuci', 'Dicuci'),
    ('selesai', 'Siap diambil'),
    ('diambil', 'Diambil'),
    ('belum', 'Belum bayar'),
  ];

  final _repo = LaundryRepository();
  final _cari = TextEditingController();
  RealtimeChannel? _channel;
  Timer? _jeda;
  Timer? _detak;
  List<Transaksi> _data = [];
  bool _memuat = true;
  String? _galat;

  String get _filter => widget.filter.value;

  @override
  void initState() {
    super.initState();
    widget.filter.addListener(_filterBerubah);
    _muat();
    _channel = _repo.pantauTransaksi(_muat);
    // perbarui teks waktu setiap menit
    _detak = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.filter.removeListener(_filterBerubah);
    _jeda?.cancel();
    _detak?.cancel();
    _cari.dispose();
    if (_channel != null) unawaited(_repo.berhentiPantau(_channel!));
    super.dispose();
  }

  void _filterBerubah() {
    if (mounted) setState(() {});
  }

  Future<void> _muat() async {
    try {
      final data = await _repo.daftarTransaksi(cari: _cari.text, batas: 300);
      if (!mounted) return;
      setState(() {
        _data = data;
        _galat = null;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galat = 'Gagal memuat daftar nota. Periksa internet, lalu tarik layar ke bawah.';
        _memuat = false;
      });
    }
  }

  void _saatMengetik(String _) {
    setState(() {}); // tampilkan/sembunyikan tombol hapus pencarian
    _jeda?.cancel();
    _jeda = Timer(const Duration(milliseconds: 350), _muat);
  }

  void _hapusCari() {
    _cari.clear();
    _muat();
    setState(() {});
  }

  void _tampilkanSemua() {
    _cari.clear();
    widget.filter.value = 'semua';
    _muat();
  }

  bool _cocok(Transaksi t, String kode) => switch (kode) {
        'dicuci' => t.status == StatusCucian.dicuci,
        'selesai' => t.status == StatusCucian.selesai,
        'diambil' => t.status == StatusCucian.diambil,
        'belum' => !t.lunas,
        _ => true,
      };

  Future<void> _bukaDetail(Transaksi t) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(id: t.id)));
    _muat();
  }

  @override
  Widget build(BuildContext context) {
    final sekarang = DateTime.now();
    final tampil = _data.where((t) => _cocok(t, _filter)).toList();
    final kataCari = _cari.text.trim();

    final belumDiambil = _data.where((t) => t.status != StatusCucian.diambil).length;
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Warna.navy,
            padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Status pesanan',
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
                          const SizedBox(height: 2),
                          Text(_memuat ? 'Memuat…' : '$belumDiambil pesanan belum diambil',
                              style: const TextStyle(fontSize: 13, color: Warna.teksNavy)),
                        ],
                      ),
                    ),
                    if (widget.onPengaturan != null)
                      IconButton(
                        tooltip: 'Pengaturan',
                        onPressed: widget.onPengaturan,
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
                const SizedBox(height: 12),
                TextField(
                  controller: _cari,
                  onChanged: _saatMengetik,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Cari nama, no. nota, atau nomor WA',
                    prefixIcon: const Icon(Icons.search_rounded, color: Warna.redup),
                    suffixIcon: _cari.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus pencarian',
                            onPressed: _hapusCari,
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: _pilihan.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final (kode, label) = _pilihan[i];
                final aktif = kode == _filter;
                final jumlah = _data.where((t) => _cocok(t, kode)).length;
                return Semantics(
                  button: true,
                  selected: aktif,
                  child: Material(
                    color: aktif ? Warna.navy : Colors.white,
                    shape: StadiumBorder(side: BorderSide(color: aktif ? Warna.navy : Warna.garis, width: 1.5)),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => widget.filter.value = kode,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Center(
                          child: Text(
                            _memuat ? label : '$label ($jumlah)',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: aktif ? Colors.white : Warna.biruTinta,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _muat,
              child: _memuat
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      itemCount: tampil.isEmpty ? 1 : tampil.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        if (tampil.isEmpty) {
                          return _Kosong(
                            judul: _galat ??
                                (kataCari.isNotEmpty
                                    ? 'Tidak ada nota untuk "$kataCari"'
                                    : 'Belum ada nota dengan status ini'),
                            galat: _galat != null,
                            onTampilkanSemua: _tampilkanSemua,
                          );
                        }
                        final t = tampil[i];
                        return NotaTile(transaksi: t, sekarang: sekarang, onTap: () => _bukaDetail(t));
                      },
                    ),
            ),
          ),
        ],
    );
  }
}

/// Keadaan kosong yang memberi jalan keluar, bukan sekadar "tidak ada data".
class _Kosong extends StatelessWidget {
  const _Kosong({required this.judul, required this.onTampilkanSemua, this.galat = false});

  final String judul;
  final bool galat;
  final VoidCallback onTampilkanSemua;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Warna.garisTipis),
      ),
      child: Column(
        children: [
          Icon(galat ? Icons.cloud_off_rounded : Icons.search_off_rounded, size: 36, color: const Color(0xFF6B7886)),
          const SizedBox(height: 12),
          Text(judul,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: galat ? Warna.merah : Warna.tinta)),
          if (!galat) ...[
            const SizedBox(height: 6),
            const Text('Periksa ejaan nama, atau tampilkan semua nota.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Warna.redup)),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: onTampilkanSemua,
              style: gayaSekunder(),
              child: const Text('Tampilkan semua nota'),
            ),
          ],
        ],
      ),
    );
  }
}
