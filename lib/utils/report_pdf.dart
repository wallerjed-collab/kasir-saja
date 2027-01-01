import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/transaction.dart';
import 'app_lang.dart';
import 'currency_formatter.dart';
import 'date_helper.dart';
import 'receipt_image.dart';
import 'shop_profile.dart';

/// The built-in PDF font only covers Latin-1.
String _latin(String s) => String.fromCharCodes(s.runes.map((r) => r < 256 ? r : 63));

/// The business logo, or nothing when unset or missing.
List<pw.Widget> _logo() {
  try {
    if (ShopProfile.logo.isEmpty) return const [];
    final bytes = File(ShopProfile.logo).readAsBytesSync();
    final gray = img.encodePng(img.grayscale(img.decodeImage(bytes)!));
    return [pw.Center(child: pw.Image(pw.MemoryImage(gray), height: 56))];
  } catch (_) {
    return const [];
  }
}

/// Used when the text needs glyphs the built-in PDF font does not have.
Future<void> _printReceiptPicture(Receipt r) async {
  final picture = await renderReceipt(r, 576);
  final image = pw.RawImage(
      bytes: picture.rgba, width: picture.width, height: picture.height);
  final doc = pw.Document();
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.roll80,
    margin: const pw.EdgeInsets.all(10),
    build: (_) => pw.Image(image),
  ));
  await Printing.layoutPdf(
      onLayout: (_) => doc.save(), name: '${r.number}.pdf');
}

Future<void> printReceipt(Receipt r) async {
  final texts = [
    ShopProfile.name,
    ShopProfile.contact,
    r.customer?.name ?? '',
    for (final t in r.rows) t.itemName,
  ];
  if (AppLang.isCjk || texts.any((s) => s.runes.any((c) => c > 255))) {
    return _printReceiptPicture(r);
  }
  final doc = pw.Document();
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.roll80,
    margin: const pw.EdgeInsets.all(10),
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        ..._logo(),
        pw.Text(_latin(ShopProfile.name), textAlign: pw.TextAlign.center),
        if (ShopProfile.contact.isNotEmpty)
          pw.Text(_latin(ShopProfile.contact), textAlign: pw.TextAlign.center),
        pw.Text('${r.number}  ${r.date}', textAlign: pw.TextAlign.center),
        if (r.customer != null) pw.Text(_latin(r.customer!.name)),
        pw.Divider(borderStyle: pw.BorderStyle.dashed),
        for (final t in r.rows)
          pw.Text(_latin(
              '${t.itemName}\n${formatQuantity(t.quantity)} x ${formatRupiah(t.unitPrice)} = ${formatRupiah(t.totalPrice)}')),
        pw.Divider(borderStyle: pw.BorderStyle.dashed),
        pw.Text('Total: ${formatRupiah(r.total)}'),
        pw.Text('${AppLang.t('Pembayaran', 'Payment', zh: '付款', nan: '付款')}: ${r.method}'),
        if (r.downPayment > 0) pw.Text('DP: ${formatRupiah(r.downPayment)}'),
        if (r.cashReceived != null) ...[
          pw.Text(
              '${AppLang.t('Uang Diterima', 'Cash Received', zh: '实收现金', nan: '收的錢')}: ${formatRupiah(r.cashReceived!)}'),
          pw.Text(
              '${AppLang.t('Kembalian', 'Change', zh: '找零', nan: '找錢')}: ${formatRupiah(r.change!)}'),
        ],
        if ((r.isCredit || r.paymentMethod == PaymentMethod.transfer) &&
            ShopProfile.accountNumber.isNotEmpty)
          pw.Text(_latin(
              '${ShopProfile.bankName} ${ShopProfile.accountNumber} a.n. ${ShopProfile.accountHolder}')),
        pw.SizedBox(height: 8),
        pw.Text(AppLang.t('Terima kasih!', 'Thank you!', zh: '谢谢惠顾!', nan: '多謝!'),
            textAlign: pw.TextAlign.center),
      ],
    ),
  ));
  await Printing.layoutPdf(
      onLayout: (_) => doc.save(), name: '${r.number}.pdf');
}

const _walkIn = '@walk-in';

typedef _Line = ({
  String date,
  String who,
  String account,
  String note,
  String ref,
  int debit,
  int credit,
});

