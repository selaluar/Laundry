import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/nota_tile.dart';
import 'detail_screen.dart';
import 'form_screen.dart';

/// Data pelanggan (prototipe D): cari, tambah, ubah, dan arsipkan pelanggan.
/// Pelanggan tidak dihapus supaya riwayat notanya tetap utuh.
class PelangganScreen extends StatefulWidget {
  const PelangganScreen({super.key, required this.onTransaksiBaru});

  /// Membuka formulir transaksi kosong (dipakai saat daftar masih kosong).
  final Future<void> Function() onTransaksiBaru;

  @override
  State<PelangganScreen> createState() => _PelangganScreenState();
}

class _PelangganScreenState extends State<PelangganScreen> {
  final _repo = LaundryRepository();
  final _cari = TextEditingController();
  Timer? _jeda;
  List<Pelanggan> _data = [];
  bool _arsip = false;
  bool _memuat = true;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _jeda?.cancel();
    _cari.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    try {
      final data = await _repo.daftarPelangganLengkap(arsip: _arsip, cari: _cari.text);
      if (!mounted) return;
      setState(() {
        _data = data;
        _galat = null;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galat = 'Gagal memuat pelanggan. Periksa internet, lalu tarik layar ke bawah.';
        _memuat = false;
      });
    }
  }

  void _saatMengetik(String _) {
    setState(() {});
    _jeda?.cancel();
    _jeda = Timer(const Duration(milliseconds: 350), _muat);
  }

  void _gantiArsip(bool arsip) {
    if (arsip == _arsip) return;
    setState(() {
      _arsip = arsip;
      _memuat = true;
    });
    _muat();
  }

  Future<void> _tambah() async {
    final ok = await bukaFormPelanggan(context);
    if (ok == true) {
      _muat();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pelanggan berhasil ditambahkan.')));
      }
    }
  }

  Future<void> _buka(Pelanggan p) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailPelangganScreen(pelanggan: p)));
    _muat();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Warna.navy,
          padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Pelanggan',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
                        const SizedBox(height: 2),
                        Text(
                          _memuat
                              ? 'Memuat…'
                              : (_arsip ? '${_data.length} pelanggan diarsipkan' : '${_data.length} pelanggan tersimpan'),
                          style: const TextStyle(fontSize: 13, color: Warna.teksNavy),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _tambah,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Warna.navy,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Tambah'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _cari,
                onChanged: _saatMengetik,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Cari nama atau nomor telepon',
                  prefixIcon: const Icon(Icons.search_rounded, color: Warna.redup),
                  suffixIcon: _cari.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Hapus pencarian',
                          onPressed: () {
                            _cari.clear();
                            _muat();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              _Pilihan(label: 'Aktif', aktif: !_arsip, onTap: () => _gantiArsip(false)),
              const SizedBox(width: 8),
              _Pilihan(label: 'Arsip', aktif: _arsip, onTap: () => _gantiArsip(true)),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _muat,
            child: _memuat
                ? const Center(child: CircularProgressIndicator())
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: _data.isEmpty ? 1 : _data.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      if (_data.isEmpty) {
                        return _Kosong(
                          galat: _galat,
                          arsip: _arsip,
                          mencari: _cari.text.trim().isNotEmpty,
                          onTambah: _tambah,
                        );
                      }
                      final p = _data[i];
                      return _BarisPelanggan(pelanggan: p, onTap: () => _buka(p));
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

/// Halaman detail satu pelanggan: kontak, total belanja, riwayat nota.
class DetailPelangganScreen extends StatefulWidget {
  const DetailPelangganScreen({super.key, required this.pelanggan});

  final Pelanggan pelanggan;

  @override
  State<DetailPelangganScreen> createState() => _DetailPelangganScreenState();
}

class _DetailPelangganScreenState extends State<DetailPelangganScreen> {
  final _repo = LaundryRepository();
  late Pelanggan _p = widget.pelanggan;
  List<Transaksi> _nota = [];
  bool _memuat = true;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final nota = await _repo.transaksiPelanggan(_p.id);
      if (!mounted) return;
      setState(() {
        _nota = nota;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _memuat = false);
    }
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

  Future<void> _ubah() async {
    final ok = await bukaFormPelanggan(context, pelanggan: _p);
    if (ok != true || !mounted) return;
    // ambil ulang data terbaru pelanggan ini
    final semua = await _repo.daftarPelangganLengkap(arsip: !_p.aktif, cari: '');
    for (final x in semua) {
      if (x.id == _p.id && mounted) setState(() => _p = x);
    }
    _pesan('Data pelanggan berhasil diperbarui.');
  }

  Future<void> _gantiArsip() async {
    final arsipkan = _p.aktif;
    if (arsipkan) {
      final yakin = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Arsipkan ${_p.nama}?'),
          content: Text(
            'Pelanggan tidak muncul lagi di daftar dan saran nama. '
            '${_p.jumlahNota} nota lama tetap tersimpan di riwayat dan laporan. '
            'Pelanggan bisa dipulihkan kapan saja dari tab Arsip, dan otomatis aktif lagi '
            'kalau datang dengan nomor WA yang sama.',
            style: const TextStyle(height: 1.5),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Arsipkan')),
          ],
        ),
      );
      if (yakin != true) return;
    }
    try {
      await _repo.aturAktifPelanggan(_p.id, !arsipkan);
      if (!mounted) return;
      if (arsipkan) {
        final id = _p.id;
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(SnackBar(
          content: const Text('Pelanggan diarsipkan.'),
          action: SnackBarAction(label: 'Urungkan', onPressed: () => _repo.aturAktifPelanggan(id, true)),
        ));
      } else {
        setState(() => _p = Pelanggan(
              id: _p.id,
              nama: _p.nama,
              noWa: _p.noWa,
              aktif: true,
              jumlahNota: _p.jumlahNota,
              totalBelanja: _p.totalBelanja,
              terakhirAt: _p.terakhirAt,
            ));
        _pesan('Pelanggan dipulihkan.');
      }
    } catch (_) {
      _pesan('Gagal menyimpan. Periksa internet, lalu coba lagi.');
    }
  }

  Future<void> _transaksiBaru() async {
    final hasil = await Navigator.of(context).push<Transaksi>(
      MaterialPageRoute(builder: (_) => FormScreen(pelangganAwal: _p)),
    );
    if (hasil != null && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => DetailScreen(id: hasil.id, tawarkanKonfirmasi: true)),
      );
      _muat();
    }
  }

  @override
  Widget build(BuildContext context) {
    final sekarang = DateTime.now();
    final belanja = _nota.fold<int>(0, (a, t) => a + t.total);
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('Detail pelanggan')),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: Warna.biruMuda,
                        child: Text(inisial(_p.nama),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Warna.navy)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_p.nama, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text((_p.noWa ?? '').isEmpty ? 'Tanpa nomor WA' : nomorRapi(_p.noWa),
                                style: const TextStyle(fontSize: 14, color: Warna.redup)),
                            if (!_p.aktif) ...[
                              const SizedBox(height: 6),
                              const Lencana('Diarsipkan',
                                  latar: Warna.abuMuda, warna: Warna.abuTinta, ikon: Icons.archive_outlined),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: _Angka(label: 'Total transaksi', nilai: '${_memuat ? _p.jumlahNota : _nota.length} nota')),
                      const SizedBox(width: 10),
                      Expanded(child: _Angka(label: 'Total belanja', nilai: rupiah(_memuat ? _p.totalBelanja : belanja))),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(onPressed: _transaksiBaru, child: const Text('Buat transaksi')),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                          onPressed: _ubah,
                          child: const Text('Edit data'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text('Riwayat transaksi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (_memuat)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (_nota.isEmpty)
              const Text('Belum ada nota untuk pelanggan ini.', style: TextStyle(fontSize: 14, color: Warna.redup))
            else
              for (final t in _nota) ...[
                NotaTile(
                  transaksi: t,
                  sekarang: sekarang,
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(id: t.id)));
                    _muat();
                  },
                ),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: _p.aktif ? Warna.navy : Warna.hijau,
              ),
              onPressed: _gantiArsip,
              icon: Icon(_p.aktif ? Icons.archive_outlined : Icons.unarchive_outlined),
              label: Text(_p.aktif ? 'Arsipkan pelanggan' : 'Pulihkan pelanggan'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lembar tambah / ubah pelanggan. Mengembalikan true kalau tersimpan.
Future<bool?> bukaFormPelanggan(BuildContext context, {Pelanggan? pelanggan}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _FormPelanggan(pelanggan: pelanggan),
  );
}

