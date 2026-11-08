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
String jumlahText(num q, String satuan) {
  final s = q == q.roundToDouble() ? q.toInt().toString() : q.toString().replaceAll('.', ',');
  return '$s $satuan';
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
