// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:zxing2/qrcode.dart';

import '../utils/app_lang.dart';
import '../utils/app_reload.dart';
import '../utils/backup.dart';
import '../utils/local_image.dart';
import '../utils/qris_helper.dart';
import '../utils/shop_profile.dart';

class BusinessProfileScreen extends StatefulWidget {
  const BusinessProfileScreen(
      {super.key, required this.onDone, this.showBackup = true});

  final VoidCallback onDone;

  /// Off when opened mid-sale, where replacing all data would be unsafe.
  final bool showBackup;

  @override
  State<BusinessProfileScreen> createState() => _BusinessProfileScreenState();
}

class _BusinessProfileScreenState extends State<BusinessProfileScreen> {
  final _name = TextEditingController(text: ShopProfile.name);
  final _contact = TextEditingController(text: ShopProfile.contact);
  final _bank = TextEditingController(text: ShopProfile.bankName);
  final _account = TextEditingController(text: ShopProfile.accountNumber);
  final _holder = TextEditingController(text: ShopProfile.accountHolder);
  final _qris = TextEditingController(text: ShopProfile.qris);
  String _error = '';
  String _logo = ShopProfile.logo;
  bool _working = false;

  void _message(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> _export() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await exportBackup();
    } catch (e) {
      if (mounted) {
        _message(AppLang.t('Gagal mencadangkan: $e', 'Backup failed: $e'));
      }
    }
    if (mounted) setState(() => _working = false);
  }

  Future<void> _import() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final backup = await pickBackup();
      if (backup != null && mounted) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(AppLang.t('Pulihkan data?', 'Restore data?')),
            content: Text(AppLang.t(
                'SEMUA data di HP ini (semua mode usaha) diganti dengan isi cadangan: '
                    '${backup.tables['transactions']!.length} transaksi, '
                    '${backup.tables['customers']!.length} pelanggan. '
                    'Cadangkan data sekarang lebih dulu bila masih diperlukan.',
                'ALL data on this phone (every business mode) is replaced by the backup: '
                    '${backup.tables['transactions']!.length} transactions, '
                    '${backup.tables['customers']!.length} customers. '
                    'Back up the current data first if you still need it.')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(AppLang.t('Batal', 'Cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(AppLang.t('Ganti Data', 'Replace Data')),
              ),
            ],
          ),
        );
        if (ok == true && mounted) {
          await restoreBackup(backup);
          if (!mounted) return;
          _message(AppLang.t('Data berhasil dipulihkan.', 'Data restored.'));
          Navigator.of(context).popUntil((route) => route.isFirst);
          appReload.value++;
          return;
        }
      }
    } catch (e) {
      if (mounted) {
        _message(AppLang.t('Gagal memulihkan: $e', 'Restore failed: $e'));
      }
    }
    if (mounted) setState(() => _working = false);
  }

  Future<void> _pickQris() async {
    try {
      final file = await ImagePicker()
          .pickImage(source: ImageSource.gallery, maxWidth: 1200);
      if (file == null) return;
      final image = img.decodeImage(await file.readAsBytes())!;
      final pixels = image
          .convert(numChannels: 4)
          .getBytes(order: img.ChannelOrder.abgr)
          .buffer
          .asInt32List();
      final source = RGBLuminanceSource(image.width, image.height, pixels);
      final text =
          QRCodeReader().decode(BinaryBitmap(HybridBinarizer(source))).text;
      if (!mounted) return;
      setState(() {
        _qris.text = text;
        _error = '';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = AppLang.t(
          'QR tidak terbaca. Potong foto hingga hanya kode QR, atau tempel teksnya.',
          'QR not readable. Crop the photo to the code, or paste the text.'));
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final qris = _qris.text.trim();
    if (name.isEmpty) {
      setState(() => _error =
          AppLang.t('Nama usaha wajib diisi.', 'Business name is required.'));
      return;
    }
    if (qris.isNotEmpty && !QrisHelper.isValid(qris)) {
      setState(() => _error =
          AppLang.t('Teks QRIS tidak valid.', 'The QRIS text is not valid.'));
      return;
    }
    ShopProfile.name = name;
    ShopProfile.contact = _contact.text.trim();
    ShopProfile.bankName = _bank.text.trim();
    ShopProfile.accountNumber = _account.text.trim();
    ShopProfile.accountHolder = _holder.text.trim();
    ShopProfile.qris = qris;
    ShopProfile.logo = _logo;
    await ShopProfile.save();
    if (mounted) widget.onDone();
  }

  Widget _field(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            controller: c, decoration: InputDecoration(labelText: label)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          AppBar(title: Text(AppLang.t('Profil Usaha', 'Business Profile'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _field(_name, AppLang.t('Nama Usaha *', 'Business Name *')),
          OutlinedButton.icon(
            icon: const Icon(Icons.image_outlined),
            label: Text(_logo.isEmpty
                ? AppLang.t('Upload Logo Usaha', 'Upload Logo')
                : AppLang.t('Logo terpilih, ganti', 'Logo set, change')),
            onPressed: () async {
              final path = await pickLocalImage('logo', 512);
              if (path != null && mounted) setState(() => _logo = path);
            },
          ),
          const SizedBox(height: 12),
          _field(_contact,
              AppLang.t('Alamat / No. HP Toko', 'Shop Address / Phone')),
          _field(_bank, AppLang.t('Nama Bank / E-Wallet', 'Bank / E-Wallet Name')),
          _field(_account, AppLang.t('Nomor Rekening', 'Account Number')),
          _field(_holder, AppLang.t('Atas Nama Rekening', 'Account Holder')),
          OutlinedButton.icon(
            onPressed: _pickQris,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(
                AppLang.t('Unggah Foto QRIS Toko', 'Upload Shop QRIS Photo')),
          ),
          const SizedBox(height: 12),
          _field(_qris,
              AppLang.t('Teks QRIS (terisi otomatis)', 'QRIS text (auto)')),
          if (_error.isNotEmpty)
            Text(_error, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: _save, child: Text(AppLang.t('Simpan', 'Save'))),
          if (widget.showBackup) ...[
            const Divider(height: 32),
            Text(AppLang.t(
                'Cadangan berisi data pelanggan dan rekening. Simpan di tempat aman, di luar HP ini.',
                'A backup holds customer and account data. Keep it safe, outside this phone.')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _working ? null : _export,
              icon: const Icon(Icons.upload_file),
              label: Text(AppLang.t(
                  'Cadangkan Data (Export JSON)', 'Back Up Data (Export JSON)')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _working ? null : _import,
              icon: const Icon(Icons.restore),
              label: Text(AppLang.t(
                  'Pulihkan Data (Import JSON)', 'Restore Data (Import JSON)')),
            ),
          ],
        ],
      ),
    );
  }
}
