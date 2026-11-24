import 'package:flutter/material.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Khusus pemilik: menyetujui, menonaktifkan, atau menghapus akun kasir.
class StafScreen extends StatefulWidget {
  const StafScreen({super.key, required this.saya});

  final Staf saya;

  @override
  State<StafScreen> createState() => _StafScreenState();
}

class _StafScreenState extends State<StafScreen> {
  final _repo = LaundryRepository();
  List<Staf> _data = [];
  bool _memuat = true;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final d = await _repo.daftarStaf();
      if (!mounted) return;
      setState(() {
        _data = d;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _memuat = false);
      _pesan('Gagal memuat daftar staf.');
    }
  }

  void _pesan(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));
  }

  Future<void> _aturAktif(Staf s, bool aktif) async {
    try {
      await _repo.aturAktifStaf(s.userId, aktif);
      _pesan(aktif ? '${s.nama} sekarang bisa memakai aplikasi.' : '${s.nama} dinonaktifkan.');
      await _muat();
    } catch (_) {
      _pesan('Gagal menyimpan. Coba lagi.');
    }
  }

  Future<void> _hapus(Staf s) async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus ${s.nama}?'),
        content: const Text('Orang ini tidak bisa lagi memakai aplikasi. Akunnya bisa mendaftar ulang dan menunggu persetujuan lagi.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: Warna.merah)),
          ),
        ],
      ),
    );
    if (yakin != true) return;
    try {
      await _repo.hapusStaf(s.userId);
      await _muat();
    } catch (_) {
      _pesan('Gagal menghapus. Akun yang sudah pernah mencatat pengeluaran cukup dinonaktifkan.');
    }
  }

  Future<void> _tambah() async {
    final dibuat = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => const _FormStafBaru(),
    );
    if (dibuat != null) {
      _pesan('Akun $dibuat sudah dibuat dan bisa langsung dipakai.');
      await _muat();
    }
  }

  @override
  Widget build(BuildContext context) {
    final menunggu = _data.where((s) => !s.aktif).toList();
    final aktif = _data.where((s) => s.aktif).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Kelola staf', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _tambah,
        backgroundColor: Warna.nota,
        foregroundColor: Warna.tinta,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Tambah staf', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _muat,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 96),
                children: [
                  if (menunggu.isNotEmpty) ...[
                    const _Judul('Menunggu persetujuan'),
                    for (final s in menunggu)
                      _Kartu(
                        staf: s,
                        trailing: FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                          onPressed: () => _aturAktif(s, true),
                          child: const Text('Setujui'),
                        ),
                        onHapus: () => _hapus(s),
                      ),
                    const SizedBox(height: 16),
                  ],
                  const _Judul('Staf aktif'),
                  for (final s in aktif)
                    _Kartu(
                      staf: s,
                      trailing: s.userId == widget.saya.userId
                          ? const Text('Kamu', style: TextStyle(color: Warna.redup))
                          : Switch(value: true, onChanged: (_) => _aturAktif(s, false)),
                      onHapus: s.userId == widget.saya.userId ? null : () => _hapus(s),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'Tekan "Tambah staf" untuk membuatkan akun kasir, lalu berikan email '
                    'dan kata sandinya ke kasir. Orang yang mendaftar sendiri lewat tombol '
                    '"Daftar" muncul di bagian Menunggu persetujuan.',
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
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );
}

class _Kartu extends StatelessWidget {
  const _Kartu({required this.staf, required this.trailing, this.onHapus});

  final Staf staf;
  final Widget trailing;
  final VoidCallback? onHapus;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        onLongPress: onHapus,
        leading: CircleAvatar(
          backgroundColor: staf.aktif ? Warna.navy : const Color(0xFFA3AAC4),
          child: Text(inisial(staf.nama),
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
        ),
        title: Text(staf.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${staf.pemilik ? 'Pemilik' : 'Kasir'}, ${staf.email ?? ''}',
            maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: trailing,
      ),
    );
  }
}

/// Formulir pemilik untuk membuat akun kasir baru.
class _FormStafBaru extends StatefulWidget {
  const _FormStafBaru();

  @override
  State<_FormStafBaru> createState() => _FormStafBaruState();
}

class _FormStafBaruState extends State<_FormStafBaru> {
  final _repo = LaundryRepository();
  final _nama = TextEditingController();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  bool _memuat = false;
  bool _lihatSandi = true;
  String? _galat;

  @override
  void dispose() {
    _nama.dispose();
    _email.dispose();
    _sandi.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    final nama = _nama.text.trim();
    final email = _email.text.trim();
    String? galat;
    if (nama.isEmpty) {
      galat = 'Isi nama kasir.';
    } else if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      galat = 'Format email belum benar, contoh: kasir1@gmail.com';
    } else if (_sandi.text.length < 6) {
      galat = 'Kata sandi minimal 6 karakter.';
    }
    if (galat != null) {
      setState(() => _galat = galat);
      return;
    }
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      await _repo.buatStaf(nama: nama, email: email, sandi: _sandi.text);
      if (mounted) Navigator.of(context).pop(email);
    } catch (e) {
      if (mounted) {
        setState(() => _galat = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 6, top: 14),
          child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Tambah staf', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Akun ini langsung aktif sebagai kasir.', style: TextStyle(color: Warna.redup)),
            label('Nama kasir'),
            TextField(controller: _nama, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next),
            label('Email untuk masuk'),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, textInputAction: TextInputAction.next),
            label('Kata sandi awal'),
            TextField(
              controller: _sandi,
              obscureText: !_lihatSandi,
              onSubmitted: (_) => _simpan(),
              decoration: InputDecoration(
                suffixIcon: IconButton(
                  tooltip: _lihatSandi ? 'Sembunyikan' : 'Tampilkan',
                  icon: Icon(_lihatSandi ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _lihatSandi = !_lihatSandi),
                ),
              ),
            ),
            if (_galat != null) ...[
              const SizedBox(height: 10),
              Text(_galat!, style: const TextStyle(color: Warna.merah, fontSize: 14)),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _memuat ? null : _simpan,
              child: _memuat
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : const Text('Buat akun'),
            ),
          ],
        ),
      ),
    );
  }
}
