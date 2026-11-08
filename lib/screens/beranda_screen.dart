import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/nota_tile.dart';
import 'detail_screen.dart';

class BerandaScreen extends StatefulWidget {
  const BerandaScreen({
    super.key,
    required this.onTransaksiBaru,
    required this.onLihatSemua,
    required this.staf,
    this.onKelolaStaf,
    this.onKelolaLayanan,
  });

  final Future<void> Function() onTransaksiBaru;
  final VoidCallback onLihatSemua;
  final Staf staf;

  /// Hanya diisi untuk pemilik.
  final VoidCallback? onKelolaStaf;

  /// Hanya diisi untuk pemilik: ubah harga & tambah layanan.
  final VoidCallback? onKelolaLayanan;

  @override
  State<BerandaScreen> createState() => _BerandaScreenState();
}

class _BerandaScreenState extends State<BerandaScreen> {
  final _repo = LaundryRepository();
  RealtimeChannel? _channel;
  Ringkasan? _ringkasan;
  List<Transaksi> _siap = [];
  String? _galat;
  bool _memuat = true;

  @override
  void initState() {
    super.initState();
    _muat();
    _channel = _repo.pantauTransaksi(_muat);
  }

  @override
  void dispose() {
    if (_channel != null) unawaited(_repo.berhentiPantau(_channel!));
    super.dispose();
  }

  Future<void> _muat() async {
    try {
      final hasil = await Future.wait([
        _repo.ringkasanHariIni(),
        _repo.daftarTransaksi(filter: 'selesai', batas: 20),
      ]);
      if (!mounted) return;
      setState(() {
        _ringkasan = hasil[0] as Ringkasan;
        _siap = hasil[1] as List<Transaksi>;
        _galat = null;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galat = 'Gagal memuat data. Tarik ke bawah untuk mencoba lagi.';
        _memuat = false;
      });
    }
  }

  Future<void> _gantiSandi() async {
    final c = TextEditingController();
    final baru = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ganti kata sandi'),
        content: TextField(
          controller: c,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Kata sandi baru, minimal 6 karakter'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Simpan')),
        ],
      ),
    );
    if (baru == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (baru.length < 6) {
      messenger.showSnackBar(const SnackBar(content: Text('Kata sandi minimal 6 karakter.')));
      return;
    }
    try {
      await _repo.gantiSandi(baru);
      messenger.showSnackBar(const SnackBar(content: Text('Kata sandi sudah diganti.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Gagal mengganti kata sandi. Coba lagi.')));
    }
  }

  Future<void> _bukaDetail(Transaksi t) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(id: t.id)));
    _muat();
  }

  @override
  Widget build(BuildContext context) {
    final r = _ringkasan;
    final sekarang = DateTime.now();
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tanggalPanjang(sekarang), style: const TextStyle(fontSize: 14, color: Warna.redup)),
                      const Text('Isih Express', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Akun',
                  onSelected: (pilihan) {
                    if (pilihan == 'staf') {
                      widget.onKelolaStaf?.call();
                    } else if (pilihan == 'layanan') {
                      widget.onKelolaLayanan?.call();
                    } else if (pilihan == 'sandi') {
                      _gantiSandi();
                    } else {
                      Supabase.instance.client.auth.signOut();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      enabled: false,
                      child: Text('${widget.staf.nama} (${widget.staf.pemilik ? 'pemilik' : 'kasir'})'),
                    ),
                    if (widget.onKelolaStaf != null)
                      const PopupMenuItem(value: 'staf', child: Text('Kelola staf')),
                    if (widget.onKelolaLayanan != null)
                      const PopupMenuItem(value: 'layanan', child: Text('Kelola layanan & harga')),
                    const PopupMenuItem(value: 'sandi', child: Text('Ganti kata sandi')),
                    const PopupMenuItem(value: 'keluar', child: Text('Keluar')),
                  ],
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor: Warna.navy,
                    child: Text(inisial(widget.staf.nama),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              decoration: BoxDecoration(color: Warna.navy, borderRadius: BorderRadius.circular(18)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Ringkasan hari ini', style: TextStyle(fontSize: 14, color: Color(0xFFC9D0F2))),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _Angka(nilai: r == null ? '-' : '${r.notaMasuk}', label: 'nota masuk'),
                      _Angka(nilai: r == null ? '-' : '${r.siapDiambil}', label: 'siap diambil', garis: true),
                      _Angka(nilai: r == null ? '-' : rupiah(r.uangMasuk), label: 'uang masuk', garis: true, kecil: true),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () async {
                await widget.onTransaksiBaru();
                _muat();
              },
              style: FilledButton.styleFrom(backgroundColor: Warna.nota, foregroundColor: Warna.tinta),
              icon: const Icon(Icons.add),
              label: const Text('Transaksi baru'),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(child: Text('Siap diambil', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                TextButton(onPressed: widget.onLihatSemua, child: const Text('Lihat semua')),
              ],
            ),
            const SizedBox(height: 4),
            if (_memuat)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (_galat != null)
              _Info(_galat!)
            else if (_siap.isEmpty)
              const _Info('Belum ada cucian yang siap diambil. Tandai nota sebagai selesai dari halaman detail.')
            else
              for (final t in _siap)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: NotaTile(transaksi: t, sekarang: sekarang, onTap: () => _bukaDetail(t)),
                ),
          ],
        ),
      ),
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka({required this.nilai, required this.label, this.garis = false, this.kecil = false});

  final String nilai;
  final String label;
  final bool garis;
  final bool kecil;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.only(left: garis ? 12 : 0),
        decoration: garis
            ? const BoxDecoration(border: Border(left: BorderSide(color: Color(0xFF3A4794))))
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(nilai,
                  style: TextStyle(fontSize: kecil ? 20 : 26, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
            Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFFC9D0F2))),
          ],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Warna.garis),
      ),
      child: Text(teks, style: const TextStyle(fontSize: 14, color: Warna.redup)),
    );
  }
}
