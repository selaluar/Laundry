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

/// Kartu nota bergaya karcis untuk daftar Beranda & Riwayat.
class NotaTile extends StatelessWidget {
  const NotaTile({super.key, required this.transaksi, required this.sekarang, required this.onTap});

  final Transaksi transaksi;
  final DateTime sekarang;
  final VoidCallback onTap;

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

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 76,
                color: Warna.nota,
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Nota', style: TextStyle(fontSize: 11, color: Warna.notaTinta)),
                    Text(t.nota, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
                          Text(rupiah(t.total), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${t.namaLayanan}, ${jumlahText(t.jumlah, t.satuan)}, ${t.namaDurasi}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, color: Warna.redup)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Lencana.status(t, sekarang),
                          const SizedBox(width: 6),
                          Lencana.bayar(t),
                          const Spacer(),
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
    );
  }
}
