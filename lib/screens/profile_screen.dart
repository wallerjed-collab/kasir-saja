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
import 'printer_screen.dart';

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
  final _waOpen = TextEditingController(text: ShopProfile.waOpen);
  final _waClose = TextEditingController(text: ShopProfile.waClose);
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
        _message(AppLang.t('Gagal mencadangkan: $e', 'Backup failed: $e', zh: '备份失败:$e', nan: '備份失敗:$e'));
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
          builder: (ctx) => AlertDialog(scrollable: true, 
            title: Text(AppLang.t('Pulihkan data?', 'Restore data?', zh: '恢复数据?', nan: '欲恢復資料?')),
            content: Text(AppLang.t(
                'SEMUA data di HP ini (semua mode usaha) diganti dengan isi cadangan: '
                    '${backup.tables['transactions']!.length} transaksi, '
                    '${backup.tables['customers']!.length} pelanggan. '
                    'Cadangkan data sekarang lebih dulu bila masih diperlukan.',
                'ALL data on this phone (every business mode) is replaced by the backup: '
                    '${backup.tables['transactions']!.length} transactions, '
                    '${backup.tables['customers']!.length} customers. '
                    'Back up the current data first if you still need it.', zh: '本机全部数据(所有营业模式)将被备份替换:${backup.tables['transactions']!.length} 笔交易、${backup.tables['customers']!.length} 位顾客。如仍需要当前数据,请先备份。', nan: '這支手機的全部資料(所有模式)會換做備份:${backup.tables['transactions']!.length} 筆交易、${backup.tables['customers']!.length} 个人客。若閣愛這馬的資料,請先備份。')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(AppLang.t('Ganti Data', 'Replace Data', zh: '替换数据', nan: '換資料')),
              ),
            ],
          ),
        );
        if (ok == true && mounted) {
          await restoreBackup(backup);
          if (!mounted) return;
          _message(AppLang.t('Data berhasil dipulihkan.', 'Data restored.', zh: '数据已恢复。', nan: '資料恢復矣。'));
          Navigator.of(context).popUntil((route) => route.isFirst);
          appReload.value++;
          return;
        }
      }
    } catch (e) {
      if (mounted) {
        _message(AppLang.t('Gagal memulihkan: $e', 'Restore failed: $e', zh: '恢复失败:$e', nan: '恢復失敗:$e'));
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
          'QR not readable. Crop the photo to the code, or paste the text.', zh: '无法识别二维码。请只保留二维码部分,或粘贴文本。', nan: 'QR 讀袂出。請干焦裁 QR 彼塊,抑是貼文字。'));
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final qris = _qris.text.trim();
    if (name.isEmpty) {
      setState(() => _error =
          AppLang.t('Nama usaha wajib diisi.', 'Business name is required.', zh: '请填写店名。', nan: '請填店名。'));
      return;
    }
    if (qris.isNotEmpty && !QrisHelper.isValid(qris)) {
      setState(() => _error =
          AppLang.t('Teks QRIS tidak valid.', 'The QRIS text is not valid.', zh: 'QRIS 文本无效。', nan: 'QRIS 文字毋著。'));
      return;
    }
    ShopProfile.name = name;
    ShopProfile.contact = _contact.text.trim();
    ShopProfile.bankName = _bank.text.trim();
    ShopProfile.accountNumber = _account.text.trim();
    ShopProfile.accountHolder = _holder.text.trim();
    ShopProfile.qris = qris;
    ShopProfile.logo = _logo;
    ShopProfile.waOpen = _waOpen.text.trim();
    ShopProfile.waClose = _waClose.text.trim();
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
          AppBar(title: Text(AppLang.t('Profil Usaha', 'Business Profile', zh: '营业资料', nan: '生理資料'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _field(_name, AppLang.t('Nama Usaha *', 'Business Name *', zh: '店名 *', nan: '店名 *')),
          OutlinedButton.icon(
            icon: const Icon(Icons.image_outlined),
            label: Text(_logo.isEmpty
                ? AppLang.t('Upload Logo Usaha', 'Upload Logo', zh: '上传店铺标志', nan: '傳店的標誌')
                : AppLang.t('Logo terpilih, ganti', 'Logo set, change', zh: '标志已选,更换', nan: '標誌揀矣,欲換')),
            onPressed: () async {
              final path = await pickLocalImage('logo', 512);
              if (path != null && mounted) setState(() => _logo = path);
            },
          ),
          const SizedBox(height: 12),
          _field(_contact,
              AppLang.t('Alamat / No. HP Toko', 'Shop Address / Phone', zh: '店铺地址 / 电话', nan: '店的地址 / 電話')),
          _field(_bank, AppLang.t('Nama Bank / E-Wallet', 'Bank / E-Wallet Name', zh: '银行 / 电子钱包名称', nan: '銀行 / 電子錢包名')),
          _field(_account, AppLang.t('Nomor Rekening', 'Account Number', zh: '账号', nan: '戶口號碼')),
          _field(_holder, AppLang.t('Atas Nama Rekening', 'Account Holder', zh: '户名', nan: '戶口名')),
          OutlinedButton.icon(
            onPressed: _pickQris,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(
                AppLang.t('Unggah Foto QRIS Toko', 'Upload Shop QRIS Photo', zh: '上传店铺 QRIS 图片', nan: '傳店的 QRIS 圖')),
          ),
          const SizedBox(height: 12),
          _field(_qris,
              AppLang.t('Teks QRIS (terisi otomatis)', 'QRIS text (auto)', zh: 'QRIS 文本(自动填写)', nan: 'QRIS 文字(自動填)')),
          _field(_waOpen, AppLang.t('Sapaan WA ({nama} = pelanggan)', 'WA greeting ({nama} = customer)', zh: 'WA 开头语({nama} = 顾客)', nan: 'WA 開頭話({nama} = 人客)')),
          _field(_waClose, AppLang.t('Penutup WA', 'WA closing', zh: 'WA 结束语', nan: 'WA 結尾話')),
          if (_error.isNotEmpty)
            Text(_error, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: _save, child: Text(AppLang.t('Simpan', 'Save', zh: '保存', nan: '儉起來'))),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.print_outlined),
            label: Text(AppLang.t('Pengaturan Printer Bluetooth',
                'Bluetooth Printer Settings', zh: '蓝牙打印机设置', nan: '藍牙印表機設定')),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const PrinterScreen()),
            ),
          ),
          if (widget.showBackup) ...[
            const Divider(height: 32),
            Text(AppLang.t(
                'Cadangan berisi data pelanggan dan rekening. Simpan di tempat aman, di luar HP ini.',
                'A backup holds customer and account data. Keep it safe, outside this phone.', zh: '备份包含顾客与账户数据,请妥善保存在手机以外。', nan: '備份有人客佮戶口資料,請收好佇手機外口。')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _working ? null : _export,
              icon: const Icon(Icons.upload_file),
              label: Text(AppLang.t(
                  'Cadangkan Data (Export JSON)', 'Back Up Data (Export JSON)', zh: '备份数据(导出 JSON)', nan: '備份資料(匯出 JSON)')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _working ? null : _import,
              icon: const Icon(Icons.restore),
              label: Text(AppLang.t(
                  'Pulihkan Data (Import JSON)', 'Restore Data (Import JSON)', zh: '恢复数据(导入 JSON)', nan: '恢復資料(匯入 JSON)')),
            ),
          ],
        ],
      ),
    );
  }
}
