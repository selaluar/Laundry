import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Kartu "Status cucian": Diterima → Dicuci (timer) → Selesai → Diambil.
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({super.key, required this.transaksi, required this.sekarang});

  final Transaksi transaksi;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final t = transaksi;
    final sudahSelesai = t.status != StatusCucian.dicuci;

    final langkah = <_Langkah>[
      _Langkah(
        judul: 'Diterima',
        ikon: _Ikon.selesaiCentang,
        keterangan: tanggalJam(t.masukAt),
        warnaGaris: sudahSelesai ? Warna.hijau : Warna.navy,
      ),
      if (t.status == StatusCucian.dicuci)
        _Langkah(judul: 'Dicuci', ikon: _Ikon.aktifJam, timer: true, warnaGaris: Warna.garisTipis)
      else
        _Langkah(
          judul: 'Dicuci',
          ikon: _Ikon.selesaiJam,
          keterangan: 'Selesai dalam ${lamaWaktu((t.selesaiAt ?? sekarang).difference(t.masukAt))}',
          warnaGaris: Warna.hijau,
        ),
      if (sudahSelesai)
        _Langkah(
          judul: 'Selesai',
          ikon: _Ikon.selesaiJam,
          keterangan: t.selesaiAt == null ? '-' : tanggalJam(t.selesaiAt!),
          warnaGaris: t.status == StatusCucian.diambil ? Warna.hijau : Warna.garisTipis,
        )
      else
        _Langkah(
          judul: 'Selesai',
          ikon: _Ikon.tungguJam,
          keterangan: 'Target ${tanggalJam(t.targetSelesaiAt)}',
          warnaGaris: Warna.garisTipis,
        ),
      if (t.status == StatusCucian.diambil)
        _Langkah(
          judul: 'Diambil',
          ikon: _Ikon.selesaiCentang,
          keterangan: t.diambilAt == null ? '-' : tanggalJam(t.diambilAt!),
        )
      else
        _Langkah(
          judul: 'Diambil',
          ikon: _Ikon.tungguCentang,
          keterangan: t.status == StatusCucian.selesai ? 'Siap diambil pelanggan' : 'Menunggu cucian selesai',
        ),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Status cucian', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: sudahSelesai ? Warna.hijauMuda : Warna.biruMuda,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.schedule, size: 14, color: sudahSelesai ? Warna.hijau : Warna.navy),
                    const SizedBox(width: 5),
                    Text('${t.namaDurasi} ${t.lamaDurasi}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: sudahSelesai ? Warna.hijau : Warna.navy,
                        )),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < langkah.length; i++)
            _BarisLangkah(
              langkah: langkah[i],
              terakhir: i == langkah.length - 1,
              transaksi: t,
              sekarang: sekarang,
            ),
        ],
      ),
    );
  }
}

enum _Ikon { selesaiCentang, selesaiJam, aktifJam, tungguJam, tungguCentang }

class _Langkah {
  const _Langkah({
    required this.judul,
    required this.ikon,
    this.keterangan,
    this.timer = false,
    this.warnaGaris = Warna.garisTipis,
  });

  final String judul;
  final _Ikon ikon;
  final String? keterangan;
  final bool timer;
  final Color warnaGaris;
}

class _BarisLangkah extends StatelessWidget {
  const _BarisLangkah({
    required this.langkah,
    required this.terakhir,
    required this.transaksi,
    required this.sekarang,
  });

