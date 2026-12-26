import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../utils/app_lang.dart';
import '../utils/bluetooth_print_helper.dart';

/// Chooses the receipt printer and the paper width.
class PrinterScreen extends StatefulWidget {
  const PrinterScreen({super.key});

  @override
  State<PrinterScreen> createState() => _PrinterScreenState();
}

class _PrinterScreenState extends State<PrinterScreen> {
  PrinterSettings _settings = const PrinterSettings('', '', 58);
  List<BluetoothInfo> _devices = const [];
  bool _scanning = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final saved = await BluetoothPrintHelper.settings();
    if (!mounted) return;
    setState(() => _settings = saved);
    await _scan();
  }

  Future<void> _scan() async {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _error = '';
    });
    try {
      final found = await BluetoothPrintHelper.pairedDevices();
      if (mounted) setState(() => _devices = found);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _scanning = false);
  }

  Future<void> _set(PrinterSettings next) async {
    setState(() => _settings = next);
    await BluetoothPrintHelper.save(next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(AppLang.t(
              'Pengaturan Printer Bluetooth', 'Bluetooth Printer Settings', zh: '蓝牙打印机设置', nan: '藍牙印表機設定'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(AppLang.t('Lebar kertas', 'Paper width', zh: '纸张宽度', nan: '紙的闊度')),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment<int>(value: 58, label: Text('58 mm')),
              ButtonSegment<int>(value: 80, label: Text('80 mm')),
            ],
            selected: {_settings.paperMm},
            onSelectionChanged: (v) => _set(
                PrinterSettings(_settings.mac, _settings.name, v.first)),
          ),
          const SizedBox(height: 16),
          Text(AppLang.t(
              'Pasangkan (pair) printer lebih dulu di Pengaturan Bluetooth Android, lalu pindai.',
              'Pair the printer in Android Bluetooth settings first, then scan.', zh: '请先在安卓蓝牙设置中配对打印机,再扫描。', nan: '請先佇 Android 藍牙設定配對印表機,才掃描。')),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _scanning ? null : _scan,
            icon: const Icon(Icons.bluetooth_searching),
            label: Text(_scanning
                ? AppLang.t('Memindai...', 'Scanning...', zh: '扫描中…', nan: '咧掃描…')
                : AppLang.t('Pindai Printer', 'Scan Printers', zh: '扫描打印机', nan: '掃印表機')),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error, style: const TextStyle(color: Colors.red)),
            ),
          for (final d in _devices)
            ListTile(
              leading: Icon(d.macAdress == _settings.mac
                  ? Icons.check_circle
                  : Icons.print_outlined),
              title: Text(d.name),
              subtitle: Text(d.macAdress),
              selected: d.macAdress == _settings.mac,
              onTap: () => _set(
                  PrinterSettings(d.macAdress, d.name, _settings.paperMm)),
            ),
          if (_devices.isEmpty && !_scanning && _error.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(AppLang.t('Belum ada perangkat terpasang.',
                  'No paired devices yet.', zh: '暂无已配对设备。', nan: '猶無配對的機器。')),
            ),
        ],
      ),
    );
  }
}
