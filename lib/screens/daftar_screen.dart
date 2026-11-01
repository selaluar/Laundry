import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/laundry_repository.dart';
import '../theme.dart';

/// Membuat akun baru langsung dari aplikasi.
class DaftarScreen extends StatefulWidget {
  const DaftarScreen({super.key});

  @override
  State<DaftarScreen> createState() => _DaftarScreenState();
}

class _DaftarScreenState extends State<DaftarScreen> {
  final _repo = LaundryRepository();
  final _nama = TextEditingController();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  final _ulang = TextEditingController();
  bool _memuat = false;
  String? _galat;

  @override
  void dispose() {
    _nama.dispose();
    _email.dispose();
    _sandi.dispose();
    _ulang.dispose();
    super.dispose();
  }

  Future<void> _daftar() async {
    final nama = _nama.text.trim();
    final email = _email.text.trim();
    String? galat;
    if (nama.isEmpty) {
      galat = 'Isi nama kamu dulu.';
    } else if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      galat = 'Format email belum benar, contoh: nama@gmail.com';
    } else if (_sandi.text.length < 6) {
      galat = 'Kata sandi minimal 6 karakter.';
    } else if (_sandi.text != _ulang.text) {
      galat = 'Kata sandi dan ulangi kata sandi belum sama.';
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
      final langsungMasuk = await _repo.daftar(nama: nama, email: email, sandi: _sandi.text);
      if (!mounted) return;
      if (langsungMasuk) {
        // Sesi baru otomatis membawa ke aplikasi; tutup layar daftar.
        Navigator.of(context).popUntil((r) => r.isFirst);
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Cek email kamu'),
            content: Text('Kami mengirim tautan konfirmasi ke $email. Buka tautan itu, lalu kembali ke sini dan masuk.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Mengerti'))],
          ),
        );
        if (mounted) Navigator.of(context).pop();
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _galat = _terjemahkan(e.message));
    } catch (_) {
      if (mounted) setState(() => _galat = 'Tidak bisa terhubung. Periksa koneksi internet.');
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  String _terjemahkan(String pesan) {
    final p = pesan.toLowerCase();
    if (p.contains('already registered') || p.contains('already exists')) {
      return 'Email ini sudah terdaftar. Silakan masuk.';
    }
    if (p.contains('signups not allowed') || p.contains('signup is disabled')) {
      return 'Pendaftaran sedang ditutup oleh pemilik.';
    }
    if (p.contains('rate limit')) {
      return 'Terlalu banyak percobaan. Tunggu beberapa menit lalu coba lagi.';
    }
    return pesan;
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 16),
        child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            const Text('Buat akun', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text(
              'Akun pertama otomatis menjadi pemilik. Akun berikutnya bisa dipakai '
              'setelah disetujui pemilik.',
              style: TextStyle(fontSize: 15, height: 1.5, color: Warna.redup),
            ),
            _label('Nama'),
            TextField(controller: _nama, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next),
            _label('Email'),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
            ),
            _label('Kata sandi'),
            TextField(
              controller: _sandi,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
            ),
            _label('Ulangi kata sandi'),
            TextField(controller: _ulang, obscureText: true, onSubmitted: (_) => _daftar()),
            if (_galat != null) ...[
              const SizedBox(height: 12),
              Text(_galat!, style: const TextStyle(color: Warna.merah, fontSize: 14)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _memuat ? null : _daftar,
              child: _memuat
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : const Text('Daftar'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Sudah punya akun? Masuk'),
            ),
          ],
        ),
      ),
    );
  }
}
