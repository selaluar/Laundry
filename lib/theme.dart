import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Warna sesuai desain Laundry Isih Express.
class Warna {
  static const navy = Color(0xFF1E2A78);
  static const tinta = Color(0xFF141A33);
  static const latar = Color(0xFFEEF2F7);
  static const redup = Color(0xFF5A6386);
  static const garis = Color(0xFFC6CEDF);
  static const garisTipis = Color(0xFFDDE3EE);
  static const nota = Color(0xFF8CCFF4);
  static const notaTinta = Color(0xFF0B3A5C);
  static const biruMuda = Color(0xFFE3E8FF);
  static const hijau = Color(0xFF17803D);
  static const hijauMuda = Color(0xFFDDF5E6);
  static const tealTinta = Color(0xFF0B5E4D);
  static const tealMuda = Color(0xFFD9F2EA);
  static const oranye = Color(0xFF8A3D00);
  static const oranyeMuda = Color(0xFFFFE7D1);
  static const abuTinta = Color(0xFF464D6B);
  static const abuMuda = Color(0xFFE6E8EF);
  static const merah = Color(0xFFA1290B);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Warna.navy,
      primary: Warna.navy,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: Warna.latar,
  );
  return base.copyWith(
    textTheme: GoogleFonts.archivoTextTheme(base.textTheme).apply(
      bodyColor: Warna.tinta,
      displayColor: Warna.tinta,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Warna.latar,
      foregroundColor: Warna.tinta,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Warna.garis),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Warna.garis),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Warna.navy, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Warna.navy,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
