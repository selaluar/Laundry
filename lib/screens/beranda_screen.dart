import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/nota_tile.dart';
import 'detail_screen.dart';

/// Beranda: ringkasan hari ini, tombol nota baru, cucian yang sedang dicuci,
/// dan cucian yang siap diambil.
class BerandaScreen extends StatefulWidget {
  const BerandaScreen({
    super.key,
    required this.onNotaBaru,
    required this.onLihatDaftar,
    required this.staf,
    this.onKelolaStaf,
    this.onKelolaLayanan,
  });

  final Future<void> Function() onNotaBaru;

  /// Pindah ke Daftar nota dengan saringan tertentu ('semua', 'dicuci', 'selesai', ...).
  final void Function(String filter) onLihatDaftar;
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
  Timer? _detak;
  Ringkasan? _ringkasan;
  List<Transaksi> _dicuci = [];
  List<Transaksi> _siap = [];
  String? _galat;
  bool _memuat = true;
  DateTime? _terakhirSinkron;

  @override
  void initState() {
    super.initState();
    _muat();
    _channel = _repo.pantauTransaksi(_muat);
    // perbarui teks "harus selesai ... lagi" setiap menit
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
    try {
      final hasil = await Future.wait([
        _repo.ringkasanHariIni(),
        _repo.daftarTransaksi(filter: 'dicuci', batas: 50),
        _repo.daftarTransaksi(filter: 'selesai', batas: 50),
      ]);
      if (!mounted) return;
      final dicuci = List<Transaksi>.of(hasil[1] as List<Transaksi>)
        ..sort((a, b) => a.targetSelesaiAt.compareTo(b.targetSelesaiAt));
      setState(() {
        _ringkasan = hasil[0] as Ringkasan;
        _dicuci = dicuci;
        _siap = hasil[2] as List<Transaksi>;
        _galat = null;
        _memuat = false;
        _terakhirSinkron = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galat = 'Gagal memuat data. Periksa internet, lalu tarik layar ke bawah untuk mencoba lagi.';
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
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            _Kepala(
              staf: widget.staf,
              sekarang: sekarang,
              onKelolaStaf: widget.onKelolaStaf,
              onKelolaLayanan: widget.onKelolaLayanan,
              onGantiSandi: _gantiSandi,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                const Expanded(child: _JudulBagian('Hari ini')),
                _StatusSinkron(memuat: _memuat, galat: _galat != null, terakhir: _terakhirSinkron),
              ],
            ),
            const SizedBox(height: 10),
            if (_galat != null) ...[
              _Info(_galat!, galat: true),
              const SizedBox(height: 10),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _Petak(angka: r == null ? '–' : '${r.notaMasuk}', label: 'Nota masuk')),
                const SizedBox(width: 10),
                Expanded(
                  child: _Petak(
                    angka: r == null ? '–' : '${r.siapDiambil}',
                    label: 'Siap diambil',
                    sorot: true,
                    onTap: () => widget.onLihatDaftar('selesai'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Petak(angka: r == null ? '–' : rupiah(r.uangMasuk), label: 'Uang masuk (lunas)', kecil: true),
                ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () async {
                await widget.onNotaBaru();
                _muat();
              },
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              icon: const Icon(Icons.add_rounded, size: 22),
              label: const Text('Buat nota baru'),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                const Expanded(child: _JudulBagian('Sedang dicuci')),
                TextButton(onPressed: () => widget.onLihatDaftar('dicuci'), child: const Text('Lihat semua')),
              ],
            ),
            const SizedBox(height: 4),
            ..._daftar(
              _dicuci.take(3).toList(),
              sekarang,
              kosong: 'Tidak ada cucian yang sedang dicuci.',
              tampilBayar: false,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(child: _JudulBagian('Siap diambil')),
                if (_siap.length > 3)
                  TextButton(
                    onPressed: () => widget.onLihatDaftar('selesai'),
                    child: Text('Lihat semua (${_siap.length})'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            ..._daftar(
              _siap.take(3).toList(),
              sekarang,
              kosong: 'Belum ada cucian yang menunggu diambil.',
              tampilKabar: true,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _daftar(
    List<Transaksi> data,
    DateTime sekarang, {
    required String kosong,
    bool tampilKabar = false,
    bool tampilBayar = true,
  }) {
    if (_memuat) {
      return const [Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))];
    }
    if (data.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(kosong, style: const TextStyle(fontSize: 14, color: Warna.redup)),
        ),
      ];
    }
    return [
      for (final t in data)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: NotaTile(
            transaksi: t,
            sekarang: sekarang,
            onTap: () => _bukaDetail(t),
            tampilKabar: tampilKabar,
            tampilBayar: tampilBayar,
          ),
        ),
    ];
  }
}

/// Logo, tanggal, nama toko, dan menu akun.
class _Kepala extends StatelessWidget {
  const _Kepala({
    required this.staf,
    required this.sekarang,
    required this.onGantiSandi,
    this.onKelolaStaf,
    this.onKelolaLayanan,
  });

  final Staf staf;
  final DateTime sekarang;
  final VoidCallback onGantiSandi;
  final VoidCallback? onKelolaStaf;
  final VoidCallback? onKelolaLayanan;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Warna.garisTipis),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset('assets/logo-mark.png', fit: BoxFit.cover, semanticLabel: 'Logo Laundry App'),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tanggalPanjang(sekarang),
                  style: const TextStyle(fontSize: 13, color: Warna.redup, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              const Text('Laundry Isih Express',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        PopupMenuButton<String>(
          tooltip: 'Menu akun',
          onSelected: (pilihan) {
            if (pilihan == 'staf') {
              onKelolaStaf?.call();
            } else if (pilihan == 'layanan') {
              onKelolaLayanan?.call();
            } else if (pilihan == 'sandi') {
              onGantiSandi();
            } else {
              Supabase.instance.client.auth.signOut();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              enabled: false,
              child: Text('${staf.nama} (${staf.pemilik ? 'pemilik' : 'kasir'})'),
            ),
            if (onKelolaStaf != null) const PopupMenuItem(value: 'staf', child: Text('Kelola staf')),
            if (onKelolaLayanan != null) const PopupMenuItem(value: 'layanan', child: Text('Kelola layanan & harga')),
            const PopupMenuItem(value: 'sandi', child: Text('Ganti kata sandi')),
            const PopupMenuItem(value: 'keluar', child: Text('Keluar')),
          ],
          child: CircleAvatar(
            radius: 22,
            backgroundColor: Warna.biruMuda,
            child: Text(inisial(staf.nama),
                style: const TextStyle(color: Warna.biruTinta, fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }
}

class _JudulBagian extends StatelessWidget {
  const _JudulBagian(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(teks, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
      );
}

/// "Tersinkron 11.25" / "Memuat…" / "Gagal memuat": status data selalu terlihat.
class _StatusSinkron extends StatelessWidget {
  const _StatusSinkron({required this.memuat, required this.galat, required this.terakhir});

  final bool memuat;
  final bool galat;
  final DateTime? terakhir;

  @override
  Widget build(BuildContext context) {
    final String teks;
    final Color latar;
    final Color warna;
    final IconData ikon;
    if (galat) {
      teks = 'Gagal memuat';
      latar = const Color(0xFFFDE7E5);
      warna = Warna.merah;
      ikon = Icons.cloud_off_rounded;
    } else if (memuat || terakhir == null) {
      teks = 'Memuat…';
      latar = Warna.abuMuda;
      warna = Warna.abuTinta;
      ikon = Icons.sync_rounded;
    } else {
      teks = 'Tersinkron ${waktuRelatif(terakhir!, terakhir!).split(', ').last}';
      latar = Warna.hijauMuda;
      warna = Warna.hijau;
      ikon = Icons.check_rounded;
    }
    return Lencana(teks, latar: latar, warna: warna, ikon: ikon);
  }
}

/// Petak angka ringkasan. [sorot] = petak oranye yang bisa diketuk.
class _Petak extends StatelessWidget {
  const _Petak({required this.angka, required this.label, this.sorot = false, this.kecil = false, this.onTap});

  final String angka;
  final String label;
  final bool sorot;
  final bool kecil;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final warna = sorot ? Warna.oranye : Warna.tinta;
    return Material(
      color: sorot ? Warna.oranyeLatar : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: sorot ? Warna.oranyeTepi : Warna.garisTipis, width: sorot ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 96),
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: kecil ? 4 : 0),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(angka,
                      style: TextStyle(
                        fontSize: kecil ? 18 : 24,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        color: warna,
                      )),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Flexible(
                    child: Text(label,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: sorot ? Warna.oranye : Warna.redup,
                        )),
                  ),
                  if (onTap != null) Icon(Icons.chevron_right_rounded, size: 16, color: warna),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.teks, {this.galat = false});

  final String teks;
  final bool galat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: galat ? const Color(0xFFFDF1F0) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: galat ? const Color(0xFFF1B8B2) : Warna.garisTipis),
      ),
      child: Text(teks, style: TextStyle(fontSize: 14, color: galat ? Warna.merah : Warna.redup)),
    );
  }
}
