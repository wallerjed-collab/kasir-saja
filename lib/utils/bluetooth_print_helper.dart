import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/database_helper.dart';
import 'app_lang.dart';
import 'receipt_image.dart';

/// A printing problem with a message fit for the cashier.
class PrinterException implements Exception {
  PrinterException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The chosen printer and paper width; kept on this phone only.
class PrinterSettings {
  const PrinterSettings(this.mac, this.name, this.paperMm);
  final String mac;
  final String name;
  final int paperMm;

  int get dots => paperMm == 80 ? 576 : 384;
}

class BluetoothPrintHelper {
  static Future<PrinterSettings> settings() async {
    final p = await SharedPreferences.getInstance();
    return PrinterSettings(
      p.getString('printer_mac') ?? '',
      p.getString('printer_name') ?? '',
      p.getInt('printer_paper') ?? 58,
    );
  }

  static Future<void> save(PrinterSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('printer_mac', s.mac);
    await p.setString('printer_name', s.name);
    await p.setInt('printer_paper', s.paperMm);
  }

  static Future<void> _ready() async {
    // Android 12+ asks the user; older versions grant these at once.
    final asked = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
    ].request();
    if (asked.values.any((status) => !status.isGranted)) {
      throw PrinterException(AppLang.t(
          'Izin Bluetooth ditolak. Aktifkan "Perangkat di sekitar" di Pengaturan aplikasi.',
          'Bluetooth permission denied. Allow "Nearby devices" in app settings.', zh: '蓝牙权限被拒。请在应用设置中允许“附近的设备”。', nan: '藍牙權限予拒絕。請佇 app 設定允准「附近的裝置」。'));
    }
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw PrinterException(AppLang.t(
          'Bluetooth mati. Nyalakan lalu coba lagi.',
          'Bluetooth is off. Turn it on and try again.', zh: '蓝牙已关闭,请开启后重试。', nan: '藍牙關咧,請拍開才閣試。'));
    }
  }

  /// Printers already paired in Android's Bluetooth settings.
  static Future<List<BluetoothInfo>> pairedDevices() async {
    await _ready();
    return PrintBluetoothThermal.pairedBluetooths;
  }

  static Future<void> printReceipt(Receipt receipt) async {
    final s = await settings();
    if (s.mac.isEmpty) {
      throw PrinterException(AppLang.t(
          'Printer belum dipilih. Buka Profil Usaha > Pengaturan Printer Bluetooth.',
          'No printer chosen. Open Business Profile > Bluetooth Printer Settings.', zh: '尚未选择打印机。请打开营业资料 > 蓝牙打印机设置。', nan: '猶未揀印表機。請拍開生理資料 > 藍牙印表機設定。'));
    }
    await _ready();
    final bytes = escPosRaster(await renderReceipt(receipt, s.dots));
    // A stale link to another printer would receive the receipt instead.
    if (await PrintBluetoothThermal.connectionStatus) {
      await PrintBluetoothThermal.disconnect;
    }
    if (!await PrintBluetoothThermal.connect(macPrinterAddress: s.mac)) {
      throw PrinterException(AppLang.t(
          'Gagal terhubung ke ${s.name}. Pastikan printer menyala dan dekat.',
          'Cannot connect to ${s.name}. Check it is on and nearby.', zh: '无法连接 ${s.name}。请确认已开机并在附近。', nan: '連袂著 ${s.name}。請確認機器有開、佇附近。'));
    }
    final sent = await PrintBluetoothThermal.writeBytes(bytes);
    // Disconnecting at once can cut off the tail of a long receipt.
    // Longer receipts get more time (about 8 kB per second).
    await Future<void>.delayed(
        Duration(milliseconds: 1500 + bytes.length ~/ 8));
    await PrintBluetoothThermal.disconnect;
    if (!sent) {
      throw PrinterException(AppLang.t(
          'Data gagal dikirim ke printer.', 'Sending to the printer failed.', zh: '向打印机发送数据失败。', nan: '資料傳袂去印表機。'));
    }
  }
}
