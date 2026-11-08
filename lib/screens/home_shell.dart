import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import 'beranda_screen.dart';
import 'detail_screen.dart';
import 'form_screen.dart';
import 'kelola_layanan_screen.dart';
import 'riwayat_screen.dart';
import 'staf_screen.dart';

/// Kerangka utama dengan menu bawah: Beranda, Riwayat, Pelanggan, Laporan.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.staf});

  /// Akun yang sedang login (dipakai untuk menu khusus pemilik).
  final Staf staf;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  /// Buka form transaksi baru, lalu langsung tampilkan detailnya setelah disimpan.
  Future<void> bukaTransaksiBaru(BuildContext context) async {
    final hasil = await Navigator.of(context).push<Transaksi>(
      MaterialPageRoute(builder: (_) => const FormScreen()),
    );
    if (hasil != null && context.mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => DetailScreen(id: hasil.id, tawarkanKonfirmasi: true)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final halaman = [
      BerandaScreen(
        onTransaksiBaru: () => bukaTransaksiBaru(context),
        onLihatSemua: () => setState(() => _tab = 1),
        staf: widget.staf,
        onKelolaStaf: widget.staf.pemilik
            ? () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => StafScreen(saya: widget.staf)),
                )
            : null,
        onKelolaLayanan: widget.staf.pemilik
            ? () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const KelolaLayananScreen()),
                )
            : null,
      ),
      RiwayatScreen(onTransaksiBaru: () => bukaTransaksiBaru(context)),
      const _SegeraHadir(judul: 'Pelanggan'),
      const _SegeraHadir(judul: 'Laporan'),
    ];

    return Scaffold(
      body: IndexedStack(index: _tab, children: halaman),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        backgroundColor: Colors.white,
        indicatorColor: Warna.biruMuda,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Beranda'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Riwayat'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Pelanggan'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Laporan'),
        ],
      ),
    );
  }
}

class _SegeraHadir extends StatelessWidget {
  const _SegeraHadir({required this.judul});

  final String judul;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(judul, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            const Text('Halaman ini akan dibuat di tahap berikutnya.',
                style: TextStyle(fontSize: 15, color: Warna.redup)),
          ],
        ),
      ),
    );
  }
}
