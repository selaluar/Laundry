import 'package:flutter/material.dart';

import '../data/laundry_repository.dart';
import '../data/struk_printer.dart';
import '../theme.dart';

/// Pengaturan printer struk: nyalakan / matikan, pilih printer Bluetooth,
/// ukuran kertas, cetak otomatis, dan tes cetak.
class PrinterScreen extends StatefulWidget {
  const PrinterScreen({super.key});

  @override
  State<PrinterScreen> createState() => _PrinterScreenState();
}

class _PrinterScreenState extends State<PrinterScreen> {
  PengaturanPrinter _p = const PengaturanPrinter();
  List<PrinterBluetooth> _daftar = [];
  bool _memuat = true;
  bool _mencari = false;
  bool _mencetak = false;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _awal();
  }

  Future<void> _awal() async {
    final p = await StrukPrinter.muat();
    if (!mounted) return;
    setState(() {
      _p = p;
      _memuat = false;
    });
    if (p.aktif) _cari();
  }

  Future<void> _ubah(PengaturanPrinter baru) async {
    setState(() => _p = baru);
    await StrukPrinter.simpan(baru);
  }

  Future<void> _gantiAktif(bool aktif) async {
    await _ubah(_p.salin(aktif: aktif));
    if (aktif && _daftar.isEmpty) _cari();
  }

  Future<void> _cari() async {
    if (!StrukPrinter.didukung) {
      setState(() => _galat = 'Cetak struk hanya bisa dari aplikasi Android. Pasang APK-nya di HP untuk memakai fitur ini.');
      return;
    }
    setState(() {
      _mencari = true;
      _galat = null;
    });
    final galat = await StrukPrinter.siapkan();
    if (galat != null) {
      if (mounted) {
        setState(() {
          _galat = galat;
          _mencari = false;
        });
      }
      return;
    }
    try {
      final daftar = await StrukPrinter.daftarPrinter();
      if (!mounted) return;
      setState(() {
        _daftar = daftar;
        _mencari = false;
        if (daftar.isEmpty) {
          _galat = 'Belum ada perangkat Bluetooth yang dipasangkan. Nyalakan printer, buka Pengaturan HP → Bluetooth, '
              'pasangkan printer (PIN biasanya 0000 atau 1234), lalu ketuk "Cari ulang".';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _galat = 'Gagal membaca daftar Bluetooth. Coba lagi.';
          _mencari = false;
        });
      }
    }
  }

  Future<void> _tes() async {
    setState(() => _mencetak = true);
    final toko = await LaundryRepository().pengaturanToko().catchError((_) => null);
    final galat = await StrukPrinter.kirim(StrukPrinter.tes(toko, kertas: _p.kertas), _p);
    if (!mounted) return;
    setState(() => _mencetak = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(galat ?? 'Struk percobaan terkirim ke ${_p.nama ?? 'printer'}.')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('Printer struk')),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _Kartu(
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    value: _p.aktif,
                    onChanged: _gantiAktif,
                    activeTrackColor: Warna.navy,
                    title: const Text('Cetak struk', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      _p.aktif
                          ? 'Aktif. Tombol cetak muncul di halaman detail nota.'
                          : 'Nonaktif. Nota hanya dikirim lewat WhatsApp.',
                      style: const TextStyle(fontSize: 13, color: Warna.redup),
                    ),
                  ),
                ),
                if (!StrukPrinter.didukung) ...[
                  const SizedBox(height: 12),
                  const _Catatan(
                    'Kamu sedang membuka versi browser. Printer Bluetooth hanya bisa dipakai dari aplikasi Android. '
                    'Pengaturan di sini tersimpan per perangkat.',
                  ),
                ],
                if (_p.aktif) ...[
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Pilih printer', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                      TextButton.icon(
                        onPressed: _mencari ? null : _cari,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(_mencari ? 'Mencari…' : 'Cari ulang'),
                      ),
                    ],
                  ),
                  const Text('Printer harus sudah dipasangkan (pair) di pengaturan Bluetooth HP.',
                      style: TextStyle(fontSize: 13, color: Warna.redup)),
                  const SizedBox(height: 8),
                  if (_galat != null) ...[
                    _Catatan(_galat!, peringatan: true),
                    const SizedBox(height: 8),
                  ],
                  if (_mencari)
                    const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
                  else
                    _Kartu(
                      child: Column(
                        children: [
                          if (_daftar.isEmpty && (_p.mac ?? '').isNotEmpty)
                            ListTile(
                              leading: const Icon(Icons.print_rounded, color: Warna.navy),
                              title: Text(_p.nama ?? _p.mac!),
                              subtitle: const Text('Printer tersimpan'),
                              trailing: const Icon(Icons.check_circle_rounded, color: Warna.hijau),
                            ),
                          for (final (i, b) in _daftar.indexed) ...[
                            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: Warna.pemisah),
                            ListTile(
                              leading: Icon(Icons.print_outlined, color: b.mac == _p.mac ? Warna.navy : Warna.redup),
                              title: Text(b.nama.isEmpty ? 'Tanpa nama' : b.nama,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text(b.mac, style: const TextStyle(fontSize: 12, color: Warna.redup)),
                              trailing: b.mac == _p.mac
                                  ? const Icon(Icons.check_circle_rounded, color: Warna.hijau)
                                  : const Icon(Icons.radio_button_unchecked_rounded, color: Warna.redup),
                              onTap: () => _ubah(_p.salin(mac: b.mac, nama: b.nama.isEmpty ? b.mac : b.nama)),
                            ),
                          ],
                          if (_daftar.isEmpty && (_p.mac ?? '').isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text('Belum ada printer dipilih.', style: TextStyle(color: Warna.redup)),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                  const Text('Ukuran kertas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 58, label: Text('58 mm')),
                      ButtonSegment(value: 80, label: Text('80 mm')),
                    ],
                    selected: {_p.kertas},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => _ubah(_p.salin(kertas: v.first)),
                  ),
                  const SizedBox(height: 6),
                  const Text('Kebanyakan printer kecil (portable) memakai 58 mm.',
                      style: TextStyle(fontSize: 12, color: Warna.redup)),
                  const SizedBox(height: 20),
                  _Kartu(
                    child: SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      value: _p.otomatis,
                      onChanged: (v) => _ubah(_p.salin(otomatis: v)),
                      activeTrackColor: Warna.navy,
                      title: const Text('Cetak otomatis', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      subtitle: const Text('Langsung cetak struk setiap kali transaksi baru disimpan.',
                          style: TextStyle(fontSize: 13, color: Warna.redup)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: _p.siap && !_mencetak ? _tes : null,
                    icon: const Icon(Icons.receipt_long_outlined),
                    label: Text(_mencetak ? 'Mencetak…' : 'Tes cetak'),
                  ),
                ],
              ],
            ),
    );
  }
}

class _Kartu extends StatelessWidget {
  const _Kartu({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
}

class _Catatan extends StatelessWidget {
  const _Catatan(this.teks, {this.peringatan = false});

  final String teks;
  final bool peringatan;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: peringatan ? Warna.oranyeLatar : Warna.biruMuda,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: peringatan ? Warna.oranyeMuda : Warna.biruPilih),
        ),
        child: Text(teks,
            style: TextStyle(fontSize: 13, height: 1.45, color: peringatan ? Warna.oranye : Warna.biruTinta)),
      );
}
