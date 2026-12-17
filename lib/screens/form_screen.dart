import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Formulir nota baru, atau ubah nota kalau [transaksi] diisi.
/// Setelah disimpan, layar ditutup dengan hasil berupa [Transaksi].
///
/// Mencegah kesalahan sejak awal: layanan & lama pengerjaan dipilih (tidak
/// diketik), berat bisa diketik sampai 2 angka di belakang koma (mis. 4,85 kg)
/// atau diubah dengan tombol − / +, dan sebelum disimpan kasir melihat
/// ringkasan transaksi dulu (prototipe B).
class FormScreen extends StatefulWidget {
  const FormScreen({super.key, this.transaksi, this.pelangganAwal});

  final Transaksi? transaksi;

  /// Isi otomatis nama & nomor WA (dari halaman Pelanggan).
  final Pelanggan? pelangganAwal;

  @override
  State<FormScreen> createState() => _FormScreenState();
}

class _FormScreenState extends State<FormScreen> {
  final _repo = LaundryRepository();
  final _nama = TextEditingController();
  final _wa = TextEditingController();
  final _catatan = TextEditingController();
  final _fokusNama = FocusNode();
  final _fokusWa = FocusNode();

  List<Layanan> _layanan = [];
  List<Durasi> _durasi = [];
  List<Pelanggan> _pelanggan = [];
  int? _layananId;
  int? _durasiId;
  double _jumlah = 1;

  /// null = bayar nanti; 'tunai' | 'qris' | 'transfer' = lunas dengan cara itu.
  String? _metode;
  bool _memuat = true;
  bool _menyimpan = false;

  /// true setelah kasir memilih pelanggan lama dari saran.
  bool _pelangganLama = false;

  /// true setelah kolom WA pernah ditinggalkan (galat baru ditampilkan setelah itu).
  bool _sentuhWa = false;

  bool get _edit => widget.transaksi != null;

  @override
  void initState() {
    super.initState();
    final t = widget.transaksi;
    if (t != null) {
      _nama.text = t.namaPelanggan;
      _wa.text = t.noWa ?? '';
      _catatan.text = t.catatan ?? '';
      _layananId = t.layananId;
      _durasiId = t.durasiId;
      _jumlah = t.jumlah;
      _metode = t.lunas ? (t.metodeBayar ?? 'tunai') : null;
      _sentuhWa = true;
    }
    final p = widget.pelangganAwal;
    if (t == null && p != null) {
      _nama.text = p.nama;
      _wa.text = p.noWa ?? '';
      _pelangganLama = true;
      _sentuhWa = true;
    }
    _fokusNama.addListener(() => setState(() {}));
    _fokusWa.addListener(() {
      if (!_fokusWa.hasFocus) setState(() => _sentuhWa = true);
    });
    _muatMaster();
  }

  @override
  void dispose() {
    _nama.dispose();
    _wa.dispose();
    _catatan.dispose();
    _fokusNama.dispose();
    _fokusWa.dispose();
    super.dispose();
  }

