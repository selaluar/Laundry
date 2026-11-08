import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../data/laundry_repository.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Form transaksi baru, atau edit kalau [transaksi] diisi.
/// Setelah disimpan, layar ditutup dengan hasil berupa [Transaksi].
class FormScreen extends StatefulWidget {
  const FormScreen({super.key, this.transaksi});

  final Transaksi? transaksi;

  @override
  State<FormScreen> createState() => _FormScreenState();
}

class _FormScreenState extends State<FormScreen> {
  final _repo = LaundryRepository();
  final _nama = TextEditingController();
  final _wa = TextEditingController();
  final _catatan = TextEditingController();

  List<Layanan> _layanan = [];
  List<Durasi> _durasi = [];
  int? _layananId;
  int? _durasiId;
  double _jumlah = 1;
  bool _lunas = true;
  bool _memuat = true;
  bool _menyimpan = false;
  String? _galatNama;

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
      _lunas = t.lunas;
    }
    _nama.addListener(() => setState(() {}));
    _muatMaster();
  }

  @override
  void dispose() {
    _nama.dispose();
    _wa.dispose();
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _muatMaster() async {
    try {
      // ambil semua, lalu sembunyikan yang nonaktif kecuali yang sedang dipakai nota ini
      final hasil = await Future.wait([_repo.daftarLayanan(semua: true), _repo.daftarDurasi(semua: true)]);
      if (!mounted) return;
      setState(() {
        _layanan = (hasil[0] as List<Layanan>).where((x) => x.aktif || x.id == _layananId).toList();
        _durasi = (hasil[1] as List<Durasi>).where((x) => x.aktif || x.id == _durasiId).toList();
        _layananId ??= _layanan.isNotEmpty ? _layanan.first.id : null;
        _durasiId ??= _durasi.isNotEmpty ? _durasi.first.id : null;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _memuat = false);
      _pesan('Gagal memuat daftar layanan. Periksa koneksi internet.');
    }
  }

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

  int get _total {
    final l = _l, d = _d;
    if (l == null || d == null) return 0;
    return ((l.harga + d.biayaTambah) * _jumlah).round();
  }

  /// 4 layanan pertama tampil sebagai kotak besar, sisanya lewat tombol "Layanan lain".
  List<Layanan> get _layananUtama => _layanan.take(4).toList();
  List<Layanan> get _layananLain => _layanan.skip(4).toList();
  Layanan? get _lainDipilih {
    for (final x in _layananLain) {
      if (x.id == _layananId) return x;
    }
    return null;
  }

  void _pilihLayanan(Layanan x) {
    setState(() {
      _layananId = x.id;
      if (!x.bolehPecahan) _jumlah = _jumlah.roundToDouble().clamp(1.0, 999.0);
    });
  }

  Future<void> _bukaLayananLain() async {
    final dipilih = await showModalBottomSheet<Layanan>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Layanan lain', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final x in _layananLain)
                    ListTile(
                      title: Text(x.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                      trailing: Text('${rupiah(x.harga)} / ${x.satuan}'),
                      selected: x.id == _layananId,
                      selectedColor: Warna.navy,
                      onTap: () => Navigator.of(ctx).pop(x),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (dipilih != null) _pilihLayanan(dipilih);
  }

  double get _langkah => (_l?.bolehPecahan ?? true) ? 0.5 : 1;

  void _pesan(String teks) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks), behavior: SnackBarBehavior.floating));
  }

  Future<void> _pilihPelanggan() async {
    List<Pelanggan> daftar;
    try {
      daftar = await _repo.daftarPelanggan();
    } catch (_) {
      _pesan('Gagal memuat daftar pelanggan.');
      return;
    }
    if (!mounted) return;
    final dipilih = await showModalBottomSheet<Pelanggan>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => _PemilihPelanggan(daftar: daftar),
    );
    if (dipilih != null) {
      setState(() {
        _nama.text = dipilih.nama;
        _wa.text = dipilih.noWa ?? '';
        _galatNama = null;
      });
    }
  }

  Future<void> _simpan() async {
    if (_nama.text.trim().isEmpty) {
      setState(() => _galatNama = 'Isi nama pelanggan dulu, atau pilih dari daftar.');
      return;
    }
    if (_layananId == null || _durasiId == null) return;
    setState(() => _menyimpan = true);
    try {
      final hasil = await _repo.simpanTransaksi(
        id: widget.transaksi?.id,
        nama: _nama.text,
        noWa: _wa.text,
        layananId: _layananId!,
        durasiId: _durasiId!,
        jumlah: _jumlah,
        lunas: _lunas,
        catatan: _catatan.text,
      );
      if (mounted) Navigator.of(context).pop(hasil);
    } on PostgrestException catch (e) {
      _pesan('Gagal menyimpan: ${e.message}');
    } catch (_) {
      _pesan('Gagal menyimpan. Periksa koneksi internet.');
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaksi;
    final mulai = t?.masukAt ?? DateTime.now();
    final d = _d;
    final l = _l;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        leading: IconButton(
          tooltip: 'Tutup tanpa menyimpan',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Text(_edit ? 'Edit transaksi' : 'Transaksi baru',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        actions: [
          if (t != null)
            Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: Warna.nota, borderRadius: BorderRadius.circular(6)),
              child: Text('Nota ${t.nota}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Warna.notaTinta)),
            ),
        ],
      ),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
              children: [
                const _Judul('Pelanggan'),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _galatNama != null ? Warna.merah : Warna.garis),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: _nama.text.trim().isEmpty ? const Color(0xFFA3AAC4) : Warna.navy,
                        child: Text(inisial(_nama.text),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          children: [
                            TextField(
                              controller: _nama,
                              textCapitalization: TextCapitalization.words,
                              onChanged: (_) => setState(() => _galatNama = null),
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                              decoration: const InputDecoration.collapsed(hintText: 'Nama pelanggan'),
                            ),
                            const SizedBox(height: 4),
                            TextField(
                              controller: _wa,
                              keyboardType: TextInputType.phone,
                              style: const TextStyle(fontSize: 14, color: Warna.redup),
                              decoration: const InputDecoration.collapsed(hintText: 'Nomor WhatsApp, 08xx'),
                            ),
                          ],
                        ),
                      ),
                      IconButton.filledTonal(
                        tooltip: 'Pilih dari daftar pelanggan',
                        onPressed: _pilihPelanggan,
                        style: IconButton.styleFrom(
                          backgroundColor: Warna.latar,
                          foregroundColor: Warna.navy,
                          fixedSize: const Size(44, 44),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.person_add_alt_outlined),
                      ),
                    ],
                  ),
                ),
                if (_galatNama != null) ...[
                  const SizedBox(height: 6),
                  Text(_galatNama!, style: const TextStyle(fontSize: 13, color: Warna.merah)),
                ],
                const SizedBox(height: 16),
                const _Judul('Layanan'),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 3.6,
                  children: [
                    for (final x in _layananUtama)
                      _Pilihan(
                        dipilih: x.id == _layananId,
                        onTap: () => _pilihLayanan(x),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(x.nama,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                            ),
                            Text('${ribu(x.harga)}/${x.satuan}', style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                  ],
                ),
                if (_layananLain.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 44,
                    child: _Pilihan(
                      dipilih: _lainDipilih != null,
                      onTap: _bukaLayananLain,
                      child: Row(
                        children: [
                          Icon(_lainDipilih != null ? Icons.check_circle_outline : Icons.add_circle_outline, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _lainDipilih != null
                                  ? 'Layanan lain: ${_lainDipilih!.nama}'
                                  : 'Layanan lain (${_layananLain.length})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (_lainDipilih != null)
                            Text('${ribu(_lainDipilih!.harga)}/${_lainDipilih!.satuan}',
                                style: const TextStyle(fontSize: 12)),
                          const SizedBox(width: 4),
                          const Icon(Icons.expand_more, size: 20),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                const _Judul('Lama pengerjaan'),
                Row(
                  children: [
                    for (var i = 0; i < _durasi.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 58,
                          child: _Pilihan(
                            dipilih: _durasi[i].id == _durasiId,
                            onTap: () => setState(() => _durasiId = _durasi[i].id),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.schedule, size: 14),
                                    const SizedBox(width: 5),
                                    Text(_durasi[i].lama, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                  ],
                                ),
                                Text(
                                  _durasi[i].biayaTambah > 0
                                      ? '${_durasi[i].nama} +${ribu(_durasi[i].biayaTambah)}'
                                      : _durasi[i].nama,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (d != null) ...[
                  const SizedBox(height: 6),
                  Text('Estimasi selesai ${tanggalJam(mulai.add(Duration(hours: d.jam)))}',
                      style: const TextStyle(fontSize: 13, color: Warna.redup)),
                ],
                const SizedBox(height: 16),
                _Judul(labelJumlah(l?.satuan ?? 'kg')),
                Row(
                  children: [
                    _TombolAngka(
                      label: 'Kurangi',
                      teks: '−',
                      onTap: () => setState(() => _jumlah = (_jumlah - _langkah).clamp(_langkah, 999.0)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Warna.garis),
                        ),
                        child: Text(jumlahText(_jumlah, l?.satuan ?? 'kg'),
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _TombolAngka(
                      label: 'Tambah',
                      teks: '+',
                      onTap: () => setState(() => _jumlah = (_jumlah + _langkah).clamp(_langkah, 999.0)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const _Judul('Pembayaran'),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('Lunas')),
                    ButtonSegment(value: false, label: Text('Bayar nanti')),
                  ],
                  selected: {_lunas},
                  onSelectionChanged: (s) => setState(() => _lunas = s.first),
                ),
                const SizedBox(height: 16),
                const _Judul('Catatan'),
                TextField(
                  controller: _catatan,
                  decoration: const InputDecoration(hintText: 'Opsional, misal: jangan pakai pewangi'),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Warna.garisTipis)),
          ),
          child: Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Total', style: TextStyle(fontSize: 13, color: Warna.redup)),
                  Text(rupiah(_total), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: FilledButton(
                  onPressed: _menyimpan || _memuat ? null : _simpan,
                  child: _menyimpan
                      ? const SizedBox(
                          width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : Text(_edit ? 'Simpan perubahan' : 'Simpan transaksi'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Judul extends StatelessWidget {
  const _Judul(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(teks, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      );
}

class _Pilihan extends StatelessWidget {
  const _Pilihan({required this.dipilih, required this.onTap, required this.child});

  final bool dipilih;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final warna = dipilih ? Warna.navy : Warna.tinta;
    return Semantics(
      selected: dipilih,
      button: true,
      child: Material(
        color: dipilih ? Warna.biruMuda : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: dipilih ? Warna.navy : Warna.garis, width: dipilih ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: warna),
              child: IconTheme.merge(data: IconThemeData(color: warna), child: Center(child: child)),
            ),
          ),
        ),
      ),
    );
  }
}

class _TombolAngka extends StatelessWidget {
  const _TombolAngka({required this.label, required this.teks, required this.onTap});

  final String label;
  final String teks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 46,
      height: 46,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          backgroundColor: Colors.white,
          foregroundColor: Warna.tinta,
          side: const BorderSide(color: Warna.garis),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(teks, semanticsLabel: label, style: const TextStyle(fontSize: 22)),
      ),
    );
  }
}

class _PemilihPelanggan extends StatefulWidget {
  const _PemilihPelanggan({required this.daftar});

  final List<Pelanggan> daftar;

  @override
  State<_PemilihPelanggan> createState() => _PemilihPelangganState();
}

class _PemilihPelangganState extends State<_PemilihPelanggan> {
  String _cari = '';

  @override
  Widget build(BuildContext context) {
    final q = _cari.toLowerCase();
    final angka = _cari.replaceAll(RegExp(r'\D'), '');
    final hasil = widget.daftar.where((p) {
      if (q.isEmpty) return true;
      if (p.nama.toLowerCase().contains(q)) return true;
      return angka.isNotEmpty && (p.noWa ?? '').replaceAll(RegExp(r'\D'), '').contains(angka);
    }).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text('Pilih pelanggan', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                autofocus: false,
                onChanged: (v) => setState(() => _cari = v),
                decoration: const InputDecoration(hintText: 'Cari nama atau nomor', prefixIcon: Icon(Icons.search)),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: hasil.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('Belum ada pelanggan yang cocok. Tutup lalu ketik nama baru di formulir.',
                          style: TextStyle(color: Warna.redup)),
                    )
                  : ListView.builder(
                      itemCount: hasil.length,
                      itemBuilder: (_, i) {
                        final p = hasil[i];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Warna.navy,
                            child: Text(inisial(p.nama),
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                          ),
                          title: Text(p.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(p.noWa ?? 'Nomor belum diisi'),
                          onTap: () => Navigator.of(context).pop(p),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
