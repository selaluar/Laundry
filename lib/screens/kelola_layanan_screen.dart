import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Khusus pemilik: ubah harga, tambah layanan baru, dan sembunyikan layanan.
/// Di formulir nota, layanan aktif tampil berkelompok (Kiloan, Perlengkapan
/// rumah, Barang khusus) sesuai kelompok yang dipilih di sini.
class KelolaLayananScreen extends StatefulWidget {
  const KelolaLayananScreen({super.key});

  @override
  State<KelolaLayananScreen> createState() => _KelolaLayananScreenState();
}

class _KelolaLayananScreenState extends State<KelolaLayananScreen> {
  final _repo = LaundryRepository();
  List<Layanan> _layanan = [];
  List<Durasi> _durasi = [];
  bool _memuat = true;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final hasil = await Future.wait([_repo.daftarLayanan(semua: true), _repo.daftarDurasi(semua: true)]);
      if (!mounted) return;
      setState(() {
        _layanan = hasil[0] as List<Layanan>;
        _durasi = hasil[1] as List<Durasi>;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _memuat = false);
      _pesan('Gagal memuat daftar layanan.');
    }
  }

  void _pesan(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));
  }

  Future<void> _ubahLayanan([Layanan? x]) async {
    final simpan = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _FormLayanan(
        layanan: x,
        urutanBaru: _layanan.isEmpty ? 1 : _layanan.map((e) => e.urutan).reduce((a, b) => a > b ? a : b) + 1,
      ),
    );
    if (simpan == true) {
      _pesan(x == null ? 'Layanan baru ditambahkan.' : 'Perubahan disimpan.');
      await _muat();
    }
  }

  Future<void> _ubahDurasi([Durasi? x]) async {
    final simpan = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _FormDurasi(
        durasi: x,
        urutanBaru: _durasi.isEmpty ? 1 : _durasi.map((e) => e.urutan).reduce((a, b) => a > b ? a : b) + 1,
      ),
    );
    if (simpan == true) {
      _pesan(x == null ? 'Lama pengerjaan baru ditambahkan.' : 'Perubahan disimpan.');
      await _muat();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Layanan & harga', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _ubahLayanan(),
        backgroundColor: Warna.nota,
        foregroundColor: Warna.tinta,
        icon: const Icon(Icons.add),
        label: const Text('Layanan baru', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _muat,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 96),
                children: [
                  const _Judul('Layanan'),
                  const Text(
                    'Layanan aktif tampil di formulir nota, dikelompokkan menurut jenisnya. '
                    'Ketuk layanan untuk mengubah harga atau kelompoknya.',
                    style: TextStyle(fontSize: 13, height: 1.5, color: Warna.redup),
                  ),
                  const SizedBox(height: 10),
                  for (final x in _layanan)
                    _Baris(
                      judul: x.nama,
                      keterangan: '${rupiah(x.harga)} per ${x.satuan} · ${x.namaKelompok}',
                      label: x.aktif ? null : 'Disembunyikan',
                      redup: !x.aktif,
                      onTap: () => _ubahLayanan(x),
                    ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(child: _Judul('Lama pengerjaan')),
                      TextButton.icon(
                        onPressed: () => _ubahDurasi(),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah'),
                      ),
                    ],
                  ),
                  for (final x in _durasi)
                    _Baris(
                      judul: '${x.nama} (${x.lama})',
                      keterangan: x.biayaTambah > 0 ? 'Tambah ${rupiah(x.biayaTambah)} per satuan' : 'Tanpa biaya tambahan',
                      label: x.aktif ? null : 'Disembunyikan',
                      redup: !x.aktif,
                      onTap: () => _ubahDurasi(x),
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    'Mengubah harga hanya berlaku untuk nota baru. Nota lama tetap memakai harga saat nota dibuat.',
                    style: TextStyle(fontSize: 13, height: 1.5, color: Warna.redup),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Judul extends StatelessWidget {
  const _Judul(this.t);

  final String t;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );
}

class _Baris extends StatelessWidget {
  const _Baris({required this.judul, required this.keterangan, required this.onTap, this.label, this.redup = false});

  final String judul;
  final String keterangan;
  final String? label;
  final bool redup;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onTap: onTap,
          title: Text(judul,
              style: TextStyle(fontWeight: FontWeight.w700, color: redup ? Warna.redup : Warna.tinta)),
          subtitle: Text(keterangan),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (label != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: redup ? Warna.abuMuda : Warna.biruMuda,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(label!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: redup ? Warna.abuTinta : Warna.navy,
                      )),
                ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: Warna.redup),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bagian bawah formulir: judul, isian, pesan galat, tombol simpan.
class _KerangkaForm extends StatelessWidget {
  const _KerangkaForm({
    required this.judul,
    required this.isian,
    required this.galat,
    required this.memuat,
    required this.onSimpan,
  });

  final String judul;
  final List<Widget> isian;
  final String? galat;
  final bool memuat;
  final VoidCallback onSimpan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(judul, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ...isian,
            if (galat != null) ...[
              const SizedBox(height: 10),
              Text(galat!, style: const TextStyle(color: Warna.merah, fontSize: 14)),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: memuat ? null : onSimpan,
              child: memuat
                  ? const SizedBox(
                      width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _label(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 14),
      child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    );

int? _angka(String s) => int.tryParse(s.replaceAll(RegExp(r'\D'), ''));

class _FormLayanan extends StatefulWidget {
  const _FormLayanan({required this.layanan, required this.urutanBaru});

  final Layanan? layanan;
  final int urutanBaru;

  @override
  State<_FormLayanan> createState() => _FormLayananState();
}

class _FormLayananState extends State<_FormLayanan> {
  final _repo = LaundryRepository();
  late final _nama = TextEditingController(text: widget.layanan?.nama ?? '');
  late final _harga = TextEditingController(text: widget.layanan == null ? '' : '${widget.layanan!.harga}');
  late String _satuan = widget.layanan?.satuan ?? 'kg';
  late String _kelompok = widget.layanan?.kelompok ?? 'kiloan';
  late bool _aktif = widget.layanan?.aktif ?? true;
  late bool _express = widget.layanan?.bolehExpress ?? false;
  bool _memuat = false;
  String? _galat;

  @override
  void dispose() {
    _nama.dispose();
    _harga.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    final nama = _nama.text.trim();
    final harga = _angka(_harga.text);
    if (nama.isEmpty) {
      setState(() => _galat = 'Isi nama layanan, misal: Cuci sepatu.');
      return;
    }
    if (harga == null || harga <= 0) {
      setState(() => _galat = 'Isi harga dalam rupiah, misal: 25000.');
      return;
    }
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      await _repo.simpanLayanan(
        id: widget.layanan?.id,
        nama: nama,
        harga: harga,
        satuan: _satuan,
        kelompok: _kelompok,
        aktif: _aktif,
        bolehExpress: _express,
        urutan: widget.layanan == null ? widget.urutanBaru : null,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _galat = 'Gagal menyimpan. Hanya akun pemilik yang bisa mengubah layanan.');
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final baru = widget.layanan == null;
    return _KerangkaForm(
      judul: baru ? 'Layanan baru' : 'Ubah layanan',
      galat: _galat,
      memuat: _memuat,
      onSimpan: _simpan,
      isian: [
        _label('Nama layanan'),
        TextField(
          controller: _nama,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Misal: Cuci sepatu, Cuci semprot jok'),
        ),
        _label('Harga (Rp)'),
        TextField(
          controller: _harga,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(prefixText: 'Rp ', hintText: '25000'),
        ),
        _label('Dihitung per'),
        Wrap(
          spacing: 8,
          children: [
            for (final s in Layanan.pilihanSatuan)
              ChoiceChip(
                label: Text(s),
                selected: _satuan == s,
                showCheckmark: false,
                selectedColor: Warna.navy,
                labelStyle: TextStyle(color: _satuan == s ? Colors.white : Warna.tinta),
                onSelected: (_) => setState(() => _satuan = s),
              ),
          ],
        ),
        _label('Kelompok'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in Layanan.pilihanKelompok.entries)
              ChoiceChip(
                label: Text(k.value),
                selected: _kelompok == k.key,
                showCheckmark: false,
                selectedColor: Warna.navy,
                labelStyle: TextStyle(color: _kelompok == k.key ? Colors.white : Warna.tinta),
                onSelected: (_) => setState(() => _kelompok = k.key),
              ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bisa express'),
          subtitle: const Text('Pilihan Express (biaya tambah per satuan) muncul saat transaksi layanan ini.'),
          value: _express,
          onChanged: (v) => setState(() => _express = v),
        ),
        if (!baru) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tampilkan di formulir'),
            subtitle: const Text('Matikan untuk menyembunyikan layanan tanpa menghapus riwayat.'),
            value: _aktif,
            onChanged: (v) => setState(() => _aktif = v),
          ),
        ],
      ],
    );
  }
}

class _FormDurasi extends StatefulWidget {
  const _FormDurasi({required this.durasi, required this.urutanBaru});

  final Durasi? durasi;
  final int urutanBaru;

  @override
  State<_FormDurasi> createState() => _FormDurasiState();
}

class _FormDurasiState extends State<_FormDurasi> {
  final _repo = LaundryRepository();
  late final _nama = TextEditingController(text: widget.durasi?.nama ?? '');
  late final _jam = TextEditingController(text: widget.durasi == null ? '' : '${widget.durasi!.jam}');
  late final _biaya = TextEditingController(text: widget.durasi == null ? '0' : '${widget.durasi!.biayaTambah}');
  late bool _aktif = widget.durasi?.aktif ?? true;
  bool _memuat = false;
  String? _galat;

  @override
  void dispose() {
    _nama.dispose();
    _jam.dispose();
    _biaya.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    final nama = _nama.text.trim();
    final jam = _angka(_jam.text);
    final biaya = _angka(_biaya.text) ?? 0;
    if (nama.isEmpty) {
      setState(() => _galat = 'Isi nama, misal: Express.');
      return;
    }
    if (jam == null || jam <= 0) {
      setState(() => _galat = 'Isi lama pengerjaan dalam jam, misal 24 untuk 1 hari.');
      return;
    }
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      await _repo.simpanDurasi(
        id: widget.durasi?.id,
        nama: nama,
        jam: jam,
        biayaTambah: biaya,
        aktif: _aktif,
        urutan: widget.durasi == null ? widget.urutanBaru : null,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _galat = 'Gagal menyimpan. Hanya akun pemilik yang bisa mengubah ini.');
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _KerangkaForm(
      judul: widget.durasi == null ? 'Lama pengerjaan baru' : 'Ubah lama pengerjaan',
      galat: _galat,
      memuat: _memuat,
      onSimpan: _simpan,
      isian: [
        _label('Nama'),
        TextField(controller: _nama, decoration: const InputDecoration(hintText: 'Misal: Express')),
        _label('Lama pengerjaan (jam)'),
        TextField(
          controller: _jam,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(hintText: '48 = 2 hari, 24 = 1 hari', suffixText: 'jam'),
        ),
        _label('Biaya tambahan per satuan (Rp)'),
        TextField(
          controller: _biaya,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(prefixText: 'Rp '),
        ),
        if (widget.durasi != null) ...[
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tampilkan di formulir'),
            value: _aktif,
            onChanged: (v) => setState(() => _aktif = v),
          ),
        ],
      ],
    );
  }
}
