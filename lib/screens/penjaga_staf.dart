import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import 'home_shell.dart';

/// Setelah login: cek apakah akun ini staf yang sudah aktif.
/// Kalau belum disetujui pemilik, tampilkan layar menunggu.
class PenjagaStaf extends StatefulWidget {
  const PenjagaStaf({super.key});

  @override
  State<PenjagaStaf> createState() => _PenjagaStafState();
}

class _PenjagaStafState extends State<PenjagaStaf> {
  final _repo = LaundryRepository();
  Staf? _staf;
  bool _memuat = true;
  bool _galat = false;

  @override
  void initState() {
    super.initState();
    _cek();
  }

  Future<void> _cek() async {
    setState(() {
      _memuat = true;
      _galat = false;
    });
    try {
      final s = await _repo.stafSaya();
      if (!mounted) return;
      setState(() {
        _staf = s;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galat = true;
        _memuat = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_memuat) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final s = _staf;
    if (!_galat && s != null && s.aktif) {
      return HomeShell(staf: s);
    }
    return _Menunggu(
      galat: _galat,
      email: Supabase.instance.client.auth.currentUser?.email,
      onCekLagi: _cek,
    );
  }
}

class _Menunggu extends StatelessWidget {
  const _Menunggu({required this.galat, required this.email, required this.onCekLagi});

  final bool galat;
  final String? email;
  final Future<void> Function() onCekLagi;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 64, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Warna.biruMuda, shape: BoxShape.circle),
                child: Icon(galat ? Icons.wifi_off_rounded : Icons.hourglass_top_rounded, color: Warna.navy, size: 30),
              ),
              const SizedBox(height: 20),
              Text(
                galat ? 'Tidak bisa terhubung' : 'Menunggu persetujuan pemilik',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(
                galat
                    ? 'Periksa koneksi internet, lalu coba lagi.'
                    : 'Akun ${email ?? ''} sudah terdaftar. Minta pemilik laundry membuka '
                        'menu Kelola staf di aplikasinya dan mengaktifkan akunmu. '
                        'Setelah itu tekan Cek lagi.',
                style: const TextStyle(fontSize: 15, height: 1.5, color: Warna.redup),
              ),
              const Spacer(),
              FilledButton(onPressed: onCekLagi, child: const Text('Cek lagi')),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Supabase.instance.client.auth.signOut(),
                child: const Text('Keluar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
