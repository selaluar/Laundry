import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../utils/format.dart';

/// Pengaturan printer struk. Disimpan di HP masing-masing (bukan di database),
/// karena setiap HP kasir bisa tersambung ke printer yang berbeda.
class PengaturanPrinter {
  const PengaturanPrinter({
    this.aktif = false,
    this.mac,
    this.nama,
    this.kertas = 58,
    this.otomatis = true,
  });

  /// Fitur cetak struk dinyalakan atau tidak.
  final bool aktif;

  /// Alamat Bluetooth printer yang dipilih.
  final String? mac;
  final String? nama;

  /// Lebar kertas: 58 atau 80 mm.
  final int kertas;

  /// Cetak otomatis setelah transaksi baru disimpan.
  final bool otomatis;

  bool get siap => aktif && (mac ?? '').isNotEmpty;

  PengaturanPrinter salin({bool? aktif, String? mac, String? nama, int? kertas, bool? otomatis}) => PengaturanPrinter(
        aktif: aktif ?? this.aktif,
        mac: mac ?? this.mac,
        nama: nama ?? this.nama,
        kertas: kertas ?? this.kertas,
        otomatis: otomatis ?? this.otomatis,
      );
}

/// Printer yang sudah dipasangkan (paired) di pengaturan Bluetooth HP.
class PrinterBluetooth {
  const PrinterBluetooth(this.nama, this.mac);
  final String nama;
  final String mac;
}

/// Cetak struk ke printer thermal Bluetooth (ESC/POS), khusus aplikasi Android.
class StrukPrinter {
  StrukPrinter._();

  static const _kAktif = 'printer_aktif';
  static const _kMac = 'printer_mac';
  static const _kNama = 'printer_nama';
  static const _kKertas = 'printer_kertas';
  static const _kOtomatis = 'printer_otomatis';

  /// Printer Bluetooth hanya bisa dipakai di aplikasi Android, bukan di browser.
  static bool get didukung => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<PengaturanPrinter> muat() async {
    final p = await SharedPreferences.getInstance();
    return PengaturanPrinter(
      aktif: p.getBool(_kAktif) ?? false,
      mac: p.getString(_kMac),
      nama: p.getString(_kNama),
      kertas: p.getInt(_kKertas) ?? 58,
      otomatis: p.getBool(_kOtomatis) ?? true,
    );
  }

  static Future<void> simpan(PengaturanPrinter x) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kAktif, x.aktif);
    await p.setInt(_kKertas, x.kertas);
    await p.setBool(_kOtomatis, x.otomatis);
    if ((x.mac ?? '').isEmpty) {
      await p.remove(_kMac);
      await p.remove(_kNama);
    } else {
      await p.setString(_kMac, x.mac!);
      await p.setString(_kNama, x.nama ?? x.mac!);
    }
  }

  /// Minta izin Bluetooth dan pastikan Bluetooth menyala.
  /// Mengembalikan pesan galat, atau null kalau siap.
  static Future<String?> siapkan() async {
    if (!didukung) return 'Cetak struk hanya bisa dari aplikasi Android, bukan dari browser.';
    try {
      final izin = await [Permission.bluetoothConnect, Permission.bluetoothScan].request();
      if (izin.values.any((s) => s.isPermanentlyDenied)) {
        return 'Izin Bluetooth ditolak. Buka Pengaturan HP → Aplikasi → Laundry Isih Express → Izin, lalu izinkan "Perangkat di sekitar".';
      }
      if (izin.values.any((s) => s.isDenied)) {
        return 'Aplikasi butuh izin Bluetooth ("Perangkat di sekitar") untuk mencetak struk.';
      }
      if (!await PrintBluetoothThermal.bluetoothEnabled) {
        return 'Bluetooth HP masih mati. Nyalakan Bluetooth, lalu coba lagi.';
      }
      return null;
    } catch (_) {
      return 'Bluetooth tidak bisa dipakai di perangkat ini.';
    }
  }

  /// Daftar printer yang sudah dipasangkan di pengaturan Bluetooth HP.
  static Future<List<PrinterBluetooth>> daftarPrinter() async {
    final daftar = await PrintBluetoothThermal.pairedBluetooths;
    return [for (final b in daftar) PrinterBluetooth(b.name, b.macAdress)];
  }

  /// Kirim data ke printer. Mengembalikan pesan galat, atau null kalau berhasil.
  static Future<String?> kirim(List<int> data, PengaturanPrinter p) async {
    if (!p.aktif) return 'Fitur cetak struk sedang nonaktif. Nyalakan di Pengaturan → Printer struk.';
    if ((p.mac ?? '').isEmpty) return 'Belum ada printer yang dipilih. Pilih di Pengaturan → Printer struk.';
    final galat = await siapkan();
    if (galat != null) return galat;
    try {
      var tersambung = await PrintBluetoothThermal.connectionStatus;
      if (!tersambung) {
        tersambung = await PrintBluetoothThermal.connect(macPrinterAddress: p.mac!);
      }
      if (!tersambung) {
        return 'Tidak bisa tersambung ke ${p.nama ?? 'printer'}. Pastikan printer menyala dan dekat dengan HP.';
      }
      final ok = await PrintBluetoothThermal.writeBytes(data);
      return ok ? null : 'Gagal mengirim struk ke printer. Coba lagi.';
    } catch (_) {
      return 'Gagal mencetak. Pastikan printer menyala, lalu coba lagi.';
    }
  }

  // ---------- Isi struk ----------

  static int _lebar(int kertas) => kertas >= 80 ? 48 : 32;

  /// Struk satu nota.
  static List<int> struk(Transaksi t, PengaturanToko? toko, {int kertas = 58}) {
    final s = _Esc(_lebar(kertas));
    final tgl = DateFormat('dd/MM/yyyy HH.mm', 'id_ID');
    final hargaSatuan = t.hargaSatuan + t.biayaTambah;
    final satuan = namaSatuan(t.satuan);

    s.tengah();
    s.besar(true);
    s.tebal(true);
    s.teks(toko?.namaToko ?? 'Laundry');
    s.besar(false);
    s.tebal(false);
    if ((toko?.alamat ?? '').isNotEmpty) s.teks(toko!.alamat!);
    if ((toko?.noWa ?? '').isNotEmpty) s.teks('WA ${nomorRapi(toko!.noWa)}');
    s.kiri();
    s.garis();
    s.pasangan('Nota', '#${t.nota}');
    s.pasangan('Masuk', tgl.format(t.masukAt.toLocal()));
    s.pasangan('Pelanggan', t.namaPelanggan);
    s.garis();
    s.teks('${t.namaLayanan} (${t.namaDurasi})');
    s.baris('${angkaDesimal(t.jumlah)} $satuan x ${rupiah(hargaSatuan)}', rupiah(t.total));
    s.garis();
    s.tebal(true);
    s.baris('TOTAL', rupiah(t.total));
    s.tebal(false);
    s.pasangan('Status', t.lunas ? 'Lunas${t.namaMetode == null ? '' : ' - ${t.namaMetode}'}' : 'BELUM BAYAR');
    s.pasangan('Selesai', tgl.format(t.targetSelesaiAt.toLocal()));
    if ((t.catatan ?? '').trim().isNotEmpty) s.teks('Catatan: ${t.catatan!.trim()}');
    s.garis();
    s.tengah();
    s.teks('Terima kasih');
    s.teks('Bawa struk ini saat mengambil cucian');
    if ((toko?.jamBuka ?? '').isNotEmpty) s.teks('Jam buka: ${toko!.jamBuka}');
    s.selesai();
    return s.data;
  }

  /// Struk percobaan dari halaman Pengaturan printer.
  static List<int> tes(PengaturanToko? toko, {int kertas = 58}) {
    final s = _Esc(_lebar(kertas));
    s.tengah();
    s.tebal(true);
    s.teks(toko?.namaToko ?? 'Laundry');
    s.tebal(false);
    s.teks('Tes cetak berhasil');
    s.teks('Kertas $kertas mm');
    s.kiri();
    s.garis();
    s.baris('Kiri', 'Kanan');
    s.baris('Cuci setrika 4,85 kg', 'Rp58.200');
    s.garis();
    s.selesai();
    return s.data;
  }
}