  final _Langkah langkah;
  final bool terakhir;
  final Transaksi transaksi;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final redup = langkah.ikon == _Ikon.tungguJam || langkah.ikon == _Ikon.tungguCentang;
    final aktif = langkah.ikon == _Ikon.aktifJam;
    final lewat = transaksi.lewatTarget(sekarang);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                _lingkaran(langkah.ikon),
                if (!terakhir)
                  Expanded(child: Container(width: 2, constraints: const BoxConstraints(minHeight: 8), color: langkah.warnaGaris)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: terakhir ? 0 : 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(langkah.judul,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: aktif ? Warna.navy : (redup ? Warna.redup : Warna.tinta),
                            )),
                      ),
                      if (langkah.timer)
                        Text(lewat ? 'lewat target' : 'sisa waktu',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: lewat ? Warna.oranye : Warna.redup,
                            )),
                    ],
                  ),
                  if (langkah.keterangan != null) ...[
                    const SizedBox(height: 2),
                    Text(langkah.keterangan!, style: const TextStyle(fontSize: 13, color: Warna.redup)),
                  ],
                  if (langkah.timer) ...[
                    const SizedBox(height: 8),
                    _Hitungmundur(transaksi: transaksi, sekarang: sekarang),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lingkaran(_Ikon ikon) {
    switch (ikon) {
      case _Ikon.selesaiCentang:
        return const _Bulat(latar: Warna.hijauMuda, warna: Warna.hijau, ikon: Icons.check_rounded);
      case _Ikon.selesaiJam:
        return const _Bulat(latar: Warna.hijauMuda, warna: Warna.hijau, ikon: Icons.schedule_rounded, centang: true);
      case _Ikon.aktifJam:
        return const _Bulat(latar: Warna.navy, warna: Colors.white, ikon: Icons.schedule_rounded);
      case _Ikon.tungguJam:
        return const _Bulat(latar: Colors.white, warna: Color(0xFF8A91AD), ikon: Icons.schedule_rounded, garis: true);
      case _Ikon.tungguCentang:
        return const _Bulat(latar: Colors.white, warna: Color(0xFF8A91AD), ikon: Icons.check_rounded, garis: true);
    }
  }
}

class _Bulat extends StatelessWidget {
  const _Bulat({required this.latar, required this.warna, required this.ikon, this.garis = false, this.centang = false});

  final Color latar;
  final Color warna;
  final IconData ikon;
  final bool garis;
  final bool centang;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: latar,
        shape: BoxShape.circle,
        border: garis ? Border.all(color: Warna.garis) : null,
      ),
      child: centang
          // jam dengan centang kecil: tanda "selesai tepat waktu"
          ? Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.schedule_rounded, size: 17, color: warna),
                Positioned(
                  right: 3,
                  bottom: 3,
                  child: Container(
                    decoration: BoxDecoration(color: latar, shape: BoxShape.circle),
                    child: Icon(Icons.check_circle_rounded, size: 11, color: warna),
                  ),
                ),
              ],
            )
          : Icon(ikon, size: 17, color: warna),
    );
  }
}

class _Hitungmundur extends StatelessWidget {
  const _Hitungmundur({required this.transaksi, required this.sekarang});

  final Transaksi transaksi;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final t = transaksi;
    final lewat = t.lewatTarget(sekarang);
    final selisih = t.targetSelesaiAt.difference(sekarang).abs();
    final menit = selisih.inMinutes;
    final total = Duration(hours: t.durasiJam).inSeconds;
    final berjalan = sekarang.difference(t.masukAt).inSeconds;
    final persen = (berjalan / total).clamp(0.02, 1.0);

    Widget kotak(int nilai, String satuan) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: lewat ? const Color(0xFFFFF4EA) : Warna.latar,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                Text('$nilai',
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: lewat ? Warna.oranye : Warna.tinta,
                    )),
                Text(satuan, style: const TextStyle(fontSize: 12, color: Warna.redup)),
              ],
            ),
          ),
        );

    return Column(
      children: [
        Row(
          children: [
            kotak(menit ~/ 1440, 'hari'),
            const SizedBox(width: 6),
            kotak((menit % 1440) ~/ 60, 'jam'),
            const SizedBox(width: 6),
            kotak(menit % 60, 'menit'),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: persen.toDouble(),
            minHeight: 6,
            backgroundColor: Warna.garisTipis,
            color: lewat ? const Color(0xFFC2570C) : Warna.navy,
          ),
        ),
      ],
    );
  }
}
