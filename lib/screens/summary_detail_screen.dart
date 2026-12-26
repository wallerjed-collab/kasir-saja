// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';
import '../utils/period.dart';
import 'receipt_screen.dart';

/// Which summary card was tapped.
enum SummaryDetail { sales, paid, receivable }

typedef _Data = ({
  List<Transaction> rows,
  Map<int, String> names,
  List<Customer> debtors,
});

class SummaryDetailScreen extends StatefulWidget {
  const SummaryDetailScreen(
      {super.key,
      required this.mode,
      required this.kind,
      required this.period});

  final Period period;
  final BusinessMode mode;
  final SummaryDetail kind;

  @override
  State<SummaryDetailScreen> createState() => _SummaryDetailScreenState();
}

class _SummaryDetailScreenState extends State<SummaryDetailScreen> {
  late final Future<_Data> _future = _load();

  Future<_Data> _load() async {
    final db = DatabaseHelper.instance;
    final all = widget.kind == SummaryDetail.receivable;
    final rows = await db.getTransactions(
      mode: widget.mode,
      from: all ? null : widget.period.from,
      // getTransactions includes `to`, the period end is exclusive.
      to: all
          ? null
          : widget.period.to.subtract(const Duration(seconds: 1)),
      limit: 1000000,
    );
    final customers = await db.getCustomers(mode: widget.mode);
    return (
      rows: rows,
      names: {for (final c in customers) c.id!: c.name},
      debtors: all ? await db.getDebtors(widget.mode) : const <Customer>[],
    );
  }

  /// Same rows as the matching card total.
  bool _matches(Transaction t) => widget.kind == SummaryDetail.paid
      ? t.type == TransactionType.repayment
      : t.type == TransactionType.sale ||
          t.type == TransactionType.credit ||
          (t.type == TransactionType.containerIn && t.totalPrice > 0);

  Widget _tile(Transaction t, Map<int, String> names) => ListTile(
        title: Text(t.itemName),
        subtitle: Text(
            '${names[t.customerId] ?? AppLang.t('Umum', 'Walk-in', zh: '散客', nan: '過路客')} • ${t.type.label}\n${t.createdAt}'),
        isThreeLine: true,
        trailing: Text(formatRupiah(t.totalPrice)),
        // Payments have no receipt of their own.
        onTap: t.type == TransactionType.repayment
            ? null
            : () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => ReceiptScreen(txId: t.id!)),
                ),
      );

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.kind) {
      SummaryDetail.sales => widget.mode.summaryLabel(widget.period.name),
      SummaryDetail.paid => AppLang.t('Cicilan Masuk ${widget.period.name}',
          'Payments Received ${widget.period.name}', zh: '${widget.period.name}已收分期', nan: '${widget.period.name}收著的錢'),
      SummaryDetail.receivable =>
        AppLang.t('Rincian Piutang', 'Receivables Detail', zh: '应收明细', nan: '欠數明細'),
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: FutureBuilder<_Data>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('${snapshot.error}'));
          }
          final data = snapshot.data;
          if (data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final children = widget.kind == SummaryDetail.receivable
              ? <Widget>[
                  for (final c in data.debtors)
                    ExpansionTile(
                      title: Text(c.name),
                      trailing: Text(formatRupiah(c.debt)),
                      children: [
                        for (final t in data.rows.where((t) =>
                            t.customerId == c.id &&
                            (t.unpaidAmount != 0 ||
                                t.type == TransactionType.repayment)))
                          _tile(t, data.names),
                      ],
                    ),
                ]
              : <Widget>[
                  for (final t in data.rows.where(_matches))
                    _tile(t, data.names),
                ];
          if (children.isEmpty) {
            return Center(
                child: Text(AppLang.t('Belum ada data.', 'No data yet.', zh: '暂无数据。', nan: '猶無資料。')));
          }
          return ListView(children: children);
        },
      ),
    );
  }
}
