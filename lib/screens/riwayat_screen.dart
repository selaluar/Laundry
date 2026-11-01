import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/nota_tile.dart';
import 'detail_screen.dart';

class RiwayatScreen extends StatefulWidget {
  const RiwayatScreen({super.key, required this.onTransaksiBaru});

  final Future<void> Function() onTransaksiBaru;

  @override
  State<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends State<RiwayatScreen> {
  static const _filter = <(String, String)>[
    ('semua', 'Semua'),
    ('dicuci', 'Dicuci'),
    ('selesai', 'Selesai'),
    ('diambil', 'Diambil'),
    ('belum', 'Belum lunas'),
  ];

  final _repo = LaundryRepository();
  final _cari = TextEditingController();
  RealtimeChannel? _channel;
  Timer? _jeda;
  Timer? _detak;
  String _filterAktif = 'semua';
  List<Transaksi> _data = [];
  bool _memuat = true;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _muat();
    _channel = _repo.pantauTransaksi(_muat);
    // perbarui teks "sisa ..." setiap menit
    _detak = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _jeda?.cancel();
    _detak?.cancel();
    _cari.dispose();
    if (_channel != null) unawaited(_repo.berhentiPantau(_channel!));
    super.dispose();
  }

  Future<void> _muat() async {
    try {
      final data = await _repo.daftarTransaksi(filter: _filterAktif, cari: _cari.text);
      if (!mounted) return;
      setState(() {
        _data = data;
        _galat = null;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galat = 'Gagal memuat riwayat. Tarik ke bawah untuk mencoba lagi.';
        _memuat = false;
      });
    }
  }

  void _saatMengetik(String _) {
    _jeda?.cancel();
    _jeda = Timer(const Duration(milliseconds: 350), _muat);
  }

  Future<void> _bukaDetail(Transaksi t) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(id: t.id)));
    _muat();
  }

  @override
  Widget build(BuildContext context) {
    final sekarang = DateTime.now();
    return Scaffold(
      backgroundColor: Warna.latar,
      floatingActionButton: FloatingActionButton(
        tooltip: 'Transaksi baru',
        backgroundColor: Warna.nota,
        foregroundColor: Warna.tinta,
        onPressed: () async {
          await widget.onTransaksiBaru();
          _muat();
        },
        child: const Icon(Icons.add, size: 28),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Riwayat transaksi', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _cari,
                    onChanged: _saatMengetik,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      hintText: 'Cari nama, nomor nota, atau HP',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _filter.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final (kode, label) = _filter[i];
                  final aktif = kode == _filterAktif;
                  return ChoiceChip(
                    label: Text(label),
                    selected: aktif,
                    showCheckmark: false,
                    selectedColor: Warna.navy,
                    backgroundColor: Colors.white,
                    labelStyle: TextStyle(color: aktif ? Colors.white : const Color(0xFF2B3456)),
                    side: BorderSide(color: aktif ? Warna.navy : Warna.garis),
                    shape: const StadiumBorder(),
                    onSelected: (_) {
                      setState(() => _filterAktif = kode);
                      _muat();
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
              child: Text('${_data.length} nota', style: const TextStyle(fontSize: 14, color: Warna.redup)),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _muat,
                child: _memuat
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
                        itemCount: _data.isEmpty ? 1 : _data.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          if (_data.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                _galat ?? 'Tidak ada transaksi yang cocok. Coba kata kunci lain atau pilih filter Semua.',
                                style: const TextStyle(fontSize: 14, color: Warna.redup),
                              ),
                            );
                          }
                          final t = _data[i];
                          return NotaTile(transaksi: t, sekarang: sekarang, onTap: () => _bukaDetail(t));
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
