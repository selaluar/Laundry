import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/laundry_repository.dart';
import '../data/nota_pdf.dart';
import '../data/struk_printer.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/whatsapp.dart';
import '../widgets/nota_tile.dart';
import 'form_screen.dart';

/// Detail nota: progres Dicuci → Selesai → Diambil, kabar WhatsApp ke
/// pelanggan, rincian biaya, dan satu tombol untuk langkah berikutnya.
/// Setiap perubahan bisa diurungkan lewat tombol "Urungkan" di bawah layar.
class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.id, this.tawarkanKonfirmasi = false});

  final String id;

  /// true kalau dibuka tepat setelah nota baru disimpan:
  /// langsung ditawarkan mengirim rincian biaya ke WhatsApp pelanggan.
  final bool tawarkanKonfirmasi;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final _repo = LaundryRepository();
  Transaksi? _t;
  bool _memuat = true;
  bool _menyimpan = false;
  Timer? _detak;
  DateTime _sekarang = DateTime.now();

  @override
  void initState() {
    super.initState();
    _muat().then((_) => _setelahDimuat());
    // teks "harus selesai ... lagi" diperbarui tiap 30 detik
    _detak = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _sekarang = DateTime.now());
    });
  }

  @override
  void dispose() {
    _detak?.cancel();
    super.dispose();
  }

  Future<void> _muat() async {
    try {
      final t = await _repo.ambilTransaksi(widget.id);
      if (!mounted) return;
      setState(() {
        _t = t;
        _memuat = false;
        _sekarang = DateTime.now();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _memuat = false);
      _pesan('Gagal memuat nota. Periksa koneksi internet.');
    }
  }

  void _pesan(String teks, {Future<void> Function()? urungkan}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(teks),
        duration: Duration(seconds: urungkan == null ? 3 : 5),
        action: urungkan == null
            ? null
            : SnackBarAction(
                label: 'Urungkan',
                onPressed: () async {
                  try {
                    await urungkan();
                    messenger.showSnackBar(const SnackBar(content: Text('Perubahan dibatalkan.')));
                  } catch (_) {
                    messenger.showSnackBar(const SnackBar(content: Text('Gagal mengurungkan. Coba lagi.')));
                  }
                  if (mounted) await _muat();
                },
              ),
      ));
  }

  /// Menjalankan perubahan ke database dengan penanda "menyimpan".
  Future<bool> _jalankan(Future<void> Function() aksi) async {
    setState(() => _menyimpan = true);
    try {
      await aksi();
      await _muat();
      return true;
    } catch (_) {
      _pesan('Gagal menyimpan. Periksa internet, lalu coba lagi.');
      return false;
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  // ---------- Langkah status ----------

  Future<void> _maju() async {
    final t = _t;
    if (t == null) return;
    if (t.status == StatusCucian.dicuci) {
      final ok = await _jalankan(() => _repo.ubahStatus(t.id, StatusCucian.selesai));
      if (!ok) return;
      _pesan('Nota #${t.nota} ditandai siap diambil.',
          urungkan: () => _repo.ubahStatus(t.id, StatusCucian.dicuci));
      if (nomorWa(_t?.noWa) != null) await _bukaLembarWa('selesai');
      return;
    }
    if (t.status == StatusCucian.selesai) {
      if (t.lunas) {
        await _serahkan();
        return;
      }
      final pilihan = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => _LembarPilihan(
          judul: 'Nota ini belum dibayar (${rupiah(t.total)})',
          isi: 'Pilih cara bayar kalau pelanggan membayar sekarang, atau serahkan dan catat sebagai bayar nanti.',
          pilihan: const [
            ('tunai', 'Dibayar tunai, serahkan', _JenisTombol.utama),
            ('qris', 'Dibayar QRIS, serahkan', _JenisTombol.sekunder),
            ('transfer', 'Dibayar transfer, serahkan', _JenisTombol.sekunder),
            ('nanti', 'Serahkan, bayar nanti', _JenisTombol.sekunder),
          ],
        ),
      );
      if (pilihan == null) return;
      await _serahkan(metode: pilihan == 'nanti' ? null : pilihan);
    }
  }

  /// [metode] diisi kalau pelanggan membayar saat mengambil.
  Future<void> _serahkan({String? metode}) async {
    final t = _t!;
    final bayarSekarang = metode != null;
    final ok = await _jalankan(() async {
      if (bayarSekarang) await _repo.aturLunas(t.id, true, metode: metode);
      await _repo.ubahStatus(t.id, StatusCucian.diambil);
    });
    if (!ok) return;
    _pesan(bayarSekarang ? 'Pembayaran dicatat. Nota #${t.nota} sudah diserahkan.' : 'Nota #${t.nota} sudah diserahkan.',
        urungkan: () async {
      await _repo.ubahStatus(t.id, StatusCucian.selesai);
      if (bayarSekarang) await _repo.aturLunas(t.id, false);
    });
  }

  Future<void> _gantiLunas() async {
    final t = _t;
    if (t == null) return;
    if (t.lunas) {
      final ok = await _jalankan(() => _repo.aturLunas(t.id, false));
      if (!ok) return;
      _pesan('Nota #${t.nota} ditandai belum bayar.',
          urungkan: () => _repo.aturLunas(t.id, true, metode: t.metodeBayar ?? 'tunai'));
      return;
    }
    final metode = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => _LembarPilihan(
        judul: 'Catat pembayaran ${rupiah(t.total)}',
        isi: 'Pilih cara pelanggan membayar.',
        pilihan: const [
          ('tunai', 'Tunai', _JenisTombol.utama),
          ('qris', 'QRIS', _JenisTombol.sekunder),
          ('transfer', 'Transfer', _JenisTombol.sekunder),
        ],
      ),
    );
    if (metode == null) return;
    final ok = await _jalankan(() => _repo.aturLunas(t.id, true, metode: metode));
    if (!ok) return;
    _pesan('Pembayaran ${rupiah(t.total)} dicatat.', urungkan: () => _repo.aturLunas(t.id, false));
  }

  // ---------- WhatsApp ----------

  /// Pratinjau pesan sebelum WhatsApp dibuka. [jenis]: 'konfirmasi' atau 'selesai'.
  Future<void> _bukaLembarWa(String jenis) async {
    final t = _t;
    if (t == null || !mounted) return;
    final nomor = nomorWa(t.noWa);
    if (nomor == null) {
      _pesan('Nomor WhatsApp pelanggan belum diisi atau salah. Perbaiki lewat tombol Ubah.');
      return;
    }
    final pesan = jenis == 'selesai' ? pesanSelesai(t) : pesanKonfirmasi(t);
    final aksi = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _LembarWa(
        judul: jenis == 'selesai' ? 'Kabari cucian selesai' : 'Kirim rincian biaya',
        tujuan: 'Ke ${t.namaPelanggan} · WA ${nomorRapi(t.noWa)}',
        pesan: pesan,
      ),
    );
    if (aksi == 'salin') {
      await Clipboard.setData(ClipboardData(text: pesan));
      _pesan('Pesan disalin. Tempel di WhatsApp pelanggan.');
      return;
    }
    if (aksi != 'kirim') return;
    final terbuka = await bukaWhatsApp(nomor, pesan);
    if (!terbuka) {
      _pesan('WhatsApp tidak bisa dibuka di perangkat ini. Pakai tombol Salin pesan.');
      return;
    }
    try {
      await _repo.catatWhatsApp(t.id, jenis);
      await _muat();
    } catch (_) {
      // pesan tetap terkirim lewat WhatsApp; gagal mencatat tidak perlu mengganggu kasir
    }
  }

  PengaturanPrinter _printer = const PengaturanPrinter();
  bool _mencetak = false;

  Future<void> _setelahDimuat() async {
    final p = await StrukPrinter.muat();
    if (!mounted) return;
    setState(() => _printer = p);
    // Transaksi baru: cetak otomatis dulu (kalau dinyalakan), lalu tawarkan kirim WA.
    if (widget.tawarkanKonfirmasi && p.siap && p.otomatis && StrukPrinter.didukung) {
      await _cetakStruk();
    }
    await _tawarkanKonfirmasi();
  }

  Future<void> _cetakStruk() async {
    final t = _t;
    if (t == null || _mencetak) return;
    setState(() => _mencetak = true);
    _pesan('Mencetak struk nota #${t.nota}…');
    PengaturanToko? toko;
    try {
      toko = await _repo.pengaturanToko();
    } catch (_) {}
    final galat = await StrukPrinter.kirim(StrukPrinter.struk(t, toko, kertas: _printer.kertas), _printer);
    if (!mounted) return;
    setState(() => _mencetak = false);
    _pesan(galat ?? 'Struk nota #${t.nota} tercetak.');
  }

  bool _membuatPdf = false;

  /// Nota PDF A4: di Android membuka lembar bagikan (simpan ke File/Drive),
  /// di web langsung terunduh.
  Future<void> _unduhPdf() async {
    final t = _t;
    if (t == null || _membuatPdf) return;
    setState(() => _membuatPdf = true);
    try {
      PengaturanToko? toko;
      try {
        toko = await _repo.pengaturanToko();
      } catch (_) {}
      await NotaPdf.unduh(t, toko);
    } catch (_) {
      _pesan('Nota PDF gagal dibuat. Coba lagi.');
    } finally {
      if (mounted) setState(() => _membuatPdf = false);
    }
  }

  Future<void> _tawarkanKonfirmasi() async {
    final t = _t;
    if (!widget.tawarkanKonfirmasi || !mounted || t == null) return;
    if (t.waKonfirmasiAt != null || nomorWa(t.noWa) == null) return;
    await _bukaLembarWa('konfirmasi');
  }

  // ---------- Ubah & batalkan ----------

  /// Nota tidak dihapus, tetapi dibatalkan dengan alasan supaya tetap tercatat
  /// (nomor nota tidak dipakai ulang, pemilik bisa melihat siapa yang membatalkan).
  Future<void> _batalkan() async {
    final t = _t!;
    final alasan = await showDialog<String>(
      context: context,
      builder: (_) => _DialogBatal(nota: t.nota, namaPelanggan: t.namaPelanggan),
    );
    if (alasan == null) return;
    try {
      await _repo.batalkanTransaksi(t.id, alasan);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Nota #${t.nota} dibatalkan.')));
      Navigator.of(context).pop();
    } catch (_) {
      _pesan('Gagal membatalkan. Coba lagi.');
    }
  }

  Future<void> _ubah() async {
    final hasil = await Navigator.of(context).push<Transaksi>(
      MaterialPageRoute(builder: (_) => FormScreen(transaksi: _t)),
    );
    if (hasil != null) {
      await _muat();
      _pesan('Perubahan disimpan.');
    }
  }

  // ---------- Tampilan ----------

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(t == null ? 'Nota' : 'Nota #${t.nota}'),
        actions: [
          if (t != null)
            IconButton(
              tooltip: 'Unduh nota PDF',
              onPressed: _membuatPdf ? null : _unduhPdf,
              icon: const Icon(Icons.picture_as_pdf_outlined, color: Colors.white),
            ),
          if (t != null && !t.dibatalkan) ...[
            if (_printer.aktif)
              IconButton(
                tooltip: 'Cetak struk',
                onPressed: _mencetak ? null : _cetakStruk,
                icon: const Icon(Icons.print_outlined, color: Colors.white),
              ),
            IconButton(
              tooltip: 'Ubah nota',
              onPressed: _ubah,
              icon: const Icon(Icons.edit_outlined, color: Colors.white),
            ),
            IconButton(
              tooltip: 'Batalkan nota',
              onPressed: _batalkan,
              icon: const Icon(Icons.cancel_outlined, color: Color(0xFFFCA5A5)),
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : t == null
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Nota tidak ditemukan.', textAlign: TextAlign.center),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _muat,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                    children: [
                      if (t.dibatalkan) ...[
                        _BannerBatal(alasan: t.alasanBatal),
                        const SizedBox(height: 12),
                      ],
                      _KartuStatus(t: t, sekarang: _sekarang),
                      const SizedBox(height: 12),
                      _KartuKabar(
                        t: t,
                        onKonfirmasi: () => _bukaLembarWa('konfirmasi'),
                        onSelesai: () => _bukaLembarWa('selesai'),
                      ),
                      const SizedBox(height: 12),
                      _KartuRincian(
                        t: t,
                        sekarang: _sekarang,
                        onGantiLunas: _menyimpan ? null : _gantiLunas,
                      ),
                    ],
                  ),
                ),
      bottomNavigationBar: t == null
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Warna.garisTipis)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: t.status == StatusCucian.diambil
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Transaksi ini sudah selesai.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Warna.hijau)),
                        )
                      : FilledButton.icon(
                          onPressed: _menyimpan ? null : _maju,
                          icon: _menyimpan
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2.4, color: Warna.redup),
                                )
                              : const Icon(Icons.check_rounded),
                          label: Text(_menyimpan
                              ? 'Menyimpan…'
                              : (t.status == StatusCucian.dicuci ? 'Tandai siap diambil' : 'Serahkan ke pelanggan')),
                        ),
                ),
              ),
            ),
    );
  }
}