  Future<void> _muatMaster() async {
    try {
      // ambil semua, lalu sembunyikan yang nonaktif kecuali yang sedang dipakai nota ini
      final hasil = await Future.wait([
        _repo.daftarLayanan(semua: true),
        _repo.daftarDurasi(semua: true),
        _repo.daftarPelanggan(),
      ]);
      if (!mounted) return;
      setState(() {
        _layanan = (hasil[0] as List<Layanan>).where((x) => x.aktif || x.id == _layananId).toList();
        _durasi = (hasil[1] as List<Durasi>).where((x) => x.aktif || x.id == _durasiId).toList();
        _pelanggan = hasil[2] as List<Pelanggan>;
        _layananId ??= _layanan.isNotEmpty ? _layanan.first.id : null;
        // Harga layanan sudah termasuk pengerjaan biasa. Nota baru mulai dari
        // durasi aktif yang biaya tambahnya paling kecil (Reguler, Rp0).
        // Pilihan Express hanya muncul untuk layanan yang boleh express.
        _durasiId ??= _durasiBawaan()?.id;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _memuat = false);
      _pesan('Gagal memuat daftar layanan. Periksa koneksi internet.');
    }
  }

  Durasi? _durasiBawaan() {
    final aktif = _durasi.where((x) => x.aktif).toList();
    if (aktif.isEmpty) return null;
    aktif.sort((a, b) => a.biayaTambah.compareTo(b.biayaTambah));
    return aktif.first;
  }

  // ---------- Nilai turunan ----------

  /// Pilihan Lama pengerjaan tampil kalau layanan boleh express dan ada
  /// lebih dari satu durasi aktif (Reguler + minimal satu Express).
  List<Durasi> get _durasiTampil => _durasi.where((x) => x.aktif || x.id == _durasiId).toList();

  bool get _tampilExpress =>
      (_l?.bolehExpress ?? false) && _durasi.where((x) => x.aktif).length > 1;

  Layanan? get _l {
    for (final x in _layanan) {
      if (x.id == _layananId) return x;
    }
    return null;
  }

  Durasi? get _d {
    for (final x in _durasi) {
      if (x.id == _durasiId) return x;
    }
    return null;
  }

  int get _hargaSatuan => (_l?.harga ?? 0) + (_d?.biayaTambah ?? 0);

  int get _total => (_hargaSatuan * _jumlah).round();

  bool get _lunas => _metode != null;

  double get _langkah => (_l?.bolehPecahan ?? true) ? 0.1 : 1;

  static double _bulat2(double x) => (x * 100).round() / 100;

  String get _satuan => _l?.satuan ?? 'kg';

  bool get _namaOk => _nama.text.trim().length >= 2;

  String get _waAngka => _wa.text.replaceAll(RegExp(r'\D'), '');

  /// Nomor WA boleh kosong (pelanggan tanpa WhatsApp), tapi kalau diisi harus benar.
  bool get _waSalah {
    final d = _waAngka;
    if (d.isEmpty) return false;
    final awalanBenar = d.startsWith('0') || d.startsWith('62') || d.startsWith('8');
    return d.length < 10 || d.length > 14 || !awalanBenar;
  }

  bool get _bisaSimpan => _namaOk && !_waSalah && _layananId != null && _durasiId != null && !_menyimpan;

  String get _alasan {
    if (!_namaOk) return 'Isi nama pelanggan (minimal 2 huruf) agar nota bisa disimpan.';
    if (_waSalah) return 'Perbaiki nomor WhatsApp pelanggan dulu, atau kosongkan.';
    return '';
  }

  bool get _kotor =>
      !_edit && (_nama.text.trim().isNotEmpty || _wa.text.trim().isNotEmpty || _catatan.text.trim().isNotEmpty);

  /// Pelanggan lama yang namanya atau nomornya cocok dengan yang sedang diketik.
  List<Pelanggan> get _saran {
    if (_pelangganLama || !_fokusNama.hasFocus) return const [];
    final q = _nama.text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _pelanggan
        .where((p) => p.nama.toLowerCase().contains(q) && p.nama.toLowerCase() != q)
        .take(3)
        .toList();
  }

  // ---------- Aksi ----------

  void _pesan(String teks) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
  }

  void _pakaiPelanggan(Pelanggan p) {
    setState(() {
      _nama.text = p.nama;
      _wa.text = p.noWa ?? '';
      _pelangganLama = true;
      _sentuhWa = true;
    });
    _fokusNama.unfocus();
  }

  void _pilihLayanan(Layanan x) {
    setState(() {
      _layananId = x.id;
      // layanan tanpa express selalu memakai durasi biasa
      if (!x.bolehExpress) _durasiId = _durasiBawaan()?.id ?? _durasiId;
      if (!x.bolehPecahan) _jumlah = _jumlah.roundToDouble().clamp(1.0, 999.0);
    });
  }

