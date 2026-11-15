import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import 'daftar_screen.dart';

/// Masuk dengan email & kata sandi akun pemilik/kasir.
/// Belum punya akun? Tekan "Daftar" untuk membuat akun baru.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  bool _memuat = false;
  String? _galat;

  @override
  void dispose() {
    _email.dispose();
    _sandi.dispose();
    super.dispose();
  }

  Future<void> _masuk() async {
    if (_email.text.trim().isEmpty || _sandi.text.isEmpty) {
      setState(() => _galat = 'Isi email dan kata sandi dulu.');
      return;
    }
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _sandi.text,
      );
    } on AuthException catch (e) {
      setState(() => _galat = e.message == 'Invalid login credentials'
          ? 'Email atau kata sandi salah.'
          : e.message);
    } catch (_) {
      setState(() => _galat = 'Tidak bisa terhubung. Periksa koneksi internet.');
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Center(
              child: Image.asset(
                'assets/logo.png',
                width: 220,
                height: 220,
                semanticLabel: 'Logo Laundry App: Cepat, Bersih, Praktis',
              ),
            ),
            const SizedBox(height: 8),
            const Text('Selamat datang', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Masuk ke kasir Laundry Isih Express untuk mencatat dan memantau nota.',
                style: TextStyle(fontSize: 15, height: 1.4, color: Warna.redup)),
            const SizedBox(height: 32),
            const Text('Email', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            const Text('Kata sandi', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _sandi,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _masuk(),
            ),
            if (_galat != null) ...[
              const SizedBox(height: 12),
              Text(_galat!, style: const TextStyle(color: Warna.merah, fontSize: 14)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _memuat ? null : _masuk,
              child: _memuat
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : const Text('Masuk'),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Belum punya akun?', style: TextStyle(color: Warna.redup)),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DaftarScreen()),
                  ),
                  child: const Text('Daftar', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
