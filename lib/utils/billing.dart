// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../screens/qris_screen.dart';
import 'app_lang.dart';
import 'currency_formatter.dart';
import 'qris_helper.dart';
import 'shop_profile.dart';
import 'wa_helper.dart';

Future<void> _notice(BuildContext context, String text) => showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(content: Text(text)),
    );

/// Payment card shown after a transfer sale is saved.
Future<void> showTransferDialog(BuildContext context, int amount) {
  final ready = ShopProfile.accountNumber.isNotEmpty;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(AppLang.t('Pembayaran Transfer', 'Bank Transfer')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ready) ...[
            Text(ShopProfile.bankName),
            SelectableText(ShopProfile.accountNumber,
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            TextButton.icon(
              icon: const Icon(Icons.copy),
              label: Text(AppLang.t('Salin Nomor', 'Copy Number')),
              onPressed: () => Clipboard.setData(
                  ClipboardData(text: ShopProfile.accountNumber)),
            ),
            Text('${AppLang.t('Atas nama', 'Account name')}: ${ShopProfile.accountHolder}'),
          ] else
            Text(AppLang.t('Isi rekening di Profil Usaha.',
                'Add your account in the Business Profile.')),
          const SizedBox(height: 12),
          Text('Total: ${formatRupiah(amount)}',
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(AppLang.t('Selesai', 'Done')),
        ),
      ],
    ),
  );
}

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
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (key, icon, label, enabled) in [
              ('transfer', Icons.account_balance,
                  AppLang.t('Tagih dengan Info Transfer', 'Bill with transfer info'), hasBank),
              ('image', Icons.qr_code,
                  AppLang.t('Tagih dengan QRIS (bagikan gambar)', 'Bill with QRIS (share image)'), hasQris),
              ('screen', Icons.qr_code_scanner,
                  AppLang.t('Tampilkan QRIS di layar', 'Show QRIS on screen'), hasQris),
              ('plain', Icons.chat,
                  AppLang.t('Kirim tanpa info bayar', 'Send without payment info'), true),
            ])
              ListTile(
                enabled: enabled,
                leading: Icon(icon),
                title: Text(label),
                subtitle: enabled
                    ? null
                    : Text(AppLang.t('Lengkapi Profil Usaha dulu', 'Complete the profile first')),
                onTap: () => Navigator.pop(ctx, key),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    choice = picked;
  }

  if (choice == 'screen') {
    // The cashier records the payment from the Receivables tab.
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
            'Number is empty or WhatsApp could not be opened.'));
  }
}