/// Penyusun perintah ESC/POS sederhana (tanpa paket tambahan).
class _Esc {
  _Esc(this.lebar) {
    data.addAll([27, 64]); // reset printer
  }

  final int lebar;
  final List<int> data = [];
  bool _besar = false;

  int get _lebarAktif => _besar ? lebar ~/ 2 : lebar;

  void tengah() => data.addAll([27, 97, 1]);
  void kiri() => data.addAll([27, 97, 0]);
  void tebal(bool ya) => data.addAll([27, 69, ya ? 1 : 0]);

  void besar(bool ya) {
    _besar = ya;
    data.addAll([29, 33, ya ? 0x11 : 0x00]);
  }

  /// Teks panjang dipotong per baris supaya tidak terpotong di tengah kata.
  void teks(String s) {
    for (final b in _bungkus(_ascii(s), _lebarAktif)) {
      data.addAll(b.codeUnits);
      data.add(10);
    }
  }

  /// "Label     : nilai"
  void pasangan(String label, String nilai) {
    const lebarLabel = 10;
    final kiri = label.padRight(lebarLabel).substring(0, lebarLabel);
    final baris = _bungkus(_ascii(nilai), lebar - lebarLabel - 2);
    for (var i = 0; i < baris.length; i++) {
      final awal = i == 0 ? '$kiri: ' : ' ' * (lebarLabel + 2);
      data.addAll('$awal${baris[i]}'.codeUnits);
      data.add(10);
    }
  }

  /// Teks kiri dan kanan dalam satu baris.
  void baris(String kiri, String kanan) {
    final a = _ascii(kiri);
    final b = _ascii(kanan);
    if (a.length + b.length + 1 > lebar) {
      teks(a);
      data.addAll(b.padLeft(lebar).codeUnits);
      data.add(10);
      return;
    }
    data.addAll('$a${' ' * (lebar - a.length - b.length)}$b'.codeUnits);
    data.add(10);
  }

  void garis() {
    data.addAll(('-' * lebar).codeUnits);
    data.add(10);
  }

  /// Beri jarak lalu potong kertas (printer tanpa pemotong mengabaikannya).
  void selesai() {
    data.addAll([10, 10, 10]);
    data.addAll([29, 86, 66, 0]);
  }

  static String _ascii(String s) {
    final ganti = s
        .replaceAll('²', '2')
        .replaceAll('·', '-')
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll('×', 'x')
        .replaceAll('…', '...')
        .replaceAll('\n', ' ');
    return String.fromCharCodes(ganti.runes.map((c) => c >= 32 && c < 127 ? c : 63));
  }

  static List<String> _bungkus(String s, int lebar) {
    if (s.length <= lebar) return [s];
    final hasil = <String>[];
    var sisa = s;
    while (sisa.length > lebar) {
      var potong = sisa.lastIndexOf(' ', lebar);
      if (potong <= 0) potong = lebar;
      hasil.add(sisa.substring(0, potong).trimRight());
      sisa = sisa.substring(potong).trimLeft();
    }
    if (sisa.isNotEmpty) hasil.add(sisa);
    return hasil;
  }
}
