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
      _pesan('Gagal menghapus. Coba lagi.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final menunggu = _data.where((s) => !s.aktif).toList();
    final aktif = _data.where((s) => s.aktif).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Kelola staf', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _muat,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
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
                    'Orang lain bisa mendaftar lewat tombol "Daftar" di halaman masuk. '
                    'Akun mereka muncul di sini dan baru bisa dipakai setelah kamu setujui.',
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
