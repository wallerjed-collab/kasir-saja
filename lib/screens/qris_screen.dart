// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';
import '../utils/qris_helper.dart';
import '../utils/shop_profile.dart';

/// Shows a QR with the amount locked in. Pops `true` once the cashier has
/// confirmed the money arrived (the app cannot check this itself).
class QrisScreen extends StatelessWidget {
  const QrisScreen({super.key, required this.amount, this.recorded = false});

  /// True when the sale is already saved; the button then only closes.
  final bool recorded;

  final int amount;

  static Future<bool> show(BuildContext context, int amount) async =>
      await Navigator.push<bool>(
          context,
          MaterialPageRoute<bool>(
              builder: (_) => QrisScreen(amount: amount))) ==
      true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: Text(ShopProfile.name)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(formatRupiah(amount),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.black)),
          Center(
            child: QrImageView(
              data: QrisHelper.withAmount(ShopProfile.qris, amount),
              size: 300,
              backgroundColor: Colors.white,
            ),
          ),
          Text(
            AppLang.t(
                'Pastikan uang sudah masuk di aplikasi merchant atau bank Anda sebelum menekan tombol.',
                'Check your merchant or bank app before confirming.', zh: '确认前请在商户或银行应用中核实到账。', nan: '確認進前,請佇銀行抑商戶 app 查錢有入無。'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black87),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(recorded
                ? AppLang.t('Selesai', 'Done', zh: '完成', nan: '好矣')
                : AppLang.t('Uang Sudah Masuk', 'Payment Received', zh: '款项已到账', nan: '錢入來矣')),
          ),
        ],
      ),
    );
  }
}
