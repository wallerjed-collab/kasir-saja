// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_helper.dart';
import '../utils/report_pdf.dart';

typedef _Profit = ({List<ProfitRow> rows, int uncosted});

const Color _salesColor = Color(0xFF2563EB);
const Color _costColor = Color(0xFFEA580C);
const Color _profitColor = Color(0xFF15803D);

/// Sales, cost, expenses and net profit for a chosen period.
class ProfitScreen extends StatefulWidget {
  const ProfitScreen({super.key, required this.mode});

  final BusinessMode mode;

  @override
  State<ProfitScreen> createState() => _ProfitScreenState();
}

class _ProfitScreenState extends State<ProfitScreen> {
  String _period = 'today';
  late Future<_Profit> _future = _load();

  Map<String, String> get _periods => {
        'today': AppLang.t('Hari ini', 'Today'),
        'week': AppLang.t('7 hari', '7 days'),
        'month': AppLang.t('Bulan ini', 'This month'),
        'all': AppLang.t('Semua', 'All'),
      };

  DateTime? get _from {
    final now = DateTime.now();
    return switch (_period) {
      'today' => DateTime(now.year, now.month, now.day),
      'week' => DateTime(now.year, now.month, now.day - 6),
      'month' => DateTime(now.year, now.month),
      _ => null,
    };
  }

  String get _range {
    final from = _from;
    return from == null
        ? _periods['all']!
        : '${formatDate(from)} - ${formatDate(DateTime.now())}';
  }

  Future<_Profit> _load() =>
      DatabaseHelper.instance.getProfit(widget.mode, from: _from);

  Future<void> _export(Future<void> Function() run) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await run();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Widget _line(String label, int amount, Color color, {bool strong = false}) =>
      ListTile(
        dense: true,
        leading: Icon(Icons.circle, size: 12, color: color),
        title: Text(label),
        trailing: Text(
          formatRupiah(amount),
          style: TextStyle(
              fontSize: strong ? 18 : 14,
              fontWeight: strong ? FontWeight.bold : FontWeight.w500),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(AppLang.t(
              'Siklus & Analisis Laba Bersih', 'Net Profit Analysis'))),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: FutureBuilder<_Profit>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('${snapshot.error}'));
              }
              final data = snapshot.data;
              if (data == null ||
                  snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              return _content(data);
            },
          ),
        ),
      ),
    );
  }

  Widget _content(_Profit data) {
    final rows = data.rows;
    final sales = rows.fold<int>(0, (sum, r) => sum + r.sales);
    final cost = rows.fold<int>(0, (sum, r) => sum + r.cost);
    final expense = rows.fold<int>(0, (sum, r) => sum + r.expense);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final p in _periods.entries)
              ChoiceChip(
                label: Text(p.value),
                selected: _period == p.key,
                onSelected: (_) => setState(() {
                  _period = p.key;
                  _future = _load();
                }),
              ),
          ],
        ),
        Card(
          child: Column(
            children: [
              _line('(+) ${AppLang.t('Omzet / Penjualan Kotor', 'Gross Sales')}',
                  sales, _salesColor),
              _line('(-) ${AppLang.t('Harga Pokok / Modal', 'Cost of Goods')}',
                  cost, _costColor),
              _line(
                  '(-) ${AppLang.t('Pengeluaran Kas Kecil', 'Petty Cash Spent')}',
                  expense,
                  Colors.grey),
              const Divider(height: 1),
              _line('(=) ${AppLang.t('Laba Bersih Akhir', 'Net Profit')}',
                  sales - cost - expense, _profitColor,
                  strong: true),
            ],
          ),
        ),
        Text(AppLang.t(
            'Belanja barang dagangan yang dicatat di Kas Kecil ikut mengurangi laba, meskipun Harga Modalnya sudah dihitung.',
            'Goods bought through petty cash also lower profit, even though their cost price is already counted.')),
        if (data.uncosted > 0)
          Text(AppLang.t(
              '${data.uncosted} baris penjualan belum memiliki Harga Modal, sehingga laba tampak lebih besar.',
              '${data.uncosted} sales line(s) have no cost price, so profit looks higher.')),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          Center(
              child: Text(AppLang.t(
                  'Belum ada data pada periode ini.', 'No data for this period.')))
        else ...[
          Wrap(
            spacing: 12,
            children: [
              for (final (color, label) in [
                (_salesColor, AppLang.t('Omzet', 'Sales')),
                (_costColor, AppLang.t('Modal', 'Cost')),
                (_profitColor, AppLang.t('Laba', 'Profit')),
              ])
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.square, size: 12, color: color),
                  const SizedBox(width: 4),
                  Text(label),
                ]),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: CustomPaint(
                size: Size(math.max(box.maxWidth, rows.length * 56.0), 200),
                painter: _ChartPainter(
                    rows, Theme.of(context).colorScheme.onSurface),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Export PDF'),
                onPressed: () =>
                    _export(() => printProfit(widget.mode, _range, rows)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.table_view_outlined),
                label: const Text('Export Excel'),
                onPressed: () =>
                    _export(() => shareProfitExcel(widget.mode, _range, rows)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Three bars per period; a loss hangs below the zero line.
class _ChartPainter extends CustomPainter {
  _ChartPainter(this.rows, this.textColor);

  final List<ProfitRow> rows;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    var high = 1;
    var low = 0;
    for (final r in rows) {
      high = math.max(high, math.max(r.sales, r.cost));
      low = math.min(low, r.sales - r.cost - r.expense);
    }
    const labelHeight = 18.0;
    final scale = (size.height - labelHeight) / (high - low);
    final zero = high * scale;
    final group = size.width / rows.length;
    final width = math.min(group / 4, 24.0);
    canvas.drawLine(
        Offset(0, zero), Offset(size.width, zero), Paint()..color = textColor);
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final left = i * group + (group - width * 3) / 2;
      final bars = [
        (r.sales, _salesColor),
        (r.cost, _costColor),
        (r.sales - r.cost - r.expense, _profitColor),
      ];
      for (var b = 0; b < bars.length; b++) {
        final (value, color) = bars[b];
        final x = left + b * width;
        canvas.drawRect(
            Rect.fromPoints(
                Offset(x, zero), Offset(x + width - 2, zero - value * scale)),
            Paint()..color = color);
      }
      // "2026-12-26" shows as "12-26"; a month "2026-12" stays whole.
      final label = TextPainter(
        text: TextSpan(
            text: r.label.length > 7 ? r.label.substring(5) : r.label,
            style: TextStyle(color: textColor, fontSize: 10)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: group);
      label.paint(
          canvas,
          Offset(i * group + (group - label.width) / 2,
              size.height - labelHeight + 4));
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.rows != rows || old.textColor != textColor;
}