class _FormPelanggan extends StatefulWidget {
  const _FormPelanggan({this.pelanggan});

  final Pelanggan? pelanggan;

  @override
  State<_FormPelanggan> createState() => _FormPelangganState();
}

class _FormPelangganState extends State<_FormPelanggan> {
  final _repo = LaundryRepository();
  late final _nama = TextEditingController(text: widget.pelanggan?.nama ?? '');
  late final _wa = TextEditingController(text: widget.pelanggan?.noWa ?? '');
  bool _coba = false;
  bool _menyimpan = false;
  String? _galatSimpan;

  @override
  void dispose() {
    _nama.dispose();
    _wa.dispose();
    super.dispose();
  }

  String? get _galatNama => _coba && _nama.text.trim().length < 2 ? 'Nama pelanggan wajib diisi (minimal 2 huruf).' : null;

  String? get _galatWa {
    if (!_coba) return null;
    final d = _wa.text.replaceAll(RegExp(r'\D'), '');
    if (d.isEmpty) return 'Nomor telepon wajib diisi.';
    if (d.length < 10) return 'Nomor telepon terlalu pendek. Contoh: 0812-3456-7890.';
    if (d.length > 14) return 'Nomor telepon terlalu panjang.';
    return null;
  }

  Future<void> _simpan() async {
    setState(() => _coba = true);
    if (_galatNama != null || _galatWa != null) return;
    setState(() {
      _menyimpan = true;
      _galatSimpan = null;
    });
    try {
      await _repo.simpanPelanggan(id: widget.pelanggan?.id, nama: _nama.text, noWa: _wa.text);
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      setState(() => _galatSimpan = e.code == '23505'
          ? 'Nomor WA ini sudah dipakai pelanggan lain. Cari pelanggan itu di daftar (cek juga tab Arsip).'
          : 'Gagal menyimpan: ${e.message}');
    } catch (_) {
      setState(() => _galatSimpan = 'Gagal menyimpan. Periksa internet, lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ubah = widget.pelanggan != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(ubah ? 'Edit data pelanggan' : 'Tambah pelanggan',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            const Text('Nama pelanggan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _nama,
              autofocus: !ubah,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(hintText: 'mis. Budi Santoso', errorText: _galatNama),
            ),
            const SizedBox(height: 14),
            const Text('Nomor telepon (WhatsApp)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _wa,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]'))],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(hintText: '0812-3456-7890', errorText: _galatWa),
            ),
            if (_galatSimpan != null) ...[
              const SizedBox(height: 10),
              Text(_galatSimpan!, style: const TextStyle(fontSize: 13, color: Warna.merah, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _menyimpan ? null : _simpan,
              child: Text(_menyimpan ? 'Menyimpan…' : 'Simpan'),
            ),
            const SizedBox(height: 6),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Komponen kecil ----------

class _Pilihan extends StatelessWidget {
  const _Pilihan({required this.label, required this.aktif, required this.onTap});

  final String label;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: aktif,
        child: Material(
          color: aktif ? Warna.navy : Colors.white,
          shape: StadiumBorder(side: BorderSide(color: aktif ? Warna.navy : Warna.garis, width: 1.5)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              child: Text(label,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: aktif ? Colors.white : Warna.biruTinta)),
            ),
          ),
        ),
      );
}

