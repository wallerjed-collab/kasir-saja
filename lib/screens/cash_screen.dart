// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../utils/app_lang.dart';
import '../utils/responsive.dart';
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
      'Saldo kas tidak cukup.', 'Not enough cash in the box.', zh: '现金箱余额不足。', nan: '錢櫃的錢無夠。');

  Future<void> _add(bool isIn) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    var isStock = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => FormDialog(
 title: Text(isIn
            ? AppLang.t('Kas Masuk', 'Cash In', zh: '收入现金', nan: '入錢')
            : AppLang.t('Kas Keluar', 'Cash Out', zh: '支出现金', nan: '出錢')),
        content: Column(
          children: [
            TextField(
              controller: amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                  labelText: AppLang.t('Nominal', 'Amount', zh: '金额', nan: '金額'),
                  prefixText: 'Rp '),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              decoration: InputDecoration(
                  labelText: AppLang.t('Keterangan *', 'Description *', zh: '说明 *', nan: '說明 *')),
            ),
            if (!isIn && widget.mode.supportsStock)
              StatefulBuilder(
                builder: (_, setLocal) => CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLang.t('Belanja stok', 'Stock purchase', zh: '进货', nan: '補貨')),
                  subtitle: Text(AppLang.t(
                      'Tidak memotong laba. Isi Harga Modal barangnya.',
                      'Not deducted from profit. Fill in the item cost price.', zh: '不从利润中扣除,请填写商品成本价。', nan: '袂扣利潤,請填貨的本錢價。')),
                  value: isStock,
                  onChanged: (v) => setLocal(() => isStock = v ?? false),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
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
            child: Text(AppLang.t('Simpan', 'Save', zh: '保存', nan: '儉起來')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final value = int.parse(amount.text);
    final saved = await DatabaseHelper.instance
        .addCash(widget.mode, isIn ? value : -value, note.text.trim(),
            isStock: isStock);
    if (!mounted) return;
    if (!saved) _say(_short);
    await _load();
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(scrollable: true, 
        content: Text(AppLang.t(
            'Hapus catatan "${row['note']}"?', 'Delete "${row['note']}"?', zh: '删除“${row['note']}”?', nan: '欲刣掉「${row['note']}」?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLang.t('Hapus', 'Delete', zh: '删除', nan: '刣掉')),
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
      appBar: AppBar(title: Text(AppLang.t('Kas Kecil', 'Petty Cash', zh: '小额现金', nan: '零星現金'))),
      body: SafeCenter(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
 ResponsiveHeader(children: [
 Text(
 '${AppLang.t('Saldo', 'Balance', zh: '余额', nan: '餘額')}: ${formatRupiah(_balance)}',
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
                      label: Text(AppLang.t('Kas Masuk', 'Cash In', zh: '收入现金', nan: '入錢')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _add(false),
                      icon: const Icon(Icons.remove),
                      label: Text(AppLang.t('Kas Keluar', 'Cash Out', zh: '支出现金', nan: '出錢')),
                    ),
                  ),
                ],
              ),
              ]),
 for (final r in _rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r['is_stock'] == 1
                      ? '${r['note']} • ${AppLang.t('Belanja stok', 'Stock purchase', zh: '进货', nan: '補貨')}'
                      : '${r['note']}'),
                  subtitle: Text(
                      '${r['created_at']}\n${formatRupiah(r['amount'] as int)}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: AppLang.t('Hapus', 'Delete', zh: '删除', nan: '刣掉'),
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
