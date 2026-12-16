import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/models.dart';
import '../utils/format.dart';

/// Nota PDF ukuran A4 untuk satu transaksi, mirip invoice toko:
/// kepala toko, data nota, tabel layanan, total, dan catatan.
class NotaPdf {
  NotaPdf._();

  static final _tgl = DateFormat('dd-MM-yyyy HH.mm', 'id_ID');
  static const _navy = PdfColor.fromInt(0xFF0F2C59);
  static const _garis = PdfColor.fromInt(0xFF9AA7B5);

  /// Nama file, contoh: Nota-0127-Budi.pdf
  static String namaFile(Transaksi t) {
    final nama = t.namaPelanggan.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-');
    return 'Nota-${t.nota}-$nama.pdf';
  }

  /// Membuat PDF lalu membuka lembar bagikan (Android) atau mengunduhnya (web),
  /// sehingga kasir bisa menyimpannya ke File, Drive, atau mengirimnya.
  static Future<void> unduh(Transaksi t, PengaturanToko? toko) async {
    final bytes = await buat(t, toko);
    await Printing.sharePdf(bytes: bytes, filename: namaFile(t));
  }

  static Future<Uint8List> buat(Transaksi t, PengaturanToko? toko) async {
    final namaToko = (toko?.namaToko ?? 'Laundry').toUpperCase();
    final hargaSatuan = t.hargaSatuan + t.biayaTambah;
    final status = t.dibatalkan ? 'Dibatalkan' : t.status.label;
    final bayar = t.lunas
        ? 'Lunas${t.namaMetode == null ? '' : ' (${t.namaMetode})'}'
        : 'Belum bayar';
    final selesai = t.selesaiAt ?? t.targetSelesaiAt;

    final doc = pw.Document(title: 'Nota ${t.nota}', author: toko?.namaToko ?? 'Laundry');
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 36),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Kepala toko
            pw.Text(_aman(namaToko),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: _navy)),
            if ((toko?.alamat ?? '').trim().isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 4),
                child: pw.Text(_aman(toko!.alamat!.trim()),
                    textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 10.5)),
              ),
            if ((toko?.noWa ?? '').trim().isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 2),
                child: pw.Text('WhatsApp: ${_aman(nomorRapi(toko!.noWa))}',
                    textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 10.5)),
              ),
            pw.SizedBox(height: 10),
            pw.Divider(color: _navy, thickness: 1.2),
            pw.SizedBox(height: 6),

            // Data nota, dua kolom
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: _info([
                    ['Nomor Nota', '#${t.nota}'],
                    ['Nama Pelanggan', t.namaPelanggan],
                    ['No. Telepon', (t.noWa ?? '').isEmpty ? '-' : nomorRapi(t.noWa)],
                  ]),
                ),
                pw.SizedBox(width: 16),
                pw.Expanded(
                  child: _info([
                    ['Tanggal Terima', _tgl.format(t.masukAt.toLocal())],
                    [t.selesaiAt == null ? 'Target Selesai' : 'Tanggal Selesai', _tgl.format(selesai.toLocal())],
                    ['Status', status],
                  ]),
                ),
              ],
            ),
            pw.SizedBox(height: 12),

            // Tabel layanan
            pw.Table(
              border: pw.TableBorder.all(color: _garis, width: 0.7),
              columnWidths: const {
                0: pw.FixedColumnWidth(26),
                1: pw.FlexColumnWidth(3.2),
                2: pw.FlexColumnWidth(1.6),
                3: pw.FlexColumnWidth(1.3),
                4: pw.FlexColumnWidth(1.6),
                5: pw.FlexColumnWidth(1.7),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _navy),
                  children: [
                    for (final judul in ['No', 'Layanan', 'Durasi', 'Jumlah', 'Harga', 'Total'])
                      _sel(judul, tebal: true, warna: PdfColors.white, tengah: true),
                  ],
                ),
                pw.TableRow(children: [
                  _sel('1', tengah: true),
                  _sel(t.namaLayanan),
                  _sel('${t.namaDurasi} (${t.lamaDurasi})'),
                  _sel(jumlahText(t.jumlah, namaSatuan(t.satuan)), kanan: true),
                  _sel(rupiah(hargaSatuan), kanan: true),
                  _sel(rupiah(t.total), kanan: true),
                ]),
              ],
            ),
            pw.Table(
              border: const pw.TableBorder(
                left: pw.BorderSide(color: _garis, width: 0.7),
                right: pw.BorderSide(color: _garis, width: 0.7),
                bottom: pw.BorderSide(color: _garis, width: 0.7),
                verticalInside: pw.BorderSide(color: _garis, width: 0.7),
              ),
              columnWidths: const {0: pw.FlexColumnWidth(7.7), 1: pw.FlexColumnWidth(1.7)},
              children: [
                pw.TableRow(children: [
                  _sel('Grand Total', tebal: true, kanan: true),
                  _sel(rupiah(t.total), tebal: true, kanan: true),
                ]),
                pw.TableRow(children: [
                  _sel('Pembayaran', kanan: true),
                  _sel(bayar, kanan: true, warna: t.lunas ? PdfColors.green800 : PdfColors.red800),
                ]),
              ],
            ),

            if ((t.catatan ?? '').trim().isNotEmpty) ...[
              pw.SizedBox(height: 10),
              pw.Text('Catatan: ${_aman(t.catatan!.trim())}', style: const pw.TextStyle(fontSize: 10.5)),
            ],
            if (t.dibatalkan && (t.alasanBatal ?? '').trim().isNotEmpty) ...[
              pw.SizedBox(height: 6),
              pw.Text('Alasan dibatalkan: ${_aman(t.alasanBatal!.trim())}',
                  style: const pw.TextStyle(fontSize: 10.5, color: PdfColors.red800)),
            ],

            // Catatan bawah
            pw.SizedBox(height: 14),
            pw.Text('Note:', style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            _poin('Terima kasih telah menggunakan jasa ${toko?.namaToko ?? 'kami'}.'),
            _poin('Simpan nota ini dan tunjukkan saat mengambil cucian.'),
            if ((toko?.jamBuka ?? '').trim().isNotEmpty) _poin('Jam buka: ${toko!.jamBuka.trim()}'),
            pw.Spacer(),
            pw.Text('Dicetak ${_tgl.format(DateTime.now())}',
                textAlign: pw.TextAlign.right,
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
          ],
        ),
      ),
    );
    return doc.save();
  }

  static pw.Widget _info(List<List<String>> baris) => pw.Table(
        columnWidths: const {0: pw.FixedColumnWidth(92), 1: pw.FlexColumnWidth()},
        children: [
          for (final b in baris)
            pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                child: pw.Text(b[0], style: const pw.TextStyle(fontSize: 10.5)),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                child: pw.Text(': ${_aman(b[1])}', style: const pw.TextStyle(fontSize: 10.5)),
              ),
            ]),
        ],
      );

  static pw.Widget _sel(
    String teks, {
    bool tebal = false,
    bool tengah = false,
    bool kanan = false,
    PdfColor? warna,
  }) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: pw.Text(
          _aman(teks),
          textAlign: tengah
              ? pw.TextAlign.center
              : kanan
                  ? pw.TextAlign.right
                  : pw.TextAlign.left,
          style: pw.TextStyle(
            fontSize: 10,
            fontWeight: tebal ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: warna,
          ),
        ),
      );

  static pw.Widget _poin(String teks) => pw.Padding(
        padding: const pw.EdgeInsets.only(left: 12, bottom: 2),
        child: pw.Text('- ${_aman(teks)}', style: const pw.TextStyle(fontSize: 10)),
      );

  /// Font bawaan PDF (Helvetica) hanya mengenal huruf Latin dasar.
  /// Simbol lain diganti agar tidak muncul sebagai kotak kosong.
  static String _aman(String s) => s
      .replaceAll('²', '2')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll('·', '-')
      .replaceAll(' ', ' ')
      .replaceAll(RegExp(r'[^\x20-\x7EÀ-ÿ]'), '');
}
