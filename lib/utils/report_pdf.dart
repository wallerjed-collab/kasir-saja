import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/transaction.dart';
import 'app_lang.dart';
import 'currency_formatter.dart';
import 'date_helper.dart';
import 'shop_profile.dart';

/// The built-in PDF font only covers Latin-1.
String _latin(String s) => String.fromCharCodes(s.runes.map((r) => r < 256 ? r : 63));

/// [period] is `today`, `week`, `month` or `all`.
Future<void> printReport(BusinessMode mode, String period) async {
  final now = DateTime.now();
  final from = switch (period) {
    'today' => DateTime(now.year, now.month, now.day),
    'week' => DateTime(now.year, now.month, now.day - 6),
    'month' => DateTime(now.year, now.month),
    _ => null,
  };
  final db = DatabaseHelper.instance;
  final rows = await db.getTransactions(mode: mode, from: from, limit: 1000000);
  final totals = await db.getPeriodTotals(mode, from: from);
  final customers = await db.getCustomers(mode: mode);
  final names = {for (final c in customers) c.id: c.name};
  final owed = customers.fold<int>(0, (sum, c) => sum + c.debt);
  final credit = totals[TransactionType.credit] ?? 0;
  final sales = (totals[TransactionType.sale] ?? 0) + credit;
  final range = from == null
      ? AppLang.t('Semua riwayat', 'All history')
      : '${formatDate(from)} - ${formatDate(now)}';

  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    maxPages: 2000,
    build: (_) => [
      pw.Text(_latin(ShopProfile.name),
          style: const pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      if (ShopProfile.contact.isNotEmpty) pw.Text(_latin(ShopProfile.contact)),
      pw.Text(_latin('${AppLang.t('Laporan', 'Report')} ${mode.label} | $range')),
      pw.SizedBox(height: 12),
      pw.TableHelper.fromTextArray(
        headers: [
          AppLang.t('Tanggal', 'Date'),
          AppLang.t('Pelanggan', 'Customer'),
          'Item',
          AppLang.t('Jenis', 'Type'),
          AppLang.t('Nominal', 'Amount'),
        ],
        cellStyle: const pw.TextStyle(fontSize: 9),
        data: [
          for (final t in rows)
            [
              t.createdAt.length >= 16 ? t.createdAt.substring(0, 16) : t.createdAt,
              _latin(names[t.customerId] ?? '-'),
              _latin(t.itemName),
              t.type.label,
              formatRupiah(t.totalPrice),
            ],
        ],
      ),
      pw.SizedBox(height: 12),
      pw.Text('${AppLang.t('Total omzet', 'Total sales')}: ${formatRupiah(sales)}'),
      pw.Text('${AppLang.t('Kasbon periode ini', 'Credit in period')}: ${formatRupiah(credit)}'),
      pw.Text('${AppLang.t('Utang dibayar', 'Debt paid')}: ${formatRupiah(totals[TransactionType.repayment] ?? 0)}'),
      pw.Text('${AppLang.t('Total piutang saat ini', 'Outstanding now')}: ${formatRupiah(owed)}'),
    ],
  ));
  await Printing.layoutPdf(
      onLayout: (_) => doc.save(), name: 'laporan-${mode.name}-$period.pdf');
}
