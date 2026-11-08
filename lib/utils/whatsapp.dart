import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models/models.dart';
import 'format.dart';

/// Ubah nomor yang diketik kasir menjadi format WhatsApp internasional.
/// "0812 7744 3021" / "+62 812..." / "812..." -> "6281277443021".
/// Mengembalikan null kalau nomornya kosong atau terlalu pendek.
String? nomorWa(String? nomor) {
  var n = (nomor ?? '').replaceAll(RegExp(r'\D'), '');
  if (n.startsWith('0')) n = '62${n.substring(1)}';
  if (n.startsWith('8')) n = '62$n';
  return n.length < 9 ? null : n;
}

String _bayar(Transaksi t) =>
    t.lunas ? '${rupiah(t.total)} (sudah lunas)' : '${rupiah(t.total)} (dibayar saat pengambilan)';

/// Pesan saat pesanan diterima: rincian, biaya, dan perkiraan selesai.
String pesanKonfirmasi(Transaksi t) {
  final b = StringBuffer()
    ..writeln('Halo ${t.namaPelanggan}, pesanan laundry kamu di ${AppConfig.namaToko} sudah kami terima.')
    ..writeln()
    ..writeln('No. nota: ${t.nota}')
    ..writeln('Layanan: ${t.namaLayanan} (${t.namaDurasi} ${t.lamaDurasi})')
    ..writeln('${labelJumlah(t.satuan)}: ${jumlahText(t.jumlah, t.satuan)}')
    ..writeln('Total: ${_bayar(t)}')
    ..writeln('Perkiraan selesai: ${tanggalJam(t.targetSelesaiAt)}');
  if ((t.catatan ?? '').isNotEmpty) b.writeln('Catatan: ${t.catatan}');
  b
    ..writeln()
    ..write('Kami kabari lagi lewat WhatsApp kalau sudah selesai. Terima kasih!');
  return b.toString();
}

/// Pesan saat cucian selesai dan siap diambil.
String pesanSelesai(Transaksi t) {
  final b = StringBuffer()
    ..writeln('Halo ${t.namaPelanggan}, cucian kamu sudah SELESAI dan siap diambil.')
    ..writeln()
    ..writeln('No. nota: ${t.nota}')
    ..writeln('Layanan: ${t.namaLayanan}, ${jumlahText(t.jumlah, t.satuan)}')
    ..writeln('Total: ${_bayar(t)}')
    ..writeln()
    ..write('Silakan diambil di ${AppConfig.namaToko}. Terima kasih sudah mempercayakan cucianmu kepada kami!');
  return b.toString();
}

/// Pesan umum sesuai status terakhir (tombol "Kirim nota").
String pesanStatus(Transaksi t) => switch (t.status) {
      StatusCucian.dicuci => pesanKonfirmasi(t),
      StatusCucian.selesai => pesanSelesai(t),
      StatusCucian.diambil =>
        'Halo ${t.namaPelanggan}, nota ${t.nota} (${t.namaLayanan}) sudah diambil. '
            'Terima kasih sudah memakai ${AppConfig.namaToko}!',
    };

/// Membuka WhatsApp dengan pesan yang sudah terisi. Kasir tinggal menekan Kirim.
Future<bool> bukaWhatsApp(String nomor, String pesan) {
  final uri = Uri.parse('https://wa.me/$nomor?text=${Uri.encodeComponent(pesan)}');
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