// ---------- Kartu ----------

class _Kartu extends StatelessWidget {
  const _Kartu({required this.child, this.padding = const EdgeInsets.all(16), this.tertunda = false});

  final Widget child;
  final EdgeInsets padding;

  /// Kartu bertepi oranye untuk hal yang belum dikerjakan (misal belum dikabari).
  final bool tertunda;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: tertunda ? const Color(0xFFFFFBF3) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tertunda ? Warna.oranyeTepi : Warna.garisTipis, width: tertunda ? 1.5 : 1),
        ),
        child: child,
      );
}

/// Nama, nomor WA, status, progres tiga langkah, dan keterangan waktu.
class _KartuStatus extends StatelessWidget {
  const _KartuStatus({required this.t, required this.sekarang});

  final Transaksi t;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final langkahKe = switch (t.status) {
      StatusCucian.dicuci => 0,
      StatusCucian.selesai => 1,
      StatusCucian.diambil => 2,
    };
    final waktu = keteranganWaktu(t, sekarang);
    final adaWa = (t.noWa ?? '').trim().isNotEmpty;
    return _Kartu(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.namaPelanggan, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(adaWa ? 'WA ${nomorRapi(t.noWa)}' : 'Belum ada nomor WA',
                        style: const TextStyle(fontSize: 14, color: Warna.redup)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Lencana.status(t, sekarang),
            ],
          ),
          const SizedBox(height: 14),
          Semantics(
            label: 'Status: ${Lencana.status(t, sekarang).teks}',
            excludeSemantics: true,
            child: Row(
              children: [
                for (final (i, nama) in const ['Dicuci', 'Siap diambil', 'Diambil'].indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: _Langkah(
                      nama: nama,
                      sudah: i < langkahKe || t.status == StatusCucian.diambil,
                      sekarang: i == langkahKe && t.status != StatusCucian.diambil,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          MetaWaktu(waktu.teks, mendesak: waktu.mendesak, ukuran: 14),
        ],
      ),
    );
  }
}

class _Langkah extends StatelessWidget {
  const _Langkah({required this.nama, required this.sudah, required this.sekarang});

