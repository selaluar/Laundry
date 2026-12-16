import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../data/laundry_repository.dart';
import '../data/struk_printer.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'kelola_layanan_screen.dart';
import 'printer_screen.dart';
import 'staf_screen.dart';

/// Pengaturan (prototipe F): profil usaha, layanan & harga, akun & staf,
/// template WhatsApp, ganti kata sandi, bantuan, dan keluar.
class PengaturanScreen extends StatefulWidget {
  const PengaturanScreen({super.key, required this.staf});

  final Staf staf;

  @override
  State<PengaturanScreen> createState() => _PengaturanScreenState();
}

class _PengaturanScreenState extends State<PengaturanScreen> {
  final _repo = LaundryRepository();
  PengaturanToko? _toko;
  PengaturanPrinter _printer = const PengaturanPrinter();
  bool _memuat = true;

  bool get _pemilik => widget.staf.pemilik;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    StrukPrinter.muat().then((p) {
      if (mounted) setState(() => _printer = p);
    });
    try {
      final t = await _repo.pengaturanToko();
      if (!mounted) return;
      setState(() {
        _toko = t;
        _memuat = false;
      });
    } catch (_) {
      if (mounted) setState(() => _memuat = false);
    }
  }

  void _pesan(String teks) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
  }

  void _buka(Widget layar) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => layar));

  void _segera(String fitur) => _pesan('$fitur segera hadir di versi berikutnya.');

  Future<void> _ubahProfil() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FormProfil(toko: _toko),
    );
    if (ok == true) {
      await _muat();
      _pesan('Profil usaha berhasil disimpan.');
    }
  }

  Future<void> _gantiSandi() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _FormSandi(),
    );
    if (ok == true) _pesan('Kata sandi berhasil diganti. Pakai sandi baru saat masuk berikutnya.');
  }

  Future<void> _keluar() async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari aplikasi?'),
        content: const Text('Data tetap tersimpan. Kamu perlu masuk lagi dengan email dan kata sandi.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Keluar')),
        ],
      ),
    );
    if (yakin != true || !mounted) return;
    final nav = Navigator.of(context);
    try {
      await _repo.keluar();
      nav.popUntil((r) => r.isFirst);
    } catch (_) {
      _pesan('Gagal keluar. Periksa internet, lalu coba lagi.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _toko;
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('Pengaturan')),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ---- Profil usaha ----
            _Kelompok(
              judul: 'Profil usaha',
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: _memuat
                      ? const Center(child: CircularProgressIndicator())
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: Warna.navy, borderRadius: BorderRadius.circular(12)),
                              child: const Icon(Icons.local_laundry_service_rounded, color: Colors.white),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t?.namaToko ?? 'Laundry',
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 4),
                                  _Info(Icons.place_outlined, (t?.alamat ?? '').isEmpty ? 'Alamat belum diisi' : t!.alamat!),
                                  _Info(Icons.phone_outlined,
                                      (t?.noWa ?? '').isEmpty ? 'Nomor WA belum diisi' : nomorRapi(t!.noWa)),
                                  _Info(Icons.schedule_rounded, (t?.jamBuka ?? '').isEmpty ? 'Jam buka belum diisi' : t!.jamBuka),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
                if (_pemilik)
                  _Baris(ikon: Icons.edit_outlined, judul: 'Ubah profil usaha', onTap: _ubahProfil),
              ],
            ),
            const SizedBox(height: 16),

            // ---- Usaha (pemilik) ----
            if (_pemilik) ...[
              _Kelompok(
                judul: 'Usaha',
                children: [
                  _Baris(
                    ikon: Icons.sell_outlined,
                    judul: 'Layanan & harga',
                    ket: 'Jenis layanan, harga per kg/pcs, durasi',
                    onTap: () => _buka(const KelolaLayananScreen()),
                  ),
                  _Baris(
                    ikon: Icons.group_outlined,
                    judul: 'Akun & staf',
                    ket: 'Tambah kasir, nonaktifkan akun',
                    onTap: () => _buka(StafScreen(saya: widget.staf)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],

            // ---- Nota & perangkat ----
            _Kelompok(
              judul: 'Nota & perangkat',
              children: [
                _Baris(
                  ikon: Icons.chat_outlined,
                  judul: 'Template pesan WhatsApp',
                  ket: 'Pesan konfirmasi & siap diambil',
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => _ContohWa(toko: _toko),
                  ),
                ),
                _Baris(
                  ikon: Icons.print_outlined,
                  judul: 'Printer struk',
                  ket: !_printer.aktif
                      ? 'Nonaktif'
                      : ((_printer.mac ?? '').isEmpty ? 'Aktif · printer belum dipilih' : 'Aktif · ${_printer.nama}'),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrinterScreen()));
                    final p = await StrukPrinter.muat();
                    if (mounted) setState(() => _printer = p);
                  },
                ),
                _Baris(
                  ikon: Icons.dark_mode_outlined,
                  judul: 'Tema gelap',
                  ket: 'Segera hadir',
                  onTap: () => _segera('Tema gelap'),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ---- Akun ----
            _Kelompok(
              judul: 'Akun',
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: Warna.biruMuda,
                        child: Text(inisial(widget.staf.nama.isEmpty ? (widget.staf.email ?? '?') : widget.staf.nama),
                            style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.navy)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.staf.nama.isEmpty ? 'Tanpa nama' : widget.staf.nama,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                            Text('${_pemilik ? 'Pemilik' : 'Kasir'} · ${widget.staf.email ?? ''}',
                                style: const TextStyle(fontSize: 13, color: Warna.redup)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _Baris(ikon: Icons.lock_outline_rounded, judul: 'Ganti kata sandi', onTap: _gantiSandi),
              ],
            ),
            const SizedBox(height: 16),

            // ---- Bantuan ----
            const _Kelompok(
              judul: 'Bantuan',
              children: [
                _Tanya(
                  'Bagaimana kalau salah input nota?',
                  'Buka nota, ketuk ikon pensil untuk mengubah. Kalau nota memang tidak jadi, '
                      'pilih "Batalkan nota" dan tulis alasannya. Nota tidak dihapus supaya laporan tetap jujur.',
                ),
                _Tanya(
                  'Pelanggan bayar belakangan, bagaimana?',
                  'Pilih "Bayar nanti" saat membuat transaksi. Saat pelanggan membayar, buka notanya dan '
                      'ketuk "Tandai lunas", lalu pilih Tunai, QRIS, atau Transfer.',
                ),
                _Tanya(
                  'Berat cucian ada komanya, bisa?',
                  'Bisa. Ketik langsung misalnya 4,85, atau pakai tombol − / + yang naik turun 0,1 kg.',
                ),
                _Tanya(
                  'Kenapa pelanggan tidak bisa dihapus?',
                  'Supaya riwayat nota dan laporan tidak hilang. Pelanggan yang sudah tidak datang bisa diarsipkan '
                      'dari halaman detailnya, dan bisa dipulihkan kapan saja.',
                ),
                _Tanya(
                  'Lupa kata sandi?',
                  'Kasir minta pemilik membuat ulang akun dari menu Akun & staf. '
                      'Pemilik bisa mengganti sandi lewat menu Ganti kata sandi selama masih masuk.',
                ),
              ],
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: Warna.merah,
                side: const BorderSide(color: Color(0xFFFCA5A5), width: 1.5),
              ),
              onPressed: _keluar,
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Keluar'),
            ),
            const SizedBox(height: 12),
            const Center(child: Text('Versi 1.0.0', style: TextStyle(fontSize: 12, color: Warna.redup))),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

// ---------- Lembar profil usaha ----------

class _FormProfil extends StatefulWidget {
  const _FormProfil({this.toko});

  final PengaturanToko? toko;

  @override
  State<_FormProfil> createState() => _FormProfilState();
}

class _FormProfilState extends State<_FormProfil> {
  final _repo = LaundryRepository();
  late final _nama = TextEditingController(text: widget.toko?.namaToko ?? '');
  late final _alamat = TextEditingController(text: widget.toko?.alamat ?? '');
  late final _wa = TextEditingController(text: widget.toko?.noWa ?? '');
  late final _jam = TextEditingController(text: widget.toko?.jamBuka ?? '');
  bool _menyimpan = false;
  String? _galat;

  @override
  void dispose() {
    _nama.dispose();
    _alamat.dispose();
    _wa.dispose();
    _jam.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    if (_nama.text.trim().isEmpty) {
      setState(() => _galat = 'Nama toko wajib diisi.');
      return;
    }
    final d = _wa.text.replaceAll(RegExp(r'\D'), '');
    if (d.isNotEmpty && d.length < 10) {
      setState(() => _galat = 'Nomor WA terlalu pendek. Contoh: 0812-3456-7890.');
      return;
    }
    setState(() {
      _menyimpan = true;
      _galat = null;
    });
    try {
      await _repo.simpanProfilToko(namaToko: _nama.text, alamat: _alamat.text, noWa: _wa.text, jamBuka: _jam.text);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      setState(() => _galat = 'Gagal menyimpan. Periksa internet, lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 16),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Ubah profil usaha', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Ditampilkan di struk, nota PDF, dan pesan WhatsApp.',
                  style: TextStyle(fontSize: 13, color: Warna.redup)),
              const SizedBox(height: 16),
              TextField(
                controller: _nama,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nama toko', hintText: 'mis. Laundry Ajo'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _alamat,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Alamat', hintText: 'mis. Jl. Sudirman No. 12'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _wa,
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]'))],
                decoration: const InputDecoration(labelText: 'Nomor WhatsApp toko', hintText: '0812-3456-7890'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _jam,
                decoration: const InputDecoration(labelText: 'Jam buka', hintText: 'mis. Setiap hari 07.00–21.00'),
              ),
              if (_galat != null) ...[
                const SizedBox(height: 10),
                Text(_galat!, style: const TextStyle(fontSize: 13, color: Warna.merah, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 18),
              FilledButton(onPressed: _menyimpan ? null : _simpan, child: Text(_menyimpan ? 'Menyimpan…' : 'Simpan')),
              const SizedBox(height: 6),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Batal'),
              ),
            ],
          ),
        ),
      );
}

// ---------- Lembar ganti sandi ----------

class _FormSandi extends StatefulWidget {
  const _FormSandi();

  @override
  State<_FormSandi> createState() => _FormSandiState();
}

class _FormSandiState extends State<_FormSandi> {
  final _repo = LaundryRepository();
  final _baru = TextEditingController();
  final _ulang = TextEditingController();
  bool _lihat = false;
  bool _menyimpan = false;
  String? _galat;

  @override
  void dispose() {
    _baru.dispose();
    _ulang.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    if (_baru.text.length < 8) {
      setState(() => _galat = 'Kata sandi minimal 8 karakter.');
      return;
    }
    if (_baru.text != _ulang.text) {
      setState(() => _galat = 'Ulangi kata sandi belum sama.');
      return;
    }
    setState(() {
      _menyimpan = true;
      _galat = null;
    });
    try {
      await _repo.gantiSandi(_baru.text);
      if (mounted) Navigator.pop(context, true);
    } on AuthException catch (e) {
      setState(() => _galat = e.message.toLowerCase().contains('different')
          ? 'Kata sandi baru harus berbeda dari yang lama.'
          : 'Gagal mengganti sandi: ${e.message}');
    } catch (_) {
      setState(() => _galat = 'Gagal mengganti sandi. Periksa internet, lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 16),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Ganti kata sandi', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              TextField(
                controller: _baru,
                obscureText: !_lihat,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Kata sandi baru',
                  helperText: 'Minimal 8 karakter',
                  suffixIcon: IconButton(
                    tooltip: _lihat ? 'Sembunyikan' : 'Tampilkan',
                    onPressed: () => setState(() => _lihat = !_lihat),
                    icon: Icon(_lihat ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ulang,
                obscureText: !_lihat,
                decoration: const InputDecoration(labelText: 'Ulangi kata sandi baru'),
              ),
              if (_galat != null) ...[
                const SizedBox(height: 10),
                Text(_galat!, style: const TextStyle(fontSize: 13, color: Warna.merah, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _menyimpan ? null : _simpan,
                child: Text(_menyimpan ? 'Menyimpan…' : 'Simpan sandi baru'),
              ),
              const SizedBox(height: 6),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Batal'),
              ),
            ],
          ),
        ),
      );
}

// ---------- Contoh pesan WA ----------

class _ContohWa extends StatelessWidget {
  const _ContohWa({this.toko});

  final PengaturanToko? toko;

  @override
  Widget build(BuildContext context) {
    final nama = toko?.namaToko ?? 'Laundry';
    final konfirmasi = 'Halo Budi, terima kasih sudah mencuci di $nama.\n\n'
        'Nota 0128\nCuci setrika · Reguler · 4,85 kg\nTotal Rp58.200 (belum bayar)\n'
        'Perkiraan selesai: Kamis, 27 Nov, 15.00';
    final selesai = 'Halo Budi, cucian nota 0128 sudah siap diambil di $nama.\n'
        'Total Rp58.200 (belum bayar).${(toko?.jamBuka ?? '').isEmpty ? '' : '\nJam buka: ${toko!.jamBuka}'}';
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          const Text('Template pesan WhatsApp', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Contoh isi pesan. Nama, nota, layanan, dan total terisi otomatis dari nota.',
              style: TextStyle(fontSize: 13, color: Warna.redup)),
          const SizedBox(height: 16),
          const Text('Saat nota dibuat', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          _Gelembung(konfirmasi),
          const SizedBox(height: 16),
          const Text('Saat siap diambil', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          _Gelembung(selesai),
          const SizedBox(height: 12),
          const Text('Mengubah isi template sendiri segera hadir.', style: TextStyle(fontSize: 12, color: Warna.redup)),
        ],
      ),
    );
  }
}

class _Gelembung extends StatelessWidget {
  const _Gelembung(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Warna.gelembungWa, borderRadius: BorderRadius.circular(12)),
        child: Text(teks, style: const TextStyle(fontSize: 14, height: 1.45)),
      );
}

// ---------- Komponen ----------

class _Kelompok extends StatelessWidget {
  const _Kelompok({required this.judul, required this.children});

  final String judul;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(judul.toUpperCase(),
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: Warna.redup)),
          ),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: Warna.pemisah),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      );
}

class _Baris extends StatelessWidget {
  const _Baris({required this.ikon, required this.judul, this.ket, required this.onTap});

  final IconData ikon;
  final String judul;
  final String? ket;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(ikon, color: Warna.navy),
        title: Text(judul, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        subtitle: ket == null ? null : Text(ket!, style: const TextStyle(fontSize: 13, color: Warna.redup)),
        trailing: const Icon(Icons.chevron_right_rounded, color: Warna.redup),
        onTap: onTap,
      );
}

class _Info extends StatelessWidget {
  const _Info(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(ikon, size: 16, color: Warna.redup),
            const SizedBox(width: 6),
            Expanded(child: Text(teks, style: const TextStyle(fontSize: 13, color: Warna.abuTinta))),
          ],
        ),
      );
}

class _Tanya extends StatelessWidget {
  const _Tanya(this.tanya, this.jawab);

  final String tanya;
  final String jawab;

  @override
  Widget build(BuildContext context) => Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          title: Text(tanya, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(jawab, style: const TextStyle(fontSize: 14, color: Warna.abuTinta, height: 1.5))],
        ),
      );
}
