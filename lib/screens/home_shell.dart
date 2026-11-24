import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import 'beranda_screen.dart';
import 'detail_screen.dart';
import 'form_screen.dart';
import 'kelola_layanan_screen.dart';
import 'riwayat_screen.dart';
import 'staf_screen.dart';

/// Kerangka utama dengan menu bawah: Beranda, Nota baru (tombol tengah), Daftar nota.
/// Ikon menu selalu disertai teks supaya mudah dikenali.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.staf});

  /// Akun yang sedang login (dipakai untuk menu khusus pemilik).
  final Staf staf;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  /// Saringan awal Daftar nota, diatur dari Beranda (misal kartu "Siap diambil").
  final _filterDaftar = ValueNotifier<String>('semua');

  @override
  void dispose() {
    _filterDaftar.dispose();
    super.dispose();
  }

  /// Buka formulir nota baru, lalu tampilkan detailnya setelah disimpan
  /// beserta tawaran mengirim rincian biaya ke WhatsApp pelanggan.
  Future<void> bukaNotaBaru(BuildContext context) async {
    final hasil = await Navigator.of(context).push<Transaksi>(
      MaterialPageRoute(builder: (_) => const FormScreen()),
    );
    if (hasil != null && context.mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => DetailScreen(id: hasil.id, tawarkanKonfirmasi: true)),
      );
    }
  }

  void _keDaftar(String filter) {
    _filterDaftar.value = filter;
    setState(() => _tab = 1);
  }

  @override
  Widget build(BuildContext context) {
    final halaman = [
      BerandaScreen(
        onNotaBaru: () => bukaNotaBaru(context),
        onLihatDaftar: _keDaftar,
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
      RiwayatScreen(filter: _filterDaftar),
    ];

    return Scaffold(
      body: IndexedStack(index: _tab, children: halaman),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Warna.garisTipis)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Row(
              children: [
                _ItemMenu(
                  label: 'Beranda',
                  ikon: Icons.home_outlined,
                  ikonAktif: Icons.home_rounded,
                  aktif: _tab == 0,
                  onTap: () => setState(() => _tab = 0),
                ),
                _ItemMenu(
                  label: 'Nota baru',
                  ikon: Icons.add_rounded,
                  utama: true,
                  onTap: () => bukaNotaBaru(context),
                ),
                _ItemMenu(
                  label: 'Daftar nota',
                  ikon: Icons.format_list_bulleted_rounded,
                  aktif: _tab == 1,
                  onTap: () => _keDaftar('semua'),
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

  /// Tombol tengah yang menonjol (Nota baru).
  final bool utama;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final warna = (aktif || utama) ? Warna.biruTinta : Warna.redup;
    final Widget penanda = utama
        ? Container(
            width: 56,
            height: 36,
            decoration: BoxDecoration(
              color: Warna.navy,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Color(0x330B5CAD), blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Icon(ikon, color: Colors.white, size: 24),
          )
        : AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 56,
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
          // tinggi mengikuti isi (tidak dipatok) supaya tidak terpotong
          // walau ukuran huruf HP diperbesar
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                penanda,
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: warna),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
