import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Label status berbentuk pil, misal "Sedang dicuci", "Siap diambil".
/// Status selalu ditulis dengan teks, bukan hanya warna.
class Lencana extends StatelessWidget {
  const Lencana(this.teks, {super.key, required this.latar, required this.warna, this.ikon});

  final String teks;
  final Color latar;
  final Color warna;
  final IconData? ikon;

  factory Lencana.status(Transaksi t, DateTime sekarang) => switch (t.status) {
        StatusCucian.dicuci =>
          const Lencana('Dicuci', latar: Warna.biruMuda, warna: Warna.biruTinta, ikon: Icons.schedule_rounded),
        StatusCucian.selesai =>
          const Lencana('Siap diambil', latar: Warna.hijauMuda, warna: Warna.hijau, ikon: Icons.check_circle_outline),
        StatusCucian.diambil =>
          const Lencana('Diambil', latar: Warna.abuMuda, warna: Warna.abuTinta, ikon: Icons.shopping_bag_outlined),
      };

  /// "Sudah dikabari" / "Belum dikabari" untuk cucian yang siap diambil.
  factory Lencana.kabar(Transaksi t) => t.waSelesaiAt != null
      ? const Lencana('Sudah dikabari', latar: Warna.hijauMuda, warna: Warna.hijau, ikon: Icons.chat_bubble_outline)
      : const Lencana('Belum dikabari', latar: Warna.oranyeMuda, warna: Warna.oranye, ikon: Icons.chat_bubble_outline);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ikon != null) ...[
            Icon(ikon, size: 13, color: warna),
            const SizedBox(width: 5),
          ],
          Text(teks, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: warna)),
        ],
      ),
    );
  }
}

/// Teks waktu di kartu nota, misal "Selesai besok, 09.15" atau
/// "Harus selesai 2 jam lagi". [mendesak] true kalau perlu diperhatikan.
({String teks, bool mendesak}) keteranganWaktu(Transaksi t, DateTime sekarang) {
  switch (t.status) {
    case StatusCucian.dicuci:
      final sisa = t.targetSelesaiAt.difference(sekarang);
      if (sisa.isNegative) return (teks: 'Lewat target ${lamaWaktu(sisa)}', mendesak: true);
      if (sisa.inMinutes <= 180) return (teks: 'Harus selesai ${lamaWaktu(sisa)} lagi', mendesak: true);
      return (teks: 'Selesai ${waktuRelatif(t.targetSelesaiAt, sekarang, kapital: false)}', mendesak: false);
    case StatusCucian.selesai:
      final sejak = t.selesaiAt ?? t.targetSelesaiAt;
      final teks = hariSama(sejak, sekarang)
          ? 'Siap diambil sejak ${waktuRelatif(sejak, sekarang).split(', ').last}'
          : 'Siap diambil sejak ${waktuRelatif(sejak, sekarang, kapital: false)}';
      return (teks: teks, mendesak: false);
    case StatusCucian.diambil:
      final kapan = t.diambilAt ?? t.masukAt;
      return (teks: 'Diambil ${waktuRelatif(kapan, sekarang, kapital: false)}', mendesak: false);
  }
}

/// Kartu nota untuk Beranda & Daftar nota:
/// nama + status, nomor nota + layanan + total, lalu waktu + status bayar.
class NotaTile extends StatelessWidget {
  const NotaTile({
    super.key,
    required this.transaksi,
    required this.sekarang,
    required this.onTap,
    this.tampilKabar = false,
    this.tampilBayar = true,
  });

  final Transaksi transaksi;
  final DateTime sekarang;
  final VoidCallback onTap;

  /// true: lencana kanan atas menunjukkan sudah/belum dikabari (untuk "Siap diambil").
  final bool tampilKabar;

  /// false: status bayar disembunyikan (daftar "Sedang dicuci" di Beranda).
  final bool tampilBayar;

  @override
  Widget build(BuildContext context) {
    final t = transaksi;
    final waktu = keteranganWaktu(t, sekarang);
    final lencana = tampilKabar && (t.noWa ?? '').trim().isNotEmpty ? Lencana.kabar(t) : Lencana.status(t, sekarang);

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Warna.garisTipis),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Nomor nota di kiri, seperti sobekan nota
              Container(
                width: 64,
                color: Warna.biruMuda,
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Nota', style: TextStyle(fontSize: 12, color: Warna.redup)),
                    Text(t.nota,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Warna.navy)),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(t.namaPelanggan,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          ),
                          const SizedBox(width: 8),
                          Text(rupiah(t.total), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${t.namaLayanan} ${t.namaDurasi} · ${jumlahText(t.jumlah, namaSatuan(t.satuan))}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: Warna.redup)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          lencana,
                          if (tampilBayar) LencanaBayar(lunas: t.lunas),
                        ],
                      ),
                      const SizedBox(height: 6),
                      MetaWaktu(waktu.teks, mendesak: waktu.mendesak, ukuran: 12),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Lunas" atau "Belum bayar" berbentuk pil, selalu dengan ikon dan teks.
class LencanaBayar extends StatelessWidget {
  const LencanaBayar({super.key, required this.lunas});

  final bool lunas;

  @override
  Widget build(BuildContext context) => lunas
      ? const Lencana('Lunas', latar: Color(0xFFF1F5F9), warna: Color(0xFF334155), ikon: Icons.check_rounded)
      : const Lencana('Belum bayar', latar: Warna.oranyeMuda, warna: Warna.oranye, ikon: Icons.error_outline_rounded);
}

/// Ikon jam + teks waktu. Oranye tebal kalau mendesak.
class MetaWaktu extends StatelessWidget {
  const MetaWaktu(this.teks, {super.key, this.mendesak = false, this.ukuran = 13});

  final String teks;
  final bool mendesak;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final warna = mendesak ? Warna.peringatan : Warna.redup;
    return Row(
      children: [
        Icon(Icons.schedule_rounded, size: ukuran + 2, color: warna),
        const SizedBox(width: 6),
        Flexible(
          child: Text(teks,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: ukuran,
                color: warna,
                fontWeight: mendesak ? FontWeight.w700 : FontWeight.w500,
              )),
        ),
      ],
    );
  }
}

/// "Lunas" (hijau) atau "Belum bayar" (amber).
class TeksBayar extends StatelessWidget {
  const TeksBayar({super.key, required this.lunas, this.ukuran = 13});

  final bool lunas;
  final double ukuran;

  @override
  Widget build(BuildContext context) => Text(
        lunas ? 'Lunas' : 'Belum bayar',
        style: TextStyle(fontSize: ukuran, fontWeight: FontWeight.w700, color: lunas ? Warna.hijau : Warna.oranye),
      );
}