  void _ubahJumlah(int arah) {
    setState(() {
      final baru = _bulat2(_jumlah + arah * _langkah);
      _jumlah = baru.clamp(_langkah, 999.0);
    });
  }

  /// Ketuk angka untuk mengetik jumlah langsung (lebih cepat untuk cucian berat).
  Future<void> _ketikJumlah() async {
    final c = TextEditingController(text: jumlahText(_jumlah, '').trim());
    final hasil = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(labelJumlah(_satuan)),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          decoration: InputDecoration(suffixText: namaSatuan(_satuan), hintText: 'mis. 4,85'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Pakai')),
        ],
      ),
    );
    if (hasil == null) return;
    final teks = hasil.trim().replaceAll(',', '.');
    final angka = double.tryParse(teks);
    final pecahan = _l?.bolehPecahan ?? true;
    final desimal = teks.contains('.') ? teks.split('.').last.length : 0;
    if (angka == null || angka <= 0) {
      _pesan('Isi angka lebih dari 0, misalnya 3,45.');
      return;
    }
    if (pecahan && desimal > 2) {
      _pesan('Paling banyak 2 angka di belakang koma, misalnya 4,85.');
      return;
    }
    if (!pecahan && desimal > 0) {
      _pesan('${labelJumlah(_satuan)} harus bilangan bulat, misalnya 2.');
      return;
    }
    setState(() {
      var j = pecahan ? _bulat2(angka) : angka.roundToDouble();
      if (j < _langkah) j = _langkah;
      _jumlah = j.clamp(_langkah, 999.0);
    });
  }

  Future<void> _tutup() async {
    if (!_kotor) {
      Navigator.of(context).pop();
      return;
    }
    final buang = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => const _LembarKonfirmasi(
        judul: 'Buang nota yang belum disimpan?',
        isi: 'Isian yang sudah diketik akan hilang dan tidak bisa dikembalikan.',
        utama: 'Buang isian',
        bahaya: true,
        batal: 'Lanjut mengisi',
      ),
    );
    if (buang == true && mounted) Navigator.of(context).pop();
  }

  /// Tampilkan ringkasan dulu; transaksi baru disimpan kalau kasir menekan Simpan.
  Future<void> _lihatRingkasan() async {
    if (!_bisaSimpan) return;
    final l = _l;
    final d = _d;
    if (l == null || d == null) return;
    final mulai = widget.transaksi?.masukAt ?? DateTime.now();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _LembarRingkasan(
        judul: _edit ? 'Ringkasan perubahan' : 'Ringkasan transaksi',
        baris: [
          ('Pelanggan', _nama.text.trim()),
          ('Nomor WhatsApp', _waAngka.isEmpty ? 'Tidak diisi' : nomorRapi(_waAngka)),
          ('Layanan', d.biayaTambah > 0 ? '${l.nama} (${d.nama})' : l.nama),
          (labelJumlah(_satuan), jumlahText(_jumlah, namaSatuan(_satuan))),
          (
            'Harga',
            d.biayaTambah > 0
                ? '(${rupiah(l.harga)} + ${rupiah(d.biayaTambah)}) / ${namaSatuan(_satuan)}'
                : '${rupiah(l.harga)} / ${namaSatuan(_satuan)}'
          ),
          ('Pembayaran', _lunas ? 'Lunas · ${_namaMetode(_metode)}' : 'Belum bayar'),
          ('Estimasi selesai', tanggalJam(mulai.add(Duration(hours: d.jam)))),
          ('Catatan', _catatan.text.trim().isEmpty ? '-' : _catatan.text.trim()),
        ],
        total: rupiah(_total),
        tombol: _edit ? 'Simpan perubahan' : 'Simpan transaksi',
      ),
    );
    if (ok == true) await _simpan();
  }

  static String _namaMetode(String? m) => switch (m) {
        'tunai' => 'Tunai',
        'qris' => 'QRIS',
        'transfer' => 'Transfer',
        _ => 'Bayar nanti',
      };

  Future<void> _simpan() async {
    if (!_bisaSimpan) return;
    setState(() => _menyimpan = true);
    try {
      final hasil = await _repo.simpanTransaksi(
        id: widget.transaksi?.id,
        nama: _nama.text.trim(),
        noWa: _waAngka,
        layananId: _layananId!,
        durasiId: _durasiId!,
        jumlah: _jumlah,
        lunas: _lunas,
        catatan: _catatan.text,
        metodeBayar: _metode,
      );
      if (mounted) Navigator.of(context).pop(hasil);
    } on PostgrestException catch (e) {
      _pesan('Gagal menyimpan: ${e.message}');
    } catch (_) {
      _pesan('Gagal menyimpan. Periksa koneksi internet, lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  // ---------- Tampilan ----------

  @override
  Widget build(BuildContext context) {
    final t = widget.transaksi;
    final mulai = t?.masukAt ?? DateTime.now();
    final d = _d;
    final waGalat = _sentuhWa && _waSalah;
    final saran = _saran;

    return PopScope(
      canPop: !_kotor,
      onPopInvokedWithResult: (sudahTutup, _) {
        if (!sudahTutup) _tutup();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Tutup formulir nota',
            icon: const Icon(Icons.close_rounded),
            onPressed: _tutup,
          ),
          titleSpacing: 0,
          title: Text(_edit ? 'Ubah nota #${t!.nota}' : 'Transaksi baru'),
          actions: const [
            Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'Tanda '),
                    TextSpan(text: '*', style: TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w700)),
                    TextSpan(text: ' wajib'),
                  ]),
                  style: TextStyle(fontSize: 13, color: Warna.teksNavy),
                ),
              ),
            ),
          ],
        ),
        body: _memuat
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                children: [
                  // ---------- 1. Pelanggan ----------
                  const _Judul('1. Pelanggan'),
                  const _Label('Nama pelanggan', wajib: true),
                  TextField(
                    controller: _nama,
                    focusNode: _fokusNama,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() => _pelangganLama = false),
                    decoration: const InputDecoration(hintText: 'Ketik nama, mis. Rina'),
                  ),
                  if (saran.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _KotakSaran(saran: saran, onPilih: _pakaiPelanggan),
                  ],
                  if (_pelangganLama) ...[
                    const SizedBox(height: 8),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: _Pil(
                        teks: 'Pelanggan lama · nomor WA terisi otomatis',
                        latar: Warna.hijauMuda,
                        warna: Warna.hijau,
                        ikon: Icons.check_rounded,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const _Label('Nomor WhatsApp'),
                  TextField(
                    controller: _wa,
                    focusNode: _fokusWa,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]'))],
                    onChanged: (_) => setState(() => _pelangganLama = false),
                    decoration: InputDecoration(
                      hintText: '0812 3456 7890',
                      enabledBorder: waGalat
                          ? OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Warna.merah, width: 1.5),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (waGalat)
                    const _Galat('Nomor WA belum benar. Gunakan 10–13 angka yang diawali 08, contoh 0812 3456 7890.')
                  else
                    const Text('Untuk mengirim rincian biaya dan kabar saat cucian selesai.',
                        style: TextStyle(fontSize: 13, color: Warna.redup)),

                  // ---------- 2. Layanan ----------
                  const SizedBox(height: 28),
                  const _Judul('2. Layanan'),
                  ..._kelompokLayanan(),

                  // ---------- 3. Lama pengerjaan (khusus layanan express) ----------
                  if (_tampilExpress) ...[
                    const SizedBox(height: 28),
                    const _Judul('3. Lama pengerjaan'),
                    Row(
                      children: [
                        for (var i = 0; i < _durasiTampil.length; i++) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: _Opsi(
                              dipilih: _durasiTampil[i].id == _durasiId,
                              onTap: () => setState(() => _durasiId = _durasiTampil[i].id),
                              judul: _durasiTampil[i].nama,
                              ket: _durasiTampil[i].lama,
                              ket2: _durasiTampil[i].biayaTambah > 0
                                  ? '+${rupiah(_durasiTampil[i].biayaTambah)}/${namaSatuan(_satuan)}'
                                  : 'Tanpa biaya',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (d != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.schedule_rounded, size: 15, color: Warna.redup),
                        const SizedBox(width: 6),
                        Text('Perkiraan selesai: ${waktuRelatif(mulai.add(Duration(hours: d.jam)), DateTime.now())}',
                            style: const TextStyle(fontSize: 13, color: Warna.redup, fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ],

                  // ---------- 3. Jumlah ----------
                  const SizedBox(height: 28),
                  _Judul('${_tampilExpress ? 4 : 3}. ${_satuan == 'kg' ? 'Berat cucian' : labelJumlah(_satuan)}'),
                  Row(
                    children: [
                      _TombolLangkah(
                        ikon: Icons.remove_rounded,
                        label: 'Kurangi ${jumlahText(_langkah, _satuan)}',
                        onTap: _jumlah > _langkah ? () => _ubahJumlah(-1) : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: '${jumlahText(_jumlah, _satuan)}. Ketuk untuk mengetik jumlah.',
                          excludeSemantics: true,
                          child: Material(
                            color: Warna.latar,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: _ketikJumlah,
                              child: SizedBox(
                                height: 56,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Text(jumlahText(_jumlah, '').trim(),
                                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                                    const SizedBox(width: 6),
                                    Text(namaSatuan(_satuan),
                                        style: const TextStyle(
                                            fontSize: 16, fontWeight: FontWeight.w600, color: Warna.redup)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _TombolLangkah(
                        ikon: Icons.add_rounded,
                        label: 'Tambah ${jumlahText(_langkah, _satuan)}',
                        onTap: _jumlah < 999 ? () => _ubahJumlah(1) : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    (_l?.bolehPecahan ?? true)
                        ? 'Ketuk angka untuk mengetik hasil timbangan, mis. 4,85 ${namaSatuan(_satuan)}. '
                            'Tombol − / + mengubah 0,1 ${namaSatuan(_satuan)}.'
                        : 'Tombol − / + mengubah 1 ${namaSatuan(_satuan)}. Ketuk angka untuk mengetik.',
                    style: const TextStyle(fontSize: 13, color: Warna.redup),
                  ),

                  // ---------- 5. Pembayaran ----------
                  const SizedBox(height: 28),
                  _Judul('${_tampilExpress ? 5 : 4}. Metode pembayaran'),
                  LayoutBuilder(
                    builder: (context, c) {
                      final lebar = (c.maxWidth - 10) / 2;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final m in const [null, 'tunai', 'qris', 'transfer'])
                            SizedBox(
                              width: lebar,
                              child: _Opsi(
                                dipilih: _metode == m,
                                onTap: () => setState(() => _metode = m),
                                judul: _namaMetode(m),
                                tengah: true,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _lunas ? 'Nota dicatat lunas dengan ${_namaMetode(_metode)}.' : 'Pelanggan membayar saat mengambil cucian.',
                    style: const TextStyle(fontSize: 13, color: Warna.redup),
                  ),

                  // ---------- Catatan ----------
                  const SizedBox(height: 28),
                  const _Label('Catatan', keterangan: '(opsional)'),
                  TextField(
                    controller: _catatan,
                    minLines: 2,
                    maxLines: 4,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(hintText: 'mis. kemeja putih dipisah'),
                  ),
                ],
              ),
        bottomNavigationBar: _memuat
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
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Expanded(
                              child: Text('${jumlahText(_jumlah, namaSatuan(_satuan))} × ${rupiah(_hargaSatuan)}',
                                  style: const TextStyle(fontSize: 14, color: Warna.redup)),
                            ),
                            Semantics(
                              liveRegion: true,
                              child: Text(rupiah(_total),
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: _bisaSimpan ? _lihatRingkasan : null,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_menyimpan) ...[
                                const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2.4, color: Warna.redup),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Text(_menyimpan ? 'Menyimpan…' : 'Lihat ringkasan'),
                            ],
                          ),
                        ),
                        if (_alasan.isNotEmpty && !_menyimpan) ...[
                          const SizedBox(height: 10),
                          Text(_alasan,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13, color: Warna.redup)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  /// Layanan dikelompokkan (Kiloan, Perlengkapan rumah, Barang khusus) supaya
  /// mudah ditemukan, masing-masing dalam kotak 2 kolom.
  List<Widget> _kelompokLayanan() {
    final urutan = [...Layanan.pilihanKelompok.keys, null];
    final hasil = <Widget>[];
    for (final k in urutan) {
      final isi = _layanan
          .where((x) => k == null ? !Layanan.pilihanKelompok.containsKey(x.kelompok) : x.kelompok == k)
          .toList();
      if (isi.isEmpty) continue;
      if (hasil.isNotEmpty) hasil.add(const SizedBox(height: 14));
      final adaKelompok = _layanan.any((x) => Layanan.pilihanKelompok.containsKey(x.kelompok));
      if (adaKelompok) {
        hasil.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(isi.first.namaKelompok,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Warna.redup)),
        ));
      }
      hasil.add(LayoutBuilder(
        builder: (context, c) {
          final lebar = (c.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final x in isi)
                SizedBox(
                  width: lebar,
                  child: _Opsi(
                    dipilih: x.id == _layananId,
                    onTap: () => _pilihLayanan(x),
                    judul: x.nama,
                    ket: '${rupiah(x.harga)}/${namaSatuan(x.satuan)}',
                  ),
                ),
            ],
          );
        },
      ));
    }
    if (hasil.isEmpty) {
      hasil.add(const Text('Belum ada layanan aktif. Pemilik bisa menambahkannya di menu Kelola layanan & harga.',
          style: TextStyle(fontSize: 14, color: Warna.redup)));
    }
    return hasil;
  }
}

// ---------- Komponen kecil ----------

class _Judul extends StatelessWidget {
  const _Judul(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Semantics(
          header: true,
          child: Text(teks, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        ),
      );
}

class _Label extends StatelessWidget {
  const _Label(this.teks, {this.wajib = false, this.keterangan});

  final String teks;
  final bool wajib;
  final String? keterangan;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: teks),
            if (wajib) const TextSpan(text: ' *', style: TextStyle(color: Warna.merah)),
            if (keterangan != null)
              TextSpan(text: ' $keterangan', style: const TextStyle(color: Warna.redup, fontWeight: FontWeight.w500)),
          ]),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      );
}

class _Galat extends StatelessWidget {
  const _Galat(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(Icons.error_outline_rounded, size: 16, color: Warna.merah),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(teks,
                  style: const TextStyle(fontSize: 13, color: Warna.merah, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}

class _Pil extends StatelessWidget {
  const _Pil({required this.teks, required this.latar, required this.warna, this.ikon});

  final String teks;
  final Color latar;
  final Color warna;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ikon != null) ...[Icon(ikon, size: 14, color: warna), const SizedBox(width: 6)],
            Flexible(
              child: Text(teks, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: warna)),
            ),
          ],
        ),
      );
}

/// Kotak saran pelanggan lama saat mengetik nama.
class _KotakSaran extends StatelessWidget {
  const _KotakSaran({required this.saran, required this.onPilih});

  final List<Pelanggan> saran;
  final ValueChanged<Pelanggan> onPilih;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Warna.garisTipis),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: Text('Pernah datang — ketuk untuk memakai datanya',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Warna.redup)),
          ),
          for (final p in saran)
            Material(
              color: Colors.white,
              child: InkWell(
                onTap: () => onPilih(p),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: Warna.pemisah))),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 18,
                        backgroundColor: Warna.biruMuda,
                        child: Icon(Icons.person_outline_rounded, size: 18, color: Warna.biruTinta),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.nama, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                            Text((p.noWa ?? '').isEmpty ? 'Tanpa nomor WA' : nomorRapi(p.noWa),
                                style: const TextStyle(fontSize: 13, color: Warna.redup)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kotak pilihan (layanan, lama pengerjaan, pembayaran).
class _Opsi extends StatelessWidget {
  const _Opsi({
    required this.dipilih,
    required this.onTap,
    required this.judul,
    this.ket,
    this.ket2,
    this.tengah = false,
  });

  final bool dipilih;
  final VoidCallback onTap;
  final String judul;
  final String? ket;
  final String? ket2;
  final bool tengah;

  @override
  Widget build(BuildContext context) {
    final warnaKet = dipilih ? Warna.biruTinta : Warna.redup;
    return Semantics(
      button: true,
      selected: dipilih,
      child: Material(
        color: dipilih ? Warna.biruPilih : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: dipilih ? Warna.navy : Warna.garis, width: dipilih ? 2 : 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: tengah ? 52 : 64),
            padding: const EdgeInsets.all(12),
            alignment: tengah ? Alignment.center : Alignment.centerLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: tengah ? CrossAxisAlignment.center : CrossAxisAlignment.start,
              children: [
                Text(judul,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                if (ket != null) ...[
                  const SizedBox(height: 2),
                  Text(ket!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: warnaKet)),
                ],
                if (ket2 != null)
                  Text(ket2!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: warnaKet)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TombolLangkah extends StatelessWidget {
  const _TombolLangkah({required this.ikon, required this.label, required this.onTap});

  final IconData ikon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      height: 56,
      child: IconButton(
        tooltip: label,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: Warna.biruMuda,
          foregroundColor: Warna.biruTinta,
          disabledBackgroundColor: Warna.pemisah,
          disabledForegroundColor: const Color(0xFF8A96A3),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        icon: Icon(ikon, size: 24),
      ),
    );
  }
}

/// Lembar konfirmasi di bawah layar. Mengembalikan true kalau tombol utama ditekan.
class _LembarKonfirmasi extends StatelessWidget {
  const _LembarKonfirmasi({
    required this.judul,
    required this.isi,
    required this.utama,
    required this.batal,
    this.bahaya = false,
  });

  final String judul;
  final String isi;
  final String utama;
  final String batal;
  final bool bahaya;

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
            FilledButton(
              style: bahaya ? gayaBahaya() : null,
              onPressed: () => Navigator.pop(context, true),
              child: Text(utama),
            ),
            const SizedBox(height: 8),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () => Navigator.pop(context, false),
              child: Text(batal),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ringkasan sebelum menyimpan. Mengembalikan true kalau kasir menekan tombol simpan.
class _LembarRingkasan extends StatelessWidget {
  const _LembarRingkasan({
    required this.judul,
    required this.baris,
    required this.total,
    required this.tombol,
  });

  final String judul;
  final List<(String, String)> baris;
  final String total;
  final String tombol;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(judul, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Periksa sebelum menyimpan.', style: TextStyle(fontSize: 14, color: Warna.redup)),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final (label, nilai) in baris)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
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
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(child: Text('Total bayar', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                Text(total, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Warna.navy)),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Warna.biruMuda, borderRadius: BorderRadius.circular(12)),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: Warna.biruTinta),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Harga dikunci saat transaksi disimpan. Kalau harga layanan naik nanti, nota ini tidak ikut berubah.',
                      style: TextStyle(fontSize: 13, height: 1.4, color: Color(0xFF1E3A5F)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tombol)),
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Ubah data'),
            ),
          ],
        ),
      ),
    );
  }
}