/// General journal of sales, receivables and petty cash. [period] is
/// `today`, `week`, `month` or `all`.
Future<({List<_Line> lines, int total, int net, String range})> _journal(
    BusinessMode mode, String period) async {
  final now = DateTime.now();
  final from = switch (period) {
    'today' => DateTime(now.year, now.month, now.day),
    'week' => DateTime(now.year, now.month, now.day - 6),
    'month' => DateTime(now.year, now.month),
    _ => null,
  };
  final db = DatabaseHelper.instance;
  final lines = <_Line>[];
  var total = 0;
  var net = 0;
  final names = {
    for (final c in await db.getCustomers(mode: mode)) c.id!: c.name,
  };
  void post(String date, String who, String ref, String note, String debit,
      String credit, int amount) {
    // A refund is posted the other way round instead of as a negative.
    if (amount < 0) {
      (debit, credit, amount) = (credit, debit, -amount);
    }
    lines.add((date: date, who: who, account: debit, note: note, ref: ref, debit: amount, credit: 0));
    lines.add((date: '', who: '', account: credit, note: '', ref: '', debit: 0, credit: amount));
    total += amount;
    const money = ['Kas', 'Bank/QRIS', 'Kas Kecil'];
    if (money.contains(debit)) net += amount;
    if (money.contains(credit)) net -= amount;
  }

  for (final t in await db.getTransactions(mode: mode, from: from, limit: 1000000)) {
    if (t.totalPrice == 0) continue;
    final money = t.paymentMethod == PaymentMethod.qris ||
            t.paymentMethod == PaymentMethod.transfer
        ? 'Bank/QRIS'
        : 'Kas';
    final date = '${t.createdAt}\n${t.invoiceNo ?? '-'}';
    final who = names[t.customerId] ?? _walkIn;
    final rentFee = t.type == TransactionType.containerIn;
    if (t.type == TransactionType.sale || (rentFee && t.unpaidAmount == 0)) {
      post(date, who, 'PJ', t.itemName, money, 'Pendapatan', t.totalPrice);
    } else if (t.type == TransactionType.credit || rentFee) {
      post(date, who, 'PT', t.itemName, 'Piutang', 'Pendapatan', t.totalPrice);
    } else if (t.type == TransactionType.repayment) {
      post(date, who, 'PL', t.itemName, money, 'Piutang', t.totalPrice);
    }
  }
  for (final c in await db.getCash(mode)) {
    final date = c['created_at'] as String;
    if (from != null && (DateTime.tryParse(date)?.isBefore(from) ?? true)) continue;
    final amount = c['amount'] as int;
    final note = c['note'] as String;
    if (amount > 0) {
      post(date, '-', 'KK', note, 'Kas Kecil', 'Sumber Kas Kecil', amount);
    } else {
      post(date, '-', 'KK', note,
          c['is_stock'] == 1 ? 'Persediaan' : 'Beban Kas Kecil', 'Kas Kecil',
          -amount);
    }
  }
  return (
    lines: lines,
    total: total,
    net: net,
    range: from == null ? '' : '${formatDate(from)} - ${formatDate(now)}',
  );
}

String _rangeText(String range) =>
    range.isEmpty ? AppLang.t('Semua riwayat', 'All history', zh: '全部记录', nan: '全部記錄') : range;

List<String> get _headers => [
      AppLang.t('Tanggal & No. Nota', 'Date & Receipt No.', zh: '日期与单号', nan: '日期佮單號'),
      AppLang.t('Pelanggan / Siswa', 'Customer / Student', zh: '顾客 / 学生', nan: '人客 / 學生'),
      AppLang.t('Keterangan / Akun & Uraian', 'Account & Description', zh: '科目与摘要', nan: '科目佮說明'),
      'Ref',
      'Debit (Rp)',
      AppLang.t('Kredit (Rp)', 'Credit (Rp)', zh: '贷方 (Rp)', nan: '貸方 (Rp)'),
    ];

String _money(int v) => v == 0 ? '' : formatRupiah(v);

String _account(String code) => switch (code) {
      'Kas' => AppLang.t('Kas', 'Cash', zh: '现金', nan: '現金'),
      'Piutang' => AppLang.t('Piutang', 'Receivables', zh: '应收账款', nan: '應收數'),
      'Pendapatan' => AppLang.t('Pendapatan', 'Revenue', zh: '营业收入', nan: '營業收入'),
      'Kas Kecil' => AppLang.t('Kas Kecil', 'Petty Cash', zh: '小额现金', nan: '零星現金'),
      'Sumber Kas Kecil' => AppLang.t('Sumber Kas Kecil', 'Petty Cash Source', zh: '小额现金来源', nan: '零星現金來源'),
      'Persediaan' => AppLang.t('Persediaan', 'Inventory', zh: '库存商品', nan: '存貨'),
      'Beban Kas Kecil' =>
        AppLang.t('Beban Kas Kecil', 'Petty Cash Expense', zh: '小额现金费用', nan: '零星現金開銷'),
      _ => code,
    };