  final String nama;
  final bool sudah;
  final bool sekarang;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 6,
          decoration: BoxDecoration(
            color: (sudah || sekarang) ? Warna.navy : const Color(0xFFDDE3EA),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(height: 8),
        Text(nama,
            style: TextStyle(
              fontSize: 13,
              fontWeight: sekarang ? FontWeight.w800 : FontWeight.w600,
              color: sekarang ? Warna.biruTinta : (sudah ? Warna.tinta : Warna.samar),
            )),
      ],
    );
  }
}

/// "Kabar ke pelanggan": rincian biaya & kabar selesai lewat WhatsApp.
class _KartuKabar extends StatelessWidget {
  const _KartuKabar({required this.t, required this.onKonfirmasi, required this.onSelesai});

  final Transaksi t;
  final VoidCallback onKonfirmasi;
  final VoidCallback onSelesai;

  @override
  Widget build(BuildContext context) {
    final adaWa = nomorWa(t.noWa) != null;
    String pengingat = '';
    if (!adaWa) {
      pengingat = 'Nomor WhatsApp pelanggan belum ada. Tambahkan lewat tombol Ubah.';
    } else if (t.status == StatusCucian.selesai && t.waSelesaiAt == null) {
      pengingat = 'Cucian sudah selesai, pelanggan belum dikabari.';
    } else if (t.status != StatusCucian.diambil && t.waKonfirmasiAt == null) {
      pengingat = 'Rincian biaya belum dikirim ke pelanggan.';
    }
    final masihDicuci = t.status == StatusCucian.dicuci;

    return _Kartu(
      tertunda: pengingat.isNotEmpty,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Kabar ke pelanggan', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              if (adaWa)
                Text('WA ${nomorRapi(t.noWa)}',
                    style: const TextStyle(fontSize: 13, color: Warna.redup, fontWeight: FontWeight.w600)),
            ],
          ),
          if (pengingat.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline_rounded, size: 16, color: Warna.oranye),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(pengingat,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Warna.oranye)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          _BarisKabar(
            judul: 'Rincian biaya',
            terkirim: t.waKonfirmasiAt,
            keteranganBelum: 'Belum dikirim',
            mati: !adaWa,
            onKirim: onKonfirmasi,
          ),
          _BarisKabar(
            judul: 'Cucian selesai',
            terkirim: t.waSelesaiAt,
            keteranganBelum: masihDicuci ? 'Bisa dikirim setelah cucian selesai' : 'Belum dikirim',
            nonaktif: masihDicuci,
            mati: !adaWa || masihDicuci,
            onKirim: onSelesai,
          ),
        ],
      ),
    );
  }
}

