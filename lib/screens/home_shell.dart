import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import 'beranda_screen.dart';
import 'detail_screen.dart';
import 'form_screen.dart';
import 'laporan_screen.dart';
import 'pelanggan_screen.dart';
import 'pengaturan_screen.dart';
import 'pengeluaran_screen.dart';
import 'riwayat_screen.dart';

/// Kerangka utama dengan menu bawah (sesuai prototipe Navy Blue):
///
/// - Pemilik: Beranda, Pesanan, Transaksi (tombol tengah), Pelanggan, Riwayat
/// - Kasir  : Beranda, Pesanan, Transaksi (tombol tengah), Pelanggan, Pengeluaran
///
/// Kasir tidak punya menu Riwayat karena laporan keuangan hanya untuk pemilik.
/// Ikon menu selalu disertai teks supaya mudah dikenali.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.staf});

  /// Akun yang sedang login.
  final Staf staf;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// 0 Beranda, 1 Pesanan, 2 Pelanggan, 3 Riwayat (pemilik) / Pengeluaran (kasir)
  int _tab = 0;

  /// Saringan awal daftar pesanan, diatur dari Beranda (misal kartu "Siap diambil").
  final _filterDaftar = ValueNotifier<String>('semua');

  bool get _pemilik => widget.staf.pemilik;

  @override
  void dispose() {
    _filterDaftar.dispose();
    super.dispose();
  }

  /// Buka formulir transaksi baru, lalu tampilkan detailnya setelah disimpan
  /// beserta tawaran mengirim nota ke WhatsApp pelanggan.
  Future<void> _bukaTransaksiBaru() async {
    final hasil = await Navigator.of(context).push<Transaksi>(
      MaterialPageRoute(builder: (_) => const FormScreen()),
    );
    if (hasil != null && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => DetailScreen(id: hasil.id, tawarkanKonfirmasi: true)),
      );
    }
  }

  void _kePesanan(String filter) {
    _filterDaftar.value = filter;
    setState(() => _tab = 1);
  }

  void _bukaPengaturan() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => PengaturanScreen(staf: widget.staf)));
  }

  void _bukaPengeluaran() {
    if (!_pemilik) {
      setState(() => _tab = 3);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => PengeluaranScreen(staf: widget.staf)));
  }

  void _bukaRiwayat() {
    if (_pemilik) setState(() => _tab = 3);
  }

  @override
  Widget build(BuildContext context) {
    final halaman = [
      BerandaScreen(
        staf: widget.staf,
        onTransaksiBaru: _bukaTransaksiBaru,
        onLihatPesanan: _kePesanan,
        onPengeluaran: _bukaPengeluaran,
        onRiwayat: _pemilik ? _bukaRiwayat : null,
        onPengaturan: _bukaPengaturan,
      ),
      RiwayatScreen(filter: _filterDaftar, onPengaturan: _bukaPengaturan),
      PelangganScreen(onTransaksiBaru: _bukaTransaksiBaru),
      if (_pemilik)
        const LaporanScreen()
      else
        PengeluaranScreen(staf: widget.staf, dalamMenu: true),
    ];

    return Scaffold(
      body: IndexedStack(index: _tab, children: halaman),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFDDE5EF))),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _ItemMenu(
                  label: 'Beranda',
                  ikon: Icons.home_outlined,
                  ikonAktif: Icons.home_rounded,
                  aktif: _tab == 0,
                  onTap: () => setState(() => _tab = 0),
                ),
                _ItemMenu(
                  label: 'Pesanan',
                  ikon: Icons.assignment_outlined,
                  ikonAktif: Icons.assignment_rounded,
                  aktif: _tab == 1,
                  onTap: () => _kePesanan('semua'),
                ),
                _ItemMenu(
                  label: 'Transaksi',
                  ikon: Icons.add_rounded,
                  utama: true,
                  onTap: _bukaTransaksiBaru,
                ),
                _ItemMenu(
                  label: 'Pelanggan',
                  ikon: Icons.people_outline_rounded,
                  ikonAktif: Icons.people_rounded,
                  aktif: _tab == 2,
                  onTap: () => setState(() => _tab = 2),
                ),
                _ItemMenu(
                  label: _pemilik ? 'Riwayat' : 'Pengeluaran',
                  ikon: _pemilik ? Icons.history_rounded : Icons.receipt_long_outlined,
                  ikonAktif: _pemilik ? Icons.history_rounded : Icons.receipt_long_rounded,
                  aktif: _tab == 3,
                  onTap: () => setState(() => _tab = 3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemMenu extends StatelessWidget {
  const _ItemMenu({
    required this.label,
    required this.ikon,
    required this.onTap,
    this.ikonAktif,
    this.aktif = false,
    this.utama = false,
  });

  final String label;
  final IconData ikon;
  final IconData? ikonAktif;
  final bool aktif;

  /// Tombol tengah (Transaksi): navy pekat, tetap rata di dalam menu.
  final bool utama;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final warna = (aktif || utama) ? Warna.navy : Warna.redup;
    final Widget penanda = utama
        ? Container(
            width: 56,
            height: 32,
            decoration: BoxDecoration(color: Warna.navy, borderRadius: BorderRadius.circular(10)),
            child: Icon(ikon, color: Colors.white, size: 22),
          )
        : AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 52,
            height: 32,
            decoration: BoxDecoration(
              color: aktif ? Warna.biruMuda : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Icon(aktif ? (ikonAktif ?? ikon) : ikon, color: warna, size: 22),
          );
    return Expanded(
      child: Semantics(
        button: true,
        selected: aktif,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                penanda,
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: (aktif || utama) ? FontWeight.w700 : FontWeight.w600,
                    color: warna,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