List<List<String>> _table(List<_Line> lines, int total, int net) => [
      for (final l in lines)
        [
          l.date,
          l.who == _walkIn ? AppLang.t('Umum', 'Walk-in', zh: '散客', nan: '過路客') : l.who,
          l.note.isEmpty
              ? '    ${_account(l.account)}'
              : '${_account(l.account)} - ${l.note}',
          l.ref,
          _money(l.debit),
          _money(l.credit)
        ],
      ['', '', 'Total', '', formatRupiah(total), formatRupiah(total)],
      ['', '', AppLang.t('Saldo Kas Bersih Periode Ini', 'Net Cash This Period', zh: '本期现金净额', nan: '本期現金淨額'), '', formatRupiah(net), ''],
    ];

Future<void> printReport(BusinessMode mode, String period) async {
  final j = await _journal(mode, period);
  final doc = pw.Document();
  final (headers, rows, title) = AppLang.latin(() => (
        _headers,
        _table(j.lines, j.total, j.net),
        '${AppLang.t('Jurnal Umum', 'General Journal', zh: '普通日记账', nan: '日記帳')} ${mode.label} | ${_rangeText(j.range)}',
      ));
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    maxPages: 2000,
    build: (_) => [
      ..._logo(),
      pw.Center(
          child: pw.Text(_latin(ShopProfile.name),
              style: const pw.TextStyle(fontSize: 18))),
      pw.Center(
          child: pw.Text(_latin(title))),
      pw.SizedBox(height: 12),
      pw.TableHelper.fromTextArray(
        headers: headers,
        columnWidths: const {
          0: pw.FlexColumnWidth(2.2),
          1: pw.FlexColumnWidth(2),
          2: pw.FlexColumnWidth(3),
          3: pw.FlexColumnWidth(0.7),
          4: pw.FlexColumnWidth(1.9),
          5: pw.FlexColumnWidth(1.9),
        },
        cellStyle: const pw.TextStyle(fontSize: 8),
        headerStyle: const pw.TextStyle(fontSize: 8),
        data: [
          for (final row in rows)
            [for (final cell in row) _latin(cell)],
        ],
      ),
    ],
  ));
  await Printing.layoutPdf(
      onLayout: (_) => doc.save(), name: 'jurnal-${mode.name}-$period.pdf');
}

/// Writes a one-sheet .xlsx (with the centred grayscale logo left to the PDF)
/// and opens the share sheet so it can be saved or sent.
Future<void> shareExcel(BusinessMode mode, String period) async {
  final j = await _journal(mode, period);
  String cell(String v) => '<c t="inlineStr"><is><t xml:space="preserve">'
      '${v.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '').replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')}'
      '</t></is></c>';
  final rows = [
    [ShopProfile.name],
    ['${AppLang.t('Jurnal Umum', 'General Journal', zh: '普通日记账', nan: '日記帳')} ${mode.label} | ${_rangeText(j.range)}'],
    _headers,
    ..._table(j.lines, j.total, j.net),
  ];
  // Debit and credit become real numbers so Excel can add them up.
  String row(List<String> values) {
    final cells = StringBuffer();
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      final digits = v.replaceAll(RegExp(r'[^0-9]'), '');
      if (i >= 4 && v.contains('Rp') && v.endsWith(',00')) {
        final whole = int.parse(digits) ~/ 100;
        cells.write('<c s="1"><v>${v.contains('-') ? -whole : whole}</v></c>');
      } else {
        cells.write(cell(v));
      }
    }
    return '<row>$cells</row>';
  }

  await _shareXlsx(rows.map(row).join(), 'jurnal-${mode.name}-$period');
}