class _BarisKabar extends StatelessWidget {
  const _BarisKabar({
    required this.judul,
    required this.terkirim,
    required this.keteranganBelum,
    required this.mati,
    required this.onKirim,
    this.nonaktif = false,
  });

  final String judul;
  final DateTime? terkirim;
  final String keteranganBelum;

  /// true: tombol kirim tidak bisa ditekan.
  final bool mati;

  /// true: langkah ini belum waktunya (ikon abu).
  final bool nonaktif;
  final VoidCallback onKirim;

  @override
  Widget build(BuildContext context) {
    final sudah = terkirim != null;
    final Color latarIkon;
    final Color warnaIkon;
    if (nonaktif) {
      latarIkon = Warna.pemisah;
      warnaIkon = Warna.samar;
    } else if (sudah) {
      latarIkon = Warna.hijauMuda;
      warnaIkon = Warna.hijau;
    } else {
      latarIkon = Warna.oranyeMuda;
      warnaIkon = Warna.oranye;
    }
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Warna.pemisah))),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: latarIkon, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.chat_bubble_outline_rounded, size: 20, color: warnaIkon),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(judul, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(sudah ? 'Terkirim ${waktuRelatif(terkirim!, DateTime.now(), kapital: false)}' : keteranganBelum,
                    style: const TextStyle(fontSize: 13, color: Warna.redup)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: mati ? null : onKirim,
            style: gayaSekunder(tinggi: 44).copyWith(
              padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
              textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            ),
            child: Text(sudah ? 'Kirim ulang' : 'Kirim'),
          ),
        ],
      ),
    );
  }
}

