import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jemur_laundry/models/models.dart';
import 'package:jemur_laundry/utils/format.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('format rupiah dan jumlah', () {
    expect(rupiah(36000), 'Rp36.000');
    expect(ribu(8000), '8rb');
    expect(jumlahText(4.5, 'kg'), '4,5 kg');
    expect(jumlahText(2, 'pcs'), '2 pcs');
  });

  test('lama waktu dan inisial', () {
    expect(lamaWaktu(const Duration(hours: 30)), '1 hari 6 jam');
    expect(lamaWaktu(const Duration(minutes: 45)), '45 menit');
    expect(inisial('Rina Marlina'), 'RM');
    expect(inisial(''), '?');
  });

  test('membaca baris transaksi dari Supabase', () {
    final t = Transaksi.fromMap({
      'id': 'a', 'no_nota': 127, 'nota': '0127', 'pelanggan_id': 'p',
      'nama_pelanggan': 'Rina Marlina', 'no_wa': '0812 7744 3021',
      'layanan_id': 1, 'nama_layanan': 'Cuci setrika', 'satuan': 'kg', 'harga_satuan': 8000,
      'durasi_id': 1, 'nama_durasi': 'Reguler', 'durasi_jam': 48, 'biaya_tambah': 0,
      'jumlah': 4.5, 'total': 36000, 'status': 'dicuci', 'lunas': true, 'catatan': null,
      'masuk_at': '2026-10-29T02:12:00+00:00', 'target_selesai_at': '2026-10-31T02:12:00+00:00',
      'selesai_at': null, 'diambil_at': null,
    });
    expect(t.status, StatusCucian.dicuci);
    expect(t.lamaDurasi, '2 hari');
    expect(t.lewatTarget(DateTime.utc(2026, 11, 1)), isTrue);
  });

  test('waktu relatif dan nomor WA', () {
    final kini = DateTime(2026, 11, 12, 11, 25);
    expect(waktuRelatif(DateTime(2026, 11, 12, 9, 15), kini), 'Hari ini, 09.15');
    expect(waktuRelatif(DateTime(2026, 11, 13, 9, 15), kini, kapital: false), 'besok, 09.15');
    expect(waktuRelatif(DateTime(2026, 11, 11, 16, 20), kini), 'Kemarin, 16.20');
    expect(nomorRapi('081266001234'), '0812-6600-1234');
  });
}
