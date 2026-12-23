// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';

/// Manual petty cash: money in and out, separate from sales.
class CashScreen extends StatefulWidget {
  const CashScreen({super.key, required this.mode});

  final BusinessMode mode;

  @override
  State<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends State<CashScreen> {
  List<Map<String, Object?>> _rows = const [];

  int get _balance =>
      _rows.fold<int>(0, (sum, r) => sum + (r['amount'] as int));

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await DatabaseHelper.instance.getCash(widget.mode);
    if (mounted) setState(() => _rows = rows);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  String get _short => AppLang.t(
      'Saldo kas tidak cukup.', 'Not enough cash in the box.');

  Future<void> _add(bool isIn) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(isIn
            ? AppLang.t('Kas Masuk', 'Cash In')
            : AppLang.t('Kas Keluar', 'Cash Out')),
        content: Column(
          children: [
            TextField(
              controller: amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                  labelText: AppLang.t('Nominal', 'Amount'),
                  prefixText: 'Rp '),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              decoration: InputDecoration(
                  labelText: AppLang.t('Keterangan *', 'Description *')),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () {
              // Incomplete input keeps the dialog open.
              if ((int.tryParse(amount.text) ?? 0) <= 0 ||
                  note.text.trim().isEmpty) {
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: Text(AppLang.t('Simpan', 'Save')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final value = int.parse(amount.text);
    final saved = await DatabaseHelper.instance
        .addCash(widget.mode, isIn ? value : -value, note.text.trim());
    if (!mounted) return;
    if (!saved) _say(_short);
    await _load();
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(AppLang.t(
            'Hapus catatan "${row['note']}"?', 'Delete "${row['note']}"?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLang.t('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done =
        await DatabaseHelper.instance.deleteCash(widget.mode, row['id'] as int);
    if (!mounted) return;
    if (!done) _say(_short);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppLang.t('Kas Kecil', 'Petty Cash'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${AppLang.t('Saldo', 'Balance')}: ${formatRupiah(_balance)}',
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _add(true),
                      icon: const Icon(Icons.add),
                      label: Text(AppLang.t('Kas Masuk', 'Cash In')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _add(false),
                      icon: const Icon(Icons.remove),
                      label: Text(AppLang.t('Kas Keluar', 'Cash Out')),
                    ),
                  ),
                ],
              ),
              for (final r in _rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${r['note']}'),
                  subtitle: Text(
                      '${r['created_at']}\n${formatRupiah(r['amount'] as int)}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(r),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