/// Rincian layanan, waktu, total, dan status bayar.
class _KartuRincian extends StatelessWidget {
  const _KartuRincian({required this.t, required this.sekarang, required this.onGantiLunas});

  final Transaksi t;
  final DateTime sekarang;
  final VoidCallback? onGantiLunas;

  @override
  Widget build(BuildContext context) {
    final baris = <(String, String)>[
      ('Layanan', t.namaLayanan),
      ('Lama pengerjaan', '${t.namaDurasi} (${t.lamaDurasi})'),
      (labelJumlah(t.satuan), jumlahText(t.jumlah, namaSatuan(t.satuan))),
      (
        'Harga',
        t.biayaTambah > 0
            ? '(${rupiah(t.hargaSatuan)} + ${rupiah(t.biayaTambah)}) / ${namaSatuan(t.satuan)}'
            : '${rupiah(t.hargaSatuan)} / ${namaSatuan(t.satuan)}'
      ),
      ('Masuk', waktuRelatif(t.masukAt, sekarang)),
      ('Target selesai', waktuRelatif(t.targetSelesaiAt, sekarang)),
      if (t.selesaiAt != null) ('Selesai dicuci', waktuRelatif(t.selesaiAt!, sekarang)),
      if (t.diambilAt != null) ('Diambil', waktuRelatif(t.diambilAt!, sekarang)),
      if ((t.catatan ?? '').isNotEmpty) ('Catatan', t.catatan!),
    ];
    return _Kartu(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, nilai) in baris)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Warna.pemisah))),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 14, color: Warna.redup)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(nilai,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 14, 0, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total',
                          style: TextStyle(fontSize: 13, color: Warna.redup, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(rupiah(t.total), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      t.lunas ? 'Lunas · ${t.namaMetode ?? 'Tunai'}' : 'Belum bayar',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700, color: t.lunas ? Warna.hijau : Warna.oranye),
                    ),
                    TextButton(
                      onPressed: onGantiLunas,
                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 2)),
                      child: Text(
                        t.lunas ? 'Ubah ke belum bayar' : 'Tandai lunas',
                        style: const TextStyle(decoration: TextDecoration.underline),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Lembar bawah ----------

enum _JenisTombol { utama, sekunder, bahaya }

/// Lembar pilihan/konfirmasi. Mengembalikan kode pilihan, atau null kalau dibatalkan.
class _LembarPilihan extends StatelessWidget {
  const _LembarPilihan({required this.judul, required this.isi, required this.pilihan});

  final String judul;
  final String isi;
  final List<(String, String, _JenisTombol)> pilihan;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(judul, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(isi, style: const TextStyle(fontSize: 15, height: 1.5, color: Color(0xFF3A4856))),
            const SizedBox(height: 18),
            for (final (kode, label, jenis) in pilihan) ...[
              FilledButton(
                style: switch (jenis) {
                  _JenisTombol.utama => null,
                  _JenisTombol.sekunder => gayaSekunder(),
                  _JenisTombol.bahaya => gayaBahaya(),
                },
                onPressed: () => Navigator.pop(context, kode),
                child: Text(label),
              ),
              const SizedBox(height: 10),
            ],
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pratinjau pesan WhatsApp. Mengembalikan 'kirim', 'salin', atau null.
class _LembarWa extends StatelessWidget {
  const _LembarWa({required this.judul, required this.tujuan, required this.pesan});

  final String judul;
  final String tujuan;
  final String pesan;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(judul, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(tujuan, style: const TextStyle(fontSize: 14, color: Warna.redup)),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: const BoxDecoration(
                  color: Warna.gelembungWa,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(4),
                  ),
                ),
                child: SingleChildScrollView(
                  child: Text(pesan, style: const TextStyle(fontSize: 14, height: 1.5)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text('Pesan masih bisa diubah di WhatsApp sebelum dikirim.',
                style: TextStyle(fontSize: 13, color: Warna.redup)),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, 'kirim'),
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              label: const Text('Buka WhatsApp & kirim'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: gayaSekunder(),
                    onPressed: () => Navigator.pop(context, 'salin'),
                    child: const Text('Salin pesan'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Nanti saja'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Minta alasan pembatalan nota (wajib, minimal 3 huruf).
class _DialogBatal extends StatefulWidget {
  const _DialogBatal({required this.nota, required this.namaPelanggan});

  final String nota;
  final String namaPelanggan;

  @override
  State<_DialogBatal> createState() => _DialogBatalState();
}

class _DialogBatalState extends State<_DialogBatal> {
  final _alasan = TextEditingController();

  @override
  void dispose() {
    _alasan.dispose();
    super.dispose();
  }

  bool get _sah => _alasan.text.trim().length >= 3;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Batalkan nota #${widget.nota}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nota milik ${widget.namaPelanggan} hilang dari daftar, tetapi tetap tercatat '
            'di riwayat dan tidak bisa diubah lagi.',
            style: const TextStyle(height: 1.5),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _alasan,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Alasan batal',
              hintText: 'mis. salah input layanan',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kembali')),
        TextButton(
          onPressed: _sah ? () => Navigator.pop(context, _alasan.text.trim()) : null,
          child: Text('Batalkan nota', style: TextStyle(color: _sah ? Warna.merah : null)),
        ),
      ],
    );
  }
}

class _BannerBatal extends StatelessWidget {
  const _BannerBatal({this.alasan});

  final String? alasan;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFDEDEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF0B4AE)),
      ),
      child: Text(
        alasan == null || alasan!.isEmpty ? 'Nota ini dibatalkan.' : 'Nota ini dibatalkan: $alasan',
        style: const TextStyle(color: Warna.merah, fontWeight: FontWeight.w700),
      ),
    );
  }
}
