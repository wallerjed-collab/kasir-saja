// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../db/database_helper.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';
import '../utils/report_pdf.dart';
import '../utils/shop_profile.dart';
import '../utils/wa_helper.dart';

class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({super.key, required this.txId});

  final int txId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppLang.t('Nota', 'Receipt'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ReceiptView(txId: txId),
        ),
      ),
    );
  }
}

/// The receipt itself; also used as the detail pane on tablets.
class ReceiptView extends StatefulWidget {
  const ReceiptView({super.key, required this.txId, this.showClose = true});

  final int txId;
  final bool showClose;

  @override
  State<ReceiptView> createState() => _ReceiptViewState();
}

class _ReceiptViewState extends State<ReceiptView> {
  late Future<Receipt> _future;

  @override
  void initState() {
    super.initState();
    _future = DatabaseHelper.instance.getReceipt(widget.txId);
  }

  String _text(Receipt r) => [
        '*${ShopProfile.name}*',
        if (ShopProfile.contact.isNotEmpty) ShopProfile.contact,
        '${r.number} | ${r.date}',
        if (r.customer != null) r.customer!.name,
        '',
        for (final t in r.rows)
          '${t.itemName} ${formatQuantity(t.quantity)} x ${formatRupiah(t.unitPrice)} = ${formatRupiah(t.totalPrice)}',
        '',
        'Total: ${formatRupiah(r.total)}',
        '${AppLang.t('Pembayaran', 'Payment')}: ${r.method}',
        if (r.downPayment > 0) 'DP: ${formatRupiah(r.downPayment)}',
        if (r.cashReceived != null) ...[
          '${AppLang.t('Uang Diterima', 'Cash Received')}: ${formatRupiah(r.cashReceived!)}',
          '${AppLang.t('Kembalian', 'Change')}: ${formatRupiah(r.change!)}',
        ],
        if (r.isCredit)
          '${AppLang.t('Sisa', 'Remaining')}: ${formatRupiah(r.total - r.downPayment)}',
        if ((r.isCredit || r.paymentMethod == PaymentMethod.transfer) &&
            ShopProfile.accountNumber.isNotEmpty)
          '${ShopProfile.bankName} ${ShopProfile.accountNumber} a.n. ${ShopProfile.accountHolder}',
      ].join('\n');

  Future<void> _send(Receipt r) async {
    final phone = r.customer?.phone ?? '';
    if (phone.isEmpty ||
        !await WaHelper.sendWhatsApp(phone: phone, message: _text(r))) {
      await Share.share(_text(r));
    }
  }

  Widget _payment(Receipt r) {
    final showBank = r.isCredit || r.paymentMethod == PaymentMethod.transfer;
    if (!showBank || ShopProfile.accountNumber.isEmpty) {
      return const SizedBox.shrink();
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${ShopProfile.bankName} ${ShopProfile.accountNumber}'),
      subtitle: Text('a.n. ${ShopProfile.accountHolder}'),
      trailing: IconButton(
        icon: const Icon(Icons.copy),
        tooltip: AppLang.t('Salin', 'Copy'),
        onPressed: () => Clipboard.setData(
            ClipboardData(text: ShopProfile.accountNumber)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Receipt>(
      future: _future,
      builder: (context, snapshot) {
        final r = snapshot.data;
        if (r == null) return const Center(child: CircularProgressIndicator());
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ColorFiltered(
              colorFilter: const ColorFilter.matrix(<double>[
                0.2126, 0.7152, 0.0722, 0, 0, //
                0.2126, 0.7152, 0.0722, 0, 0,
                0.2126, 0.7152, 0.0722, 0, 0,
                0, 0, 0, 1, 0,
              ]),
              child: Theme(
                data: ThemeData.light(),
                child: Material(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (ShopProfile.logo.isNotEmpty)
                          Center(
                            child: Image.file(File(ShopProfile.logo),
                                height: 72,
                                errorBuilder: (_, __, ___) =>
                                    const SizedBox.shrink()),
                          ),
                        Text(ShopProfile.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.bold)),
                        Text('${r.number}\n${r.date}',
                            textAlign: TextAlign.center),
                        if (r.customer != null)
                          Text(r.customer!.name, textAlign: TextAlign.center),
                        Text('- ' * 80, maxLines: 1),
                        for (final t in r.rows)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(t.itemName),
                            subtitle: Text(
                                '${formatQuantity(t.quantity)} x ${formatRupiah(t.unitPrice)}'),
                            trailing: Text(formatRupiah(t.totalPrice)),
                          ),
                        Text('- ' * 80, maxLines: 1),
                        Text('Total: ${formatRupiah(r.total)}',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold)),
                        Text(
                            '${AppLang.t('Pembayaran', 'Payment')}: ${r.method}'),
                        if (r.downPayment > 0)
                          Text('DP: ${formatRupiah(r.downPayment)}'),
                        if (r.cashReceived != null) ...[
                          Text(
                              '${AppLang.t('Uang Diterima', 'Cash Received')}: ${formatRupiah(r.cashReceived!)}'),
                          Text(
                              '${AppLang.t('Kembalian', 'Change')}: ${formatRupiah(r.change!)}'),
                        ],
                        _payment(r),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => printReceipt(r),
              icon: const Icon(Icons.print),
              label: Text(AppLang.t('Cetak Nota', 'Print Receipt')),
            ),
            OutlinedButton.icon(
              onPressed: () => _send(r),
              icon: const Icon(Icons.chat),
              label: Text(AppLang.t('Kirim Nota ke WA', 'Send via WhatsApp')),
            ),
            if (widget.showClose)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLang.t('Selesai', 'Done')),
              ),
          ],
        );
      },
    );
  }
}
