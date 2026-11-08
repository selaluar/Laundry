import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Label kecil berwarna, misal "Dicuci", "Lunas".
class Lencana extends StatelessWidget {
  const Lencana(this.teks, {super.key, required this.latar, required this.warna});

  final String teks;
  final Color latar;
  final Color warna;

  factory Lencana.status(Transaksi t, DateTime sekarang) {
    if (t.lewatTarget(sekarang)) {
      return const Lencana('Lewat target', latar: Warna.oranyeMuda, warna: Warna.oranye);
    }
    return switch (t.status) {
      StatusCucian.dicuci => const Lencana('Dicuci', latar: Warna.biruMuda, warna: Warna.navy),
      StatusCucian.selesai => const Lencana('Selesai', latar: Warna.tealMuda, warna: Warna.tealTinta),
      StatusCucian.diambil => const Lencana('Diambil', latar: Warna.abuMuda, warna: Warna.abuTinta),
    };
  }

  factory Lencana.bayar(Transaksi t) => t.lunas
      ? const Lencana('Lunas', latar: Warna.abuMuda, warna: Warna.abuTinta)
      : const Lencana('Belum lunas', latar: Warna.oranyeMuda, warna: Warna.oranye);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(6)),
      child: Text(teks, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: warna)),
    );
  }
}

/// Kartu nota bergaya karcis untuk daftar Beranda & Riwayat:
/// potongan nota biru dengan ikon mesin cuci, nama, total, layanan,
/// nomor WhatsApp pelanggan beserta status kabarnya, dan label status.
class NotaTile extends StatelessWidget {
  const NotaTile({
    super.key,
    required this.transaksi,
    required this.sekarang,
    required this.onTap,
    this.onKabari,
  });

  final Transaksi transaksi;
  final DateTime sekarang;
  final VoidCallback onTap;

  /// Kalau diisi, tampil tombol hijau "Kabari" (misal untuk cucian siap diambil).
  final VoidCallback? onKabari;

  @override
  Widget build(BuildContext context) {
    final t = transaksi;
    final lewat = t.lewatTarget(sekarang);
    String keterangan;
    Color warnaKet = Warna.redup;
    if (t.status == StatusCucian.dicuci) {
      final sisa = t.targetSelesaiAt.difference(sekarang);
      keterangan = lewat ? 'lewat ${lamaWaktu(sisa)}' : 'sisa ${lamaWaktu(sisa)}';
      warnaKet = lewat ? Warna.oranye : Warna.navy;
    } else {
      keterangan = hariSama(t.masukAt, sekarang) ? 'Hari ini' : tanggalPendek(t.masukAt);
    }

    final adaWa = (t.noWa ?? '').trim().isNotEmpty;
    final String statusWa;
    final Color warnaStatusWa;
    final Color latarStatusWa;
    if (!adaWa) {
      statusWa = '';
      warnaStatusWa = Warna.redup;
      latarStatusWa = Colors.transparent;
    } else if (t.waSelesaiAt != null) {
      statusWa = 'sudah dikabari';
      warnaStatusWa = Warna.hijau;
      latarStatusWa = Warna.hijauMuda;
    } else if (t.waKonfirmasiAt != null) {
      statusWa = 'terkonfirmasi';
      warnaStatusWa = Warna.abuTinta;
      latarStatusWa = Warna.abuMuda;
    } else {
      statusWa = 'belum dikabari';
      warnaStatusWa = Warna.oranye;
      latarStatusWa = const Color(0xFFFFF4EA);
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Warna.garisTipis, offset: Offset(0, 1))],
      ),
      child: Stack(
        children: [
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 80,
                      color: Warna.nota,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: const Color(0xFFD6EFFC),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Icon(Icons.local_laundry_service_outlined, size: 18, color: Warna.navy),
                          ),
                          const SizedBox(height: 6),
                          const Text('Nota', style: TextStyle(fontSize: 10, color: Warna.notaTinta)),
                          Text(t.nota, style: const TextStyle(fontSize: 21, height: 1.1, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(t.namaPelanggan,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                ),
                                const SizedBox(width: 8),
                                Text(rupiah(t.total),
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Warna.navy)),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text('${t.namaLayanan}, ${jumlahText(t.jumlah, t.satuan)}, ${t.namaDurasi}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, color: Warna.redup)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(Icons.chat_outlined, size: 14, color: adaWa ? Warna.hijau : Warna.redup),
                                const SizedBox(width: 5),
                                Text(adaWa ? t.noWa! : 'WA belum diisi',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: adaWa ? Warna.hijau : Warna.redup,
                                    )),
                                const SizedBox(width: 6),
                                if (statusWa.isNotEmpty)
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: latarStatusWa,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(statusWa,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: 11, fontWeight: FontWeight.w600, color: warnaStatusWa)),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Lencana.status(t, sekarang),
                                const SizedBox(width: 6),
                                Lencana.bayar(t),
                                const Spacer(),
                                if (onKabari == null)
                                  Flexible(
                                    child: Text(keterangan,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: warnaKet,
                                          fontWeight: t.status == StatusCucian.dicuci ? FontWeight.w600 : FontWeight.w400,
                                        )),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (onKabari != null)
            Positioned(
              right: 14,
              bottom: 11,
              child: SizedBox(
                height: 26,
                child: FilledButton.icon(
                  onPressed: onKabari,
                  style: FilledButton.styleFrom(
                    backgroundColor: Warna.hijau,
                    minimumSize: const Size(0, 26),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  icon: const Icon(Icons.chat_outlined, size: 14),
                  label: const Text('Kabari'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
