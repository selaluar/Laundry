import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Pengeluaran (prototipe G): catat uang keluar toko dan lihat catatan 7 hari terakhir.
/// Kasir hanya melihat isiannya sendiri; pemilik melihat semua (diatur database).
class PengeluaranScreen extends StatefulWidget {
  const PengeluaranScreen({super.key, required this.staf, this.dalamMenu = false});

  final Staf staf;

  /// true kalau dibuka sebagai menu bawah (kasir): tanpa tombol kembali.
  final bool dalamMenu;

  @override
  State<PengeluaranScreen> createState() => _PengeluaranScreenState();
}

class _PengeluaranScreenState extends State<PengeluaranScreen> {
  final _repo = LaundryRepository();
  final _nominal = TextEditingController();
  final _ket = TextEditingController();

  List<KategoriPengeluaran> _kategori = [];
  List<Pengeluaran> _daftar = [];
  int? _kategoriId;
  bool _kemarin = false;
  bool _coba = false;
  bool _memuat = true;
  bool _menyimpan = false;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _nominal.dispose();
    _ket.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    final sekarang = DateTime.now();
    try {
      final hasil = await Future.wait<Object>([
        _repo.kategoriPengeluaran(),
        _repo.daftarPengeluaran(sekarang.subtract(const Duration(days: 6)), sekarang),
      ]);
      if (!mounted) return;
      setState(() {
        _kategori = hasil[0] as List<KategoriPengeluaran>;
        _daftar = hasil[1] as List<Pengeluaran>;
        _galat = null;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galat = 'Gagal memuat pengeluaran. Periksa internet, lalu tarik layar ke bawah.';
        _memuat = false;
      });
    }
  }

  int get _angka => int.tryParse(_nominal.text.replaceAll(RegExp(r'\D'), '')) ?? 0;

  KategoriPengeluaran? get _kat {
    for (final k in _kategori) {
      if (k.id == _kategoriId) return k;
    }
    return null;
  }

  String? get _galatKategori => _coba && _kategoriId == null ? 'Pilih kategori pengeluaran.' : null;

  String? get _galatNominal {
    if (!_coba) return null;
    if (_angka <= 0) return 'Nominal wajib diisi dan lebih dari Rp0.';
    if (_angka > 50000000) return 'Nominal terlalu besar. Periksa lagi jumlah angka nolnya.';
    return null;
  }

  void _pesan(String teks, {Future<void> Function()? urungkan}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(teks),
        action: urungkan == null ? null : SnackBarAction(label: 'Urungkan', onPressed: () => urungkan()),
      ));
  }

  Future<void> _simpan() async {
    setState(() => _coba = true);
    if (_galatKategori != null || _galatNominal != null) return;
    setState(() => _menyimpan = true);
    final sekarang = DateTime.now();
    final tanggal = _kemarin ? sekarang.subtract(const Duration(days: 1)) : sekarang;
    final nominal = _angka;
    try {
      await _repo.tambahPengeluaran(
        kategoriId: _kategoriId!,
        nominal: nominal,
        tanggal: tanggal,
        keterangan: _ket.text,
      );
      if (!mounted) return;
      setState(() {
        _kategoriId = null;
        _kemarin = false;
        _coba = false;
        _nominal.clear();
        _ket.clear();
      });
      FocusScope.of(context).unfocus();
      await _muat();
      _pesan('Pengeluaran ${rupiah(nominal)} berhasil dicatat.');
    } on PostgrestException catch (e) {
      _pesan('Gagal menyimpan: ${e.message}');
    } catch (_) {
      _pesan('Gagal menyimpan. Periksa internet, lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  Future<void> _batalkan(Pengeluaran p) async {
    final c = TextEditingController();
    final alasan = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Batalkan pengeluaran ${rupiah(p.nominal)}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Catatan tetap tersimpan di riwayat, tetapi tidak dihitung di laporan.',
                style: TextStyle(height: 1.5)),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Alasan batal', hintText: 'mis. salah nominal'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kembali')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Batalkan')),
        ],
      ),
    );
    c.dispose();
    if (alasan == null) return;
    if (alasan.length < 3) {
      _pesan('Alasan batal wajib diisi (minimal 3 huruf).');
      return;
    }
    try {
      await _repo.batalkanPengeluaran(p.id, alasan);
      await _muat();
      _pesan('Pengeluaran dibatalkan.');
    } catch (_) {
      _pesan('Gagal membatalkan. Coba lagi.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sekarang = DateTime.now();
    final hariIni = _daftar.where((p) => hariSama(p.tanggalAt, sekarang) && p.termasukBiaya);
    final totalHariIni = hariIni.fold<int>(0, (a, p) => a + p.nominal);
    final siapa = widget.staf.pemilik ? 'semua staf' : 'isianmu';

    final isi = RefreshIndicator(
      onRefresh: _muat,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _formulir(),
          const SizedBox(height: 20),
          Text('Catatan 7 hari terakhir ($siapa)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (_memuat)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (_galat != null)
            Text(_galat!, style: const TextStyle(fontSize: 14, color: Warna.merah))
          else if (_daftar.isEmpty)
            const Text('Belum ada pengeluaran dalam 7 hari terakhir.',
                style: TextStyle(fontSize: 14, color: Warna.redup))
          else
            for (final p in _daftar) ...[
              _BarisPengeluaran(p: p, sekarang: sekarang, onBatal: () => _batalkan(p)),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );

    if (widget.dalamMenu) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Warna.navy,
            padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Pengeluaran',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 2),
                Text('Hari ini ${rupiah(totalHariIni)} · dicatat atas namamu',
                    style: const TextStyle(fontSize: 13, color: Warna.teksNavy)),
              ],
            ),
          ),
          Expanded(child: isi),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pengeluaran'),
            Text('Hari ini ${rupiah(totalHariIni)}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Warna.teksNavy)),
          ],
        ),
      ),
      body: isi,
    );
  }

  Widget _formulir() {
    final kat = _kat;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Catat pengeluaran', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          const Text('Kategori', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (_kategori.isEmpty && _memuat)
            const SizedBox(height: 40, child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in _kategori)
                  ChoiceChip(
                    label: Text(k.nama),
                    selected: _kategoriId == k.id,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _kategoriId = k.id),
                    selectedColor: Warna.navy,
                    backgroundColor: Colors.white,
                    side: BorderSide(color: _kategoriId == k.id ? Warna.navy : const Color(0xFFC7D3E3), width: 1.5),
                    labelStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _kategoriId == k.id ? Colors.white : Warna.biruTinta,
                    ),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
          if (kat != null && !kat.termasukBiaya) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Warna.biruMuda, borderRadius: BorderRadius.circular(8)),
              child: const Text('Kategori ini tercatat sebagai uang keluar dari laci, tetapi tidak mengurangi laba.',
                  style: TextStyle(fontSize: 12, color: Warna.biruTinta)),
            ),
          ],
          if (_galatKategori != null) ...[
            const SizedBox(height: 6),
            Text(_galatKategori!, style: const TextStyle(fontSize: 13, color: Warna.merah, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 14),
          const Text('Nominal', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: _nominal,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, _FormatRibuan()],
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            decoration: InputDecoration(prefixText: 'Rp ', hintText: '0', errorText: _galatNominal),
          ),
          const SizedBox(height: 14),
          const Text('Tanggal', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _Opsi(label: 'Hari ini', dipilih: !_kemarin, onTap: () => setState(() => _kemarin = false))),
              const SizedBox(width: 8),
              Expanded(child: _Opsi(label: 'Kemarin', dipilih: _kemarin, onTap: () => setState(() => _kemarin = true))),
            ],
          ),
          if (_kemarin) ...[
            const SizedBox(height: 6),
            const Text('Akan ditandai "diisi terlambat" di laporan pemilik.',
                style: TextStyle(fontSize: 12, color: Warna.oranye)),
          ],
          const SizedBox(height: 14),
          const Text('Keterangan (opsional)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: _ket,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'mis. deterjen 5 kg'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _menyimpan ? null : _simpan,
            child: Text(_menyimpan ? 'Menyimpan…' : 'Simpan pengeluaran'),
          ),
        ],
      ),
    );
  }
}