/// Zips [sheetRows] into a one-sheet workbook and opens the share sheet.
Future<void> _shareXlsx(String sheetRows, String name,
    {String sheetName = 'Jurnal',
    String cols =
        '<cols><col min="1" max="1" width="22" customWidth="1"/><col min="2" max="2" width="24" customWidth="1"/><col min="3" max="3" width="48" customWidth="1"/><col min="4" max="4" width="6" customWidth="1"/><col min="5" max="6" width="20" customWidth="1"/></cols>'}) async {
  const ns = 'http://schemas.openxmlformats.org';
  const type = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final files = {
    '[Content_Types].xml':
        '<Types xmlns="$ns/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="$type.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="$type.styles+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="$type.worksheet+xml"/></Types>',
    '_rels/.rels':
        '<Relationships xmlns="$ns/package/2006/relationships"><Relationship Id="rId1" Type="$ns/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml':
        '<workbook xmlns="$ns/spreadsheetml/2006/main" xmlns:r="$ns/officeDocument/2006/relationships"><sheets><sheet name="$sheetName" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<Relationships xmlns="$ns/package/2006/relationships"><Relationship Id="rId1" Type="$ns/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="$ns/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>',
    'xl/styles.xml':
        '<styleSheet xmlns="$ns/spreadsheetml/2006/main"><numFmts count="1"><numFmt numFmtId="164" formatCode="&quot;Rp &quot;#,##0.00"/></numFmts><fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border/></borders><cellStyleXfs count="1"><xf/></cellStyleXfs><cellXfs count="2"><xf/><xf numFmtId="164" applyNumberFormat="1"/></cellXfs></styleSheet>',
    'xl/worksheets/sheet1.xml':
        '<worksheet xmlns="$ns/spreadsheetml/2006/main">$cols<sheetData>$sheetRows</sheetData></worksheet>',
  };
  final archive = Archive();
  files.forEach((name, xml) {
    final bytes = utf8.encode(xml);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  final Object? zip = ZipEncoder().encode(archive);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name.xlsx');
  await file.writeAsBytes(zip! as List<int>);
  await Share.shareXFiles([XFile(file.path)]);
}

List<String> _profitHeaders() => [
      AppLang.t('Periode', 'Period', zh: '期间', nan: '期間'),
      AppLang.t('Omzet', 'Sales', zh: '营业额', nan: '收入'),
      AppLang.t('Modal', 'Cost', zh: '成本', nan: '本錢'),
      AppLang.t('Kas Keluar', 'Cash Out', zh: '现金支出', nan: '現金支出'),
      AppLang.t('Laba Bersih', 'Net Profit', zh: '净利润', nan: '淨利'),
    ];

List<(String, List<int>)> _profitRows(List<ProfitRow> rows) {
  (String, List<int>) line(String label, int sales, int cost, int expense) =>
      (label, [sales, cost, expense, sales - cost - expense]);
  return [
    for (final r in rows) line(r.label, r.sales, r.cost, r.expense),
    line(
        'Total',
        rows.fold(0, (sum, r) => sum + r.sales),
        rows.fold(0, (sum, r) => sum + r.cost),
        rows.fold(0, (sum, r) => sum + r.expense)),
  ];
}

String _profitTitle(BusinessMode mode, String range) =>
    '${AppLang.t('Laba Bersih', 'Net Profit', zh: '净利润', nan: '淨利')} ${mode.label} | $range';

Future<void> printProfit(
    BusinessMode mode, String range, List<ProfitRow> rows) async {
  final (headers, title) =
      AppLang.latin(() => (_profitHeaders(), _profitTitle(mode, range)));
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    build: (_) => [
      ..._logo(),
      pw.Center(child: pw.Text(_latin(ShopProfile.name))),
      pw.Center(child: pw.Text(_latin(title))),
      pw.SizedBox(height: 12),
      pw.TableHelper.fromTextArray(
        headers: headers,
        cellStyle: const pw.TextStyle(fontSize: 8),
        headerStyle: const pw.TextStyle(fontSize: 8),
        data: [
          for (final (label, values) in _profitRows(rows))
            [label, for (final v in values) formatRupiah(v)],
        ],
      ),
    ],
  ));
  await Printing.layoutPdf(
      onLayout: (_) => doc.save(), name: 'laba-${mode.name}.pdf');
}

Future<void> shareProfitExcel(
    BusinessMode mode, String range, List<ProfitRow> rows) async {
  String text(String v) => '<c t="inlineStr"><is><t xml:space="preserve">'
      '${v.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '').replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')}'
      '</t></is></c>';
  final sheet = [
    text(ShopProfile.name),
    text(_profitTitle(mode, range)),
    _profitHeaders().map(text).join(),
    for (final (label, values) in _profitRows(rows))
      '${text(label)}${values.map((v) => '<c s="1"><v>$v</v></c>').join()}',
  ].map((cells) => '<row>$cells</row>').join();
  await _shareXlsx(sheet, 'laba-${mode.name}',
      sheetName: 'Laba',
      cols: '<cols><col min="1" max="5" width="22" customWidth="1"/></cols>');
}
