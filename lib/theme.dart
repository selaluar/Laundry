import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Warna mengikuti prototipe "Laundry Isih Express — Navy Blue" (24 Nov 2026):
/// navy #0F2C59 utama, biru #1E4E8C sekunder, biru muda #EAF2FB untuk sorotan.
/// Hijau, amber, dan merah hanya untuk status.
///
/// Semua pasangan teks/latar di bawah punya kontras minimal 4,5:1.
class Warna {
  // Biru utama (tombol, pilihan aktif, menu aktif)
  static const navy = Color(0xFF0F2C59);
  static const navyTua = Color(0xFF0A1F40);
  static const biruTinta = Color(0xFF1E4E8C);
  static const biruMuda = Color(0xFFEAF2FB);
  static const biruPilih = Color(0xFFEAF2FB);
  static const biruBatang = Color(0xFF9DB9DE);
  static const teksNavy = Color(0xFFC9D8EE);

  // Biru muda logo (gelembung sabun)
  static const langit = Color(0xFF8CD4F0);

  // Teks & latar
  static const tinta = Color(0xFF0F172A);
  static const redup = Color(0xFF4A5A6B);
  static const samar = Color(0xFF5B6875);
  static const latar = Color(0xFFF4F7FB);
  static const garis = Color(0xFFD3DBE4);
  static const garisTipis = Color(0xFFE3EAF3);
  static const garisInput = Color(0xFFB9C5D2);
  static const pemisah = Color(0xFFEEF2F7);

  // Nota (dipakai di beberapa layar lama)
  static const nota = biruMuda;
  static const notaTinta = biruTinta;

  // Menunggu / belum bayar (amber)
  static const oranye = Color(0xFF92400E);
  static const oranyeMuda = Color(0xFFFEF3C7);
  static const oranyeTepi = Color(0xFFF2C27E);
  static const oranyeLatar = Color(0xFFFFFBEB);
  static const peringatan = Color(0xFF92400E);

  // Selesai / siap diambil / uang masuk (hijau)
  static const hijau = Color(0xFF15803D);
  static const hijauMuda = Color(0xFFDCFCE7);
  static const hijauTombol = Color(0xFF16A34A);
  static const gelembungWa = Color(0xFFDCF5E3);

  // "Sudah diambil" (abu)
  static const abuTinta = Color(0xFF4A5A6B);
  static const abuMuda = Color(0xFFEEF1F4);

  // Nama lama, dipertahankan supaya layar lain tetap jalan
  static const tealTinta = oranye;
  static const tealMuda = oranyeMuda;

  // Terlambat, risiko, galat (merah)
  static const merah = Color(0xFFB91C1C);
  static const merahMuda = Color(0xFFFEF2F2);
  static const merahTombol = Color(0xFFDC2626);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Warna.navy,
      primary: Warna.navy,
      error: Warna.merah,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: Warna.latar,
  );
  final teks = GoogleFonts.interTextTheme(base.textTheme).apply(
    bodyColor: Warna.tinta,
    displayColor: Warna.tinta,
  );
  final garisInput = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Warna.garisInput, width: 1.5),
  );
  return base.copyWith(
    textTheme: teks,
    appBarTheme: AppBarTheme(
      backgroundColor: Warna.navy,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: const TextStyle(color: Color(0xFF6B7886)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: garisInput,
      enabledBorder: garisInput,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Warna.navy, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Warna.merah, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Warna.merah, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Warna.navy,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFD5DDE6),
        disabledForegroundColor: Warna.redup,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Warna.biruTinta,
        minimumSize: const Size(44, 44),
        textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Warna.tinta,
      actionTextColor: const Color(0xFF9CCBFF),
      contentTextStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      showDragHandle: true,
      dragHandleColor: Color(0xFFC9D3DE),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    ),
    dividerTheme: const DividerThemeData(color: Warna.pemisah, thickness: 1, space: 1),
  );
}

/// Gaya tombol sekunder (biru muda) dari prototipe.
ButtonStyle gayaSekunder({double tinggi = 52}) => FilledButton.styleFrom(
      backgroundColor: Warna.biruMuda,
      foregroundColor: Warna.biruTinta,
      disabledBackgroundColor: Warna.pemisah,
      disabledForegroundColor: Warna.samar,
      minimumSize: Size(0, tinggi),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(tinggi < 52 ? 12 : 14)),
    );

/// Gaya tombol merah untuk tindakan berbahaya (hapus, buang isian).
ButtonStyle gayaBahaya() => FilledButton.styleFrom(backgroundColor: Warna.merah, foregroundColor: Colors.white);
