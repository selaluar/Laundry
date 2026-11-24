import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/login_screen.dart';
import 'screens/penjaga_staf.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');

  if (!AppConfig.siap) {
    runApp(const _ConfigBelumDiisi());
    return;
  }

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
  );
  runApp(const JemurApp());
}

class JemurApp extends StatelessWidget {
  const JemurApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Isih Express',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const _AuthGate(),
      // Di layar lebar (Chrome/laptop/tablet) tampilan dibatasi selebar HP
      // dan diletakkan di tengah, sesuai desain aplikasi yang dibuat untuk HP.
      builder: (context, child) => ColoredBox(
        color: const Color(0xFFE4E9EF),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}

/// Menampilkan halaman login kalau belum masuk, dan aplikasi kalau sudah.
class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        final session = auth.currentSession;
        if (session == null) return const LoginScreen();
        // key memastikan status staf dicek ulang setiap kali akun berganti
        return PenjagaStaf(key: ValueKey(session.user.id));
      },
    );
  }
}

class _ConfigBelumDiisi extends StatelessWidget {
  const _ConfigBelumDiisi();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text(
              'Alamat dan kunci Supabase belum diisi.\n\n'
              'Buka lib/config.dart lalu isi supabaseUrl dan supabaseAnonKey '
              'dari Supabase: Project Settings > API.',
              style: TextStyle(fontSize: 16),
            ),
          ),
        ),
      ),
    );
  }
}
