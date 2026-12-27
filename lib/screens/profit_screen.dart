// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../utils/app_lang.dart';
import '../utils/responsive.dart';
import '../utils/currency_formatter.dart';
import '../utils/period.dart';
import '../utils/report_pdf.dart';

const _colors = [Color(0xFF2563EB), Color(0xFFEA580C), Color(0xFF15803D)];

/// Net profit chart and export for the period chosen on the summary tab.
class ProfitScreen extends StatefulWidget {
  const ProfitScreen({super.key, required this.mode, required this.period});

  final BusinessMode mode;
  final Period period;

  @override
  State<ProfitScreen> createState() => _ProfitScreenState();
}

class _ProfitScreenState extends State<ProfitScreen> {
  late final Future<List<ProfitRow>> _future = DatabaseHelper.instance
      .getProfit(widget.mode, widget.period.from, widget.period.to);

  Future<void> _export(Future<void> Function() run) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await run();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(AppLang.t('Analisis Laba Bersih', 'Net Profit Analysis', zh: '净利润分析', nan: '淨利分析'))),
      body: FutureBuilder<List<ProfitRow>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('${snapshot.error}'));
          }
          final rows = snapshot.data;
          if (rows == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return SafeArea(top: false, child: _content(rows));
        },
      ),
    );
  }

  Widget _content(List<ProfitRow> rows) {
    final range = widget.period.dates;
    final labels = [
      AppLang.t('Omzet', 'Sales', zh: '营业额', nan: '收入'),
      AppLang.t('Modal', 'Cost', zh: '成本', nan: '本錢'),
      AppLang.t('Laba', 'Profit', zh: '利润', nan: '利潤'),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(range, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          Center(
              child: Text(AppLang.t('Belum ada data.', 'No data yet.', zh: '暂无数据。', nan: '猶無資料。')))
        else ...[
          Wrap(
            spacing: 12,
            children: [
              for (var i = 0; i < labels.length; i++)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.square, size: 12, color: _colors[i]),
                  const SizedBox(width: 4),
                  Text(labels[i]),
                ]),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: CustomPaint(
                size: Size(math.max(box.maxWidth, rows.length * 56.0), 220),
                painter: _ChartPainter(
                    rows, Theme.of(context).colorScheme.onSurface),
              ),
            ),
          ),
          CardGrid(children: [
 for (final r in rows)
 ListTile(
 dense: true,
              title: Text(r.label),
              trailing: Text(formatRupiah(r.sales - r.cost - r.expense)),
 ),
 ]),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Export PDF'),
          onPressed: rows.isEmpty
              ? null
              : () => _export(() => printProfit(widget.mode, range, rows)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.table_view_outlined),
          label: const Text('Export Excel'),
          onPressed: rows.isEmpty
              ? null
              : () =>
                  _export(() => shareProfitExcel(widget.mode, range, rows)),
        ),
      ],
    );
  }
}

/// Three bars per day or month; a loss hangs below the zero line.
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
      final values = [r.sales, r.cost, r.sales - r.cost - r.expense];
      for (var b = 0; b < values.length; b++) {
        final x = left + b * width;
        canvas.drawRect(
            Rect.fromPoints(Offset(x, zero),
                Offset(x + width - 2, zero - values[b] * scale)),
            Paint()..color = _colors[b]);
      }
      // A day shows as "12-26"; a month "2026-12" stays whole.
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
