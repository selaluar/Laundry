import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/nota_tile.dart';
import '../widgets/status_timeline.dart';
import 'form_screen.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.id});

  final String id;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final _repo = LaundryRepository();
  Transaksi? _t;
  bool _memuat = true;
  bool _menyimpan = false;
  Timer? _detak;
  DateTime _sekarang = DateTime.now();

  @override
  void initState() {
    super.initState();
    _muat();
    // timer hitung mundur diperbarui tiap 30 detik
    _detak = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _sekarang = DateTime.now());
    });
  }

  @override
  void dispose() {
    _detak?.cancel();
    super.dispose();
  }

  Future<void> _muat() async {
    try {
      final t = await _repo.ambilTransaksi(widget.id);
      if (!mounted) return;
      setState(() {
        _t = t;
        _memuat = false;
        _sekarang = DateTime.now();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _memuat = false);
      _pesan('Gagal memuat transaksi. Periksa koneksi internet.');
    }
  }

  void _pesan(String teks) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks), behavior: SnackBarBehavior.floating));
  }

  Future<void> _jalankan(Future<void> Function() aksi, String berhasil) async {
    setState(() => _menyimpan = true);
    try {
      await aksi();
      await _muat();
      _pesan(berhasil);
    } catch (_) {
      _pesan('Gagal menyimpan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  Future<void> _statusBerikutnya() async {
    final t = _t!;
    final berikut = t.status == StatusCucian.dicuci ? StatusCucian.selesai : StatusCucian.diambil;
    await _jalankan(
      () => _repo.ubahStatus(t.id, berikut),
      'Nota ${t.nota} sekarang ${berikut.label.toLowerCase()}.',
    );
  }

  Future<void> _kirimWhatsApp() async {
    final t = _t!;
    var nomor = (t.noWa ?? '').replaceAll(RegExp(r'\D'), '');
    if (nomor.isEmpty) {
      _pesan('Nomor WhatsApp pelanggan belum diisi. Tambahkan lewat Edit.');
      return;
    }
    if (nomor.startsWith('0')) nomor = '62${nomor.substring(1)}';
    final status = switch (t.status) {
      StatusCucian.dicuci => 'sedang dicuci, perkiraan selesai ${tanggalJam(t.targetSelesaiAt)}',
      StatusCucian.selesai => 'sudah selesai dan siap diambil',
      StatusCucian.diambil => 'sudah diambil. Terima kasih',
    };
    final pesan = 'Halo ${t.namaPelanggan}, ini nota Laundry Isih Express no. ${t.nota}.\n'
        '${t.namaLayanan} ${jumlahText(t.jumlah, t.satuan)} (${t.namaDurasi})\n'
        'Total ${rupiah(t.total)}, ${t.lunas ? 'sudah lunas' : 'belum dibayar'}.\n'
        'Cucian $status.';
    final uri = Uri.parse('https://wa.me/$nomor?text=${Uri.encodeComponent(pesan)}');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _pesan('WhatsApp tidak bisa dibuka di perangkat ini.');
    }
  }

  Future<void> _hapus() async {
    final t = _t!;
    final yakin = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Hapus nota ${t.nota}?', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('Transaksi ${t.namaPelanggan} akan hilang dari riwayat dan tidak bisa dikembalikan.',
                style: const TextStyle(fontSize: 15, height: 1.5, color: Color(0xFF4A5274))),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Warna.merah),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Hapus transaksi'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
          ],
        ),
      ),
    );
    if (yakin != true) return;
    try {
      await _repo.hapusTransaksi(t.id);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      _pesan('Gagal menghapus. Coba lagi.');
    }
  }

  Future<void> _edit() async {
    final hasil = await Navigator.of(context).push<Transaksi>(
      MaterialPageRoute(builder: (_) => FormScreen(transaksi: _t)),
    );
    if (hasil != null) {
      await _muat();
      _pesan('Perubahan disimpan.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail transaksi', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        actions: [
          if (t != null)
            IconButton(tooltip: 'Edit transaksi', onPressed: _edit, icon: const Icon(Icons.edit_outlined, color: Warna.navy)),
        ],
      ),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : t == null
              ? const Center(child: Text('Transaksi tidak ditemukan atau sudah dihapus.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                  children: [
                    _KartuNota(t: t),
                    const SizedBox(height: 10),
                    StatusTimeline(transaksi: t, sekarang: _sekarang),
                    const SizedBox(height: 10),
                    _Rincian(t: t),
                  ],
                ),
      bottomNavigationBar: t == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!t.lunas) ...[
                      OutlinedButton(
                        onPressed: _menyimpan ? null : () => _jalankan(() => _repo.tandaiLunas(t.id), 'Nota ${t.nota} ditandai lunas.'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(44),
                          foregroundColor: Warna.oranye,
                          backgroundColor: const Color(0xFFFFF4EA),
                          side: const BorderSide(color: Color(0xFFE4A46B)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Tandai sudah lunas', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        _TombolIkon(ikon: Icons.chat_bubble_outline, label: 'Kirim nota ke WhatsApp', onTap: _kirimWhatsApp),
                        const SizedBox(width: 10),
                        _TombolIkon(ikon: Icons.delete_outline, label: 'Hapus transaksi', onTap: _hapus, bahaya: true),
                        const SizedBox(width: 10),
                        Expanded(
                          child: t.status == StatusCucian.diambil
                              ? Container(
                                  height: 52,
                                  decoration: BoxDecoration(color: Warna.hijauMuda, borderRadius: BorderRadius.circular(14)),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.check_rounded, color: Warna.hijau),
                                      SizedBox(width: 8),
                                      Text('Sudah diambil',
                                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Warna.hijau)),
                                    ],
                                  ),
                                )
                              : FilledButton(
                                  onPressed: _menyimpan ? null : _statusBerikutnya,
                                  child: Text(t.status == StatusCucian.dicuci ? 'Tandai selesai' : 'Tandai sudah diambil'),
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _KartuNota extends StatelessWidget {
  const _KartuNota({required this.t});

  final Transaksi t;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 104,
              color: Warna.nota,
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Nota', style: TextStyle(fontSize: 11, color: Warna.notaTinta)),
                  Text(t.nota, style: const TextStyle(fontSize: 34, height: 1, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(t.namaPelanggan,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                        ),
                        Lencana.bayar(t),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.phone_outlined, size: 16, color: Color(0xFF4A5274)),
                        const SizedBox(width: 6),
                        Text(t.noWa ?? 'Nomor belum diisi', style: const TextStyle(fontSize: 15, color: Color(0xFF4A5274))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Rincian extends StatelessWidget {
  const _Rincian({required this.t});

  final Transaksi t;

  @override
  Widget build(BuildContext context) {
    final harga = t.biayaTambah > 0
        ? '${rupiah(t.hargaSatuan)} + ${rupiah(t.biayaTambah)} per ${t.satuan}'
        : '${rupiah(t.hargaSatuan)} per ${t.satuan}';
    Widget baris(String label, String nilai) => Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Warna.latar))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 17, color: Warna.redup)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(nilai,
                    textAlign: TextAlign.right, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          baris('Layanan', t.namaLayanan),
          baris(t.satuan == 'kg' ? 'Berat' : 'Jumlah', jumlahText(t.jumlah, t.satuan)),
          baris('Harga', harga),
          baris('Catatan', (t.catatan ?? '').isEmpty ? '-' : t.catatan!),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Row(
              children: [
                const Text('Total', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const Spacer(),
                Text(rupiah(t.total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TombolIkon extends StatelessWidget {
  const _TombolIkon({required this.ikon, required this.label, required this.onTap, this.bahaya = false});

  final IconData ikon;
  final String label;
  final VoidCallback onTap;
  final bool bahaya;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: SizedBox(
        width: 52,
        height: 52,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            backgroundColor: Colors.white,
            foregroundColor: bahaya ? Warna.merah : Warna.tinta,
            side: BorderSide(color: bahaya ? const Color(0xFFE8B8A8) : Warna.garis),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: Icon(ikon, semanticLabel: label),
        ),
      ),
    );
  }
}