class _BarisPelanggan extends StatelessWidget {
  const _BarisPelanggan({required this.pelanggan, required this.onTap});

  final Pelanggan pelanggan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = pelanggan;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Warna.garisTipis),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Warna.biruMuda,
                child: Text(inisial(p.nama),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Warna.navy)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text((p.noWa ?? '').isEmpty ? 'Tanpa nomor WA' : nomorRapi(p.noWa),
                        style: const TextStyle(fontSize: 13, color: Warna.redup)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${p.jumlahNota} nota',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Warna.navy)),
                  const SizedBox(height: 2),
                  Text(p.terakhirAt == null ? 'Belum ada nota' : tanggalPendek(p.terakhirAt!),
                      style: const TextStyle(fontSize: 12, color: Warna.redup)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka({required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Warna.biruMuda, borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Warna.biruTinta)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(nilai, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Warna.navy)),
            ),
          ],
        ),
      );
}

class _Kosong extends StatelessWidget {
  const _Kosong({required this.galat, required this.arsip, required this.mencari, required this.onTambah});

  final String? galat;
  final bool arsip;
  final bool mencari;
  final VoidCallback onTambah;

  @override
  Widget build(BuildContext context) {
    final judul = galat ??
        (mencari
            ? 'Pelanggan tidak ditemukan'
            : (arsip ? 'Belum ada pelanggan yang diarsipkan' : 'Belum ada pelanggan'));
    final ket = galat != null
        ? ''
        : (mencari
            ? 'Periksa ejaan nama atau nomor, atau tambahkan pelanggan baru.'
            : (arsip
                ? 'Pelanggan yang diarsipkan akan muncul di sini.'
                : 'Pelanggan otomatis tersimpan saat membuat transaksi, atau tambahkan sendiri.'));
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Warna.garisTipis),
      ),
      child: Column(
        children: [
          Icon(galat != null ? Icons.cloud_off_rounded : Icons.people_outline_rounded,
              size: 36, color: const Color(0xFF6B7886)),
          const SizedBox(height: 12),
          Text(judul,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: galat != null ? Warna.merah : Warna.tinta)),
          if (ket.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(ket, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Warna.redup)),
          ],
          if (galat == null && !arsip) ...[
            const SizedBox(height: 14),
            FilledButton(onPressed: onTambah, child: const Text('Tambah pelanggan')),
          ],
        ],
      ),
    );
  }
}
