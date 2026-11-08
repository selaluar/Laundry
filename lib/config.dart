/// Isi dua nilai ini dari Supabase: Project Settings > API.
///
/// - supabaseUrl      : "Project URL", contoh https://abcdxyz.supabase.co
/// - supabaseAnonKey  : kunci "anon public" (aman ditaruh di aplikasi karena
///                      data dilindungi aturan Row Level Security di database)
///
/// JANGAN pernah menaruh kunci "service_role" di aplikasi.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://ogartahimgholgaxzozh.supabase.co',
  );

  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im9nYXJ0YWhpbWdob2xnYXh6b3poIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTM1MzE2MzMsImV4cCI6MjEwOTEwNzYzM30.bUvUMwkCXStsc9QSb85eKnZdPuKvbvc25Pfuoruhyf0',
  );

  /// Nama toko yang muncul di pesan WhatsApp ke pelanggan.
  static const namaToko = 'Laundry Isih Express';

  /// Zona waktu toko, dipakai untuk menghitung "hari ini" di Beranda.
  static const zonaWaktu = 'Asia/Jakarta';

  static bool get siap =>
      supabaseUrl.startsWith('https://') && !supabaseAnonKey.startsWith('ISI_');
}
