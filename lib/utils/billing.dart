// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../screens/qris_screen.dart';
import 'app_lang.dart';
import 'qris_helper.dart';
import 'shop_profile.dart';
import 'wa_helper.dart';

Future<void> _notice(BuildContext context, String text) => showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(scrollable: true, content: Text(text)),
    );

/// PNG of the locked-amount QR on a white background.
Future<Uint8List> _qrPng(String data) async {
  const size = 600.0;
  const margin = 40.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, size, size),
      Paint()..color = Colors.white);
  canvas.translate(margin, margin);
  QrPainter(data: data, version: QrVersions.auto)
      .paint(canvas, const Size(size - 2 * margin, size - 2 * margin));
  final image =
      await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// Sends a bill on WhatsApp, letting the cashier pick the payment method
/// when something is still owed.
Future<void> sendBill(
  BuildContext context, {
  required String phone,
  required int debt,
  required String Function(bool transfer, bool qris) message,
}) async {
  var choice = 'plain';
  if (debt > 0) {
    final hasBank = ShopProfile.accountNumber.isNotEmpty;
    final hasQris = ShopProfile.qris.isNotEmpty;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (key, icon, label, enabled) in [
              ('transfer', Icons.account_balance,
                  AppLang.t('Tagih dengan Info Transfer', 'Bill with transfer info', zh: '附转账信息催款', nan: '附轉數資料催數'), hasBank),
              ('image', Icons.qr_code,
                  AppLang.t('Tagih dengan QRIS (bagikan gambar)', 'Bill with QRIS (share image)', zh: '附 QRIS 催款(分享图片)', nan: '附 QRIS 催數(分享圖)'), hasQris),
              ('screen', Icons.qr_code_scanner,
                  AppLang.t('Tampilkan QRIS di layar', 'Show QRIS on screen', zh: '在屏幕显示 QRIS', nan: '佇螢幕顯示 QRIS'), hasQris),
              ('plain', Icons.chat,
                  AppLang.t('Kirim tanpa info bayar', 'Send without payment info', zh: '不附付款信息发送', nan: '無附付款資料就寄'), true),
            ])
              ListTile(
                enabled: enabled,
                leading: Icon(icon),
                title: Text(label),
                subtitle: enabled
                    ? null
                    : Text(AppLang.t('Lengkapi Profil Usaha dulu', 'Complete the profile first', zh: '请先完善营业资料', nan: '請先填好生理資料')),
                onTap: () => Navigator.pop(ctx, key),
              ),
          ],
        )),
      ),
    );
    if (picked == null || !context.mounted) return;
    choice = picked;
  }

  if (choice == 'screen') {
    // The cashier records the payment from the receivables list.
    await QrisScreen.show(context, debt);
    return;
  }
  if (choice == 'image') {
    try {
      final png = await _qrPng(QrisHelper.withAmount(ShopProfile.qris, debt));
      await Share.shareXFiles(
        [XFile.fromData(png, mimeType: 'image/png')],
        fileNameOverrides: ['qris.png'],
        text: message(false, true),
      );
    } catch (e) {
      if (context.mounted) await _notice(context, '$e');
    }
    return;
  }
  final sent = await WaHelper.sendWhatsApp(
      phone: phone, message: message(choice == 'transfer', false));
  if (!sent && context.mounted) {
    await _notice(
        context,
        AppLang.t('Nomor WA kosong atau WhatsApp tidak dapat dibuka.',
            'Number is empty or WhatsApp could not be opened.', zh: '号码为空或无法打开 WhatsApp。', nan: '號碼空的抑是 WhatsApp 開袂起來。'));
  }
}
