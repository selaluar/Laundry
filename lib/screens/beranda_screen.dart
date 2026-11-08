import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/whatsapp.dart';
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

  /// Buka WhatsApp pelanggan dengan pesan "cucian sudah selesai", lalu catat waktunya.
  Future<void> _kabari(Transaksi t) async {
    final nomor = nomorWa(t.noWa);
    if (nomor == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final terbuka = await bukaWhatsApp(nomor, pesanSelesai(t));
    if (!terbuka) {
      messenger.showSnackBar(const SnackBar(content: Text('WhatsApp tidak bisa dibuka di perangkat ini.')));
      return;
    }
    try {
      await _repo.catatWhatsApp(t.id, 'selesai');
    } catch (_) {}
    _muat();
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
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Warna.garisTipis, offset: Offset(0, 1))],
                  ),
                  child: ClipOval(child: Image.asset('assets/logo.png', semanticLabel: 'Logo Laundry Isih Express')),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tanggalPanjang(sekarang), style: const TextStyle(fontSize: 13, color: Warna.redup)),
                      const Text('Isih Express', style: TextStyle(fontSize: 26, height: 1.15, fontWeight: FontWeight.w800)),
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
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: Warna.navy, borderRadius: BorderRadius.circular(18)),
              child: Stack(
                children: [
                  // hiasan gelembung sabun
                  const Positioned(right: -26, top: -30, child: _Gelembung(ukuran: 110, isi: Color(0xFF2A3890))),
                  const Positioned(right: 54, top: 14, child: _Gelembung(ukuran: 18, garis: Color(0xFF3A4794))),
                  const Positioned(right: 30, top: 46, child: _Gelembung(ukuran: 9, isi: Warna.nota)),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Ringkasan hari ini', style: TextStyle(fontSize: 14, color: Color(0xFFC9D0F2))),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            _Angka(ikon: Icons.receipt_long_outlined, nilai: r == null ? '-' : '${r.notaMasuk}', label: 'nota masuk'),
                            _Angka(ikon: Icons.checkroom_outlined, nilai: r == null ? '-' : '${r.siapDiambil}', label: 'siap diambil'),
                            _Angka(
                              ikon: Icons.account_balance_wallet_outlined,
                              nilai: r == null ? '-' : rupiah(r.uangMasuk),
                              label: 'uang masuk',
                              kecil: true,
                            ),
                          ],
                        ),
                      ],
                    ),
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
                const Text('Siap diambil', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 22),
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Warna.tealMuda, borderRadius: BorderRadius.circular(11)),
                  child: Text('${_siap.length}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Warna.tealTinta)),
                ),
                const Spacer(),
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
                  child: NotaTile(
                    transaksi: t,
                    sekarang: sekarang,
                    onTap: () => _bukaDetail(t),
                    onKabari: nomorWa(t.noWa) != null && t.waSelesaiAt == null ? () => _kabari(t) : null,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka({required this.ikon, required this.nilai, required this.label, this.kecil = false});

  final IconData ikon;
  final String nilai;
  final String label;
  final bool kecil;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: const Color(0xFF2A3890), borderRadius: BorderRadius.circular(9)),
            child: Icon(ikon, size: 17, color: Warna.nota),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(nilai,
                style: TextStyle(fontSize: kecil ? 19 : 24, height: 1.1, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFFC9D0F2))),
        ],
      ),
    );
  }
}

/// Lingkaran hiasan (gelembung sabun) di kartu ringkasan.
class _Gelembung extends StatelessWidget {
  const _Gelembung({required this.ukuran, this.isi, this.garis});

  final double ukuran;
  final Color? isi;
  final Color? garis;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: ukuran,
      height: ukuran,
      decoration: BoxDecoration(
        color: isi,
        shape: BoxShape.circle,
        border: garis == null ? null : Border.all(color: garis!, width: 2),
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