/// Mengubah "85000" menjadi "85.000" saat diketik.
class _FormatRibuan extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue lama, TextEditingValue baru) {
    final angka = baru.text.replaceAll(RegExp(r'\D'), '');
    if (angka.isEmpty) return const TextEditingValue(text: '');
    final n = int.tryParse(angka);
    if (n == null) return lama;
    final teks = rupiah(n).replaceFirst('Rp', '');
    return TextEditingValue(text: teks, selection: TextSelection.collapsed(offset: teks.length));
  }
}

class _Opsi extends StatelessWidget {
  const _Opsi({required this.label, required this.dipilih, required this.onTap});

  final String label;
  final bool dipilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: dipilih,
        child: Material(
          color: dipilih ? Warna.biruMuda : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: dipilih ? Warna.navy : Warna.garis, width: 1.5),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Container(
              height: 44,
              alignment: Alignment.center,
              child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      );
}

class _BarisPengeluaran extends StatelessWidget {
  const _BarisPengeluaran({required this.p, required this.sekarang, required this.onBatal});

  final Pengeluaran p;
  final DateTime sekarang;
  final VoidCallback onBatal;

  @override
  Widget build(BuildContext context) {
    final info = [
      waktuRelatif(p.tanggalAt, sekarang),
      if (p.diisiTerlambat) 'diisi terlambat',
      if (!p.termasukBiaya) 'bukan biaya',
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Warna.garisTipis),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.kategori, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                if ((p.keterangan ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(p.keterangan!, style: const TextStyle(fontSize: 13, color: Warna.redup)),
                ],
                const SizedBox(height: 2),
                Text(info, style: const TextStyle(fontSize: 12, color: Warna.redup)),
              ],
            ),
          ),
          Text(rupiah(p.nominal),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: p.termasukBiaya ? Warna.merah : Warna.redup,
              )),
          IconButton(
            tooltip: 'Batalkan pengeluaran ini',
            onPressed: onBatal,
            icon: const Icon(Icons.more_vert_rounded, color: Warna.redup),
          ),
        ],
      ),
    );
  }
}
