import 'package:intl/intl.dart';

final _angka = NumberFormat.decimalPattern('id_ID');

/// 36000 -> "Rp36.000"
String rupiah(num n) => 'Rp${_angka.format(n.round())}';

/// 8000 -> "8rb"
String ribu(num n) {
  final r = n / 1000;
  return '${r == r.roundToDouble() ? r.toInt() : r.toStringAsFixed(1).replaceAll('.', ',')}rb';
}

/// 4.5, "kg" -> "4,5 kg"
String jumlahText(num q, String satuan) => '${angkaDesimal(q)} $satuan'.trim();

/// 4.85 -> "4,85", 3.5 -> "3,5", 2.0 -> "2" (paling banyak 2 angka di belakang koma).
String angkaDesimal(num q) {
  var s = q.toStringAsFixed(2);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  return s.replaceAll('.', ',');
}

/// Nama satuan untuk tampilan: m2 -> m².
String namaSatuan(String satuan) => satuan == 'm2' ? 'm²' : satuan;

/// "Juni 2026"
String namaBulan(DateTime d) => DateFormat('MMMM yyyy', 'id_ID').format(d);

/// "Jun"
String bulanPendek(DateTime d) => DateFormat('MMM', 'id_ID').format(d);

/// 12215000 -> "12,2jt", 505000 -> "505rb"
String ringkasRupiah(num n) {
  if (n.abs() >= 1000000) {
    final j = (n / 100000).round() / 10;
    return '${angkaDesimal(j)}jt';
  }
  return ribu(n);
}

/// Label untuk kolom jumlah sesuai satuan: kg -> Berat, m2 -> Luas, lainnya -> Jumlah.
String labelJumlah(String satuan) => switch (satuan) {
      'kg' => 'Berat',
      'm2' => 'Luas',
      _ => 'Jumlah',
    };

/// "Kamis, 29 Okt, 09.12"
String tanggalJam(DateTime d) => DateFormat('EEEE, d MMM, HH.mm', 'id_ID').format(d.toLocal());

/// "Kamis, 29 Oktober"
String tanggalPanjang(DateTime d) => DateFormat('EEEE, d MMMM', 'id_ID').format(d.toLocal());

/// "29 Okt"
String tanggalPendek(DateTime d) => DateFormat('d MMM', 'id_ID').format(d.toLocal());

/// Durasi -> "1 hari 6 jam" / "45 menit"
String lamaWaktu(Duration d) {
  final menit = d.inMinutes.abs();
  final hari = menit ~/ 1440;
  final jam = (menit % 1440) ~/ 60;
  final sisaMenit = menit % 60;
  final bagian = <String>[
    if (hari > 0) '$hari hari',
    if (jam > 0) '$jam jam',
    if (hari == 0 && sisaMenit > 0) '$sisaMenit menit',
  ];
  return bagian.isEmpty ? 'kurang dari 1 menit' : bagian.join(' ');
}

/// "Rina Marlina" -> "RM"
String inisial(String nama) {
  final kata = nama.trim().split(RegExp(r'\s+')).where((k) => k.isNotEmpty).toList();
  if (kata.isEmpty) return '?';
  final a = kata.first[0];
  final b = kata.length > 1 ? kata.last[0] : '';
  return (a + b).toUpperCase();
}

bool hariSama(DateTime a, DateTime b) {
  final x = a.toLocal();
  final y = b.toLocal();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

/// Waktu yang mudah dibaca relatif terhadap hari ini:
/// "Hari ini, 09.15", "Besok, 09.15", "Kemarin, 16.20", "Sabtu, 11.25", "12 Nov, 11.25".
/// [kapital] = false menghasilkan "hari ini, 09.15" untuk dipakai di tengah kalimat.
String waktuRelatif(DateTime waktu, DateTime sekarang, {bool kapital = true}) {
  final w = waktu.toLocal();
  final n = sekarang.toLocal();
  final jam = DateFormat('HH.mm', 'id_ID').format(w);
  final selisihHari = DateTime(w.year, w.month, w.day).difference(DateTime(n.year, n.month, n.day)).inDays;
  String hari;
  if (selisihHari == 0) {
    hari = kapital ? 'Hari ini' : 'hari ini';
  } else if (selisihHari == 1) {
    hari = kapital ? 'Besok' : 'besok';
  } else if (selisihHari == -1) {
    hari = kapital ? 'Kemarin' : 'kemarin';
  } else if (selisihHari.abs() < 7) {
    hari = DateFormat('EEEE', 'id_ID').format(w);
  } else {
    hari = DateFormat('d MMM', 'id_ID').format(w);
  }
  return '$hari, $jam';
}

/// "0812-6600-1234" dari "081266001234" (tampilan nomor WhatsApp).
String nomorRapi(String? nomor) {
  final d = (nomor ?? '').replaceAll(RegExp(r'\D'), '');
  if (d.length < 8) return nomor ?? '';
  final a = d.substring(0, 4);
  final b = d.substring(4, 8);
  final c = d.substring(8);
  return c.isEmpty ? '$a-$b' : '$a-$b-$c';
}
