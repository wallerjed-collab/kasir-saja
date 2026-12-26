// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'detail_sheets.dart';
import '../utils/billing.dart';
import 'qris_screen.dart';
import '../utils/shop_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/date_helper.dart';
import '../utils/search_field.dart';
import '../utils/wa_helper.dart';

class DueListScreen extends StatefulWidget {
  const DueListScreen({
    super.key,
    required this.mode,
    this.token = 0,
    this.onDataChanged,
  });

  final BusinessMode mode;
  final int token;
  final VoidCallback? onDataChanged;

  @override
  State<DueListScreen> createState() => _DueListScreenState();
}

class _DueListScreenState extends State<DueListScreen> {
  bool _isLoading = true;
  List<Customer> _customers = [];
  Map<int, List<Transaction>> _creditHistoryByCustomer = {};
  bool _busy = false;
  Map<int, List<RentalLot>> _lots = {};
  String _search = '';
  Set<int> _matches = {};

  List<Customer> get _visible => _search.trim().isEmpty
      ? _customers
      : _customers.where((c) => _matches.contains(c.id)).toList();

  Future<void> _onSearch(String value) async {
    _search = value;
    final ids = value.trim().isEmpty
        ? <int>{}
        : await DatabaseHelper.instance.searchCustomerIds(widget.mode, value);
    // A slower, older query must not replace the newest result.
    if (!mounted || value != _search) return;
    setState(() => _matches = ids);
  }

  @override
  void initState() {
    super.initState();
    _loadDueCustomers();
  }

  @override
  void didUpdateWidget(covariant DueListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode || oldWidget.token != widget.token) {
      _loadDueCustomers();
    }
  }

  Future<void> _loadDueCustomers() async {
    if (!mounted) return;
    try {
      final db = DatabaseHelper.instance;
      final allCustomers = await db.getCustomers(mode: widget.mode);
      final allTx = await db.getTransactions(mode: widget.mode, limit: 1000000);

      final filtered = allCustomers
          .where((c) => c.debt > 0 || c.hasLentContainers)
          .toList()
        ..sort((a, b) => b.debt.compareTo(a.debt));

      final Map<int, List<Transaction>> historyMap = {};
      for (final tx in allTx) {
        if (tx.customerId != null &&
            (tx.type == TransactionType.credit ||
                tx.type == TransactionType.repayment)) {
          historyMap.putIfAbsent(tx.customerId!, () => []).add(tx);
        }
      }

      final lots = widget.mode == BusinessMode.rental
          ? await DatabaseHelper.instance.getRentalLots()
          : <int, List<RentalLot>>{};
      bool isLate(Customer c) => (lots[c.id] ?? const []).any((l) => l.isOverdue);
      // Overdue rentals first.
      final ordered = [...filtered.where(isLate), ...filtered.where((c) => !isLate(c))];

      final matches = _search.trim().isEmpty
          ? <int>{}
          : await db.searchCustomerIds(widget.mode, _search);

      if (!mounted) return;
      setState(() {
        _matches = matches;
        _lots = lots;
        _customers = ordered;
        _creditHistoryByCustomer = historyMap;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLang.t(
              'Gagal memuat daftar tagihan: $e',
              'Failed to load receivables: $e', zh: '账单加载失败:$e', nan: '數單載袂起來:$e',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _settleDebt(Customer customer, {int? customAmount, PaymentMethod method = PaymentMethod.cash}) async {
    if (customer.id == null || customer.debt <= 0) return;
    final payAmount = customAmount ?? customer.debt;

    final tx = Transaction(
      customerId: customer.id,
      mode: widget.mode,
      type: TransactionType.repayment,
      itemName: payAmount >= customer.debt
          ? AppLang.t('Pelunasan Kasbon (${customer.name})', 'Full Debt Settlement (${customer.name})', zh: '结清欠款(${customer.name})', nan: '欠數還清(${customer.name})')
          : AppLang.t('Cicilan Kasbon (${customer.name})', 'Partial Debt Payment (${customer.name})', zh: '分期还款(${customer.name})', nan: '分期還數(${customer.name})'),
      quantity: 1,
      unit: 'kali',
      unitPrice: payAmount,
      totalPrice: payAmount,
      paymentMethod: method,
      note: AppLang.t('Dibayar dari Daftar Tagihan', 'Paid from the receivables list', zh: '在账单列表付款', nan: '佇數單清單付的'),
    );

    if (!await _record(tx)) return;

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            payAmount >= customer.debt
                ? AppLang.t('Utang ${customer.name} lunas & dihapus dari daftar piutang!', '${customer.name} debt settled!', zh: '${customer.name} 欠款已结清!', nan: '${customer.name} 的數還清矣!')
                : AppLang.t('Cicilan ${WaHelper.formatRupiah(payAmount)} dicatat!', 'Installment ${WaHelper.formatRupiah(payAmount)} recorded!', zh: '已记录分期 ${WaHelper.formatRupiah(payAmount)}!', nan: '分期 ${WaHelper.formatRupiah(payAmount)} 記好矣!'),
          ),
        ),
      );
    }
  }

  Future<void> _showPartialPayDialog(Customer customer) async {
    final controller = TextEditingController(text: '${customer.debt}');
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLang.t('Bayar / Cicil Utang', 'Pay / Settle Debt', zh: '还款 / 分期', nan: '還數 / 分期')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${customer.name} • ${AppLang.t('Sisa', 'Remaining', zh: '剩余', nan: '猶賰')}: ${WaHelper.formatRupiah(customer.debt)}'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              autofocus: true,
              decoration: InputDecoration(
                labelText: AppLang.t('Nominal Bayar (Rp)', 'Payment Amount (Rp)', zh: '付款金额(Rp)', nan: '付款金額(Rp)'),
                prefixText: 'Rp ',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
            onPressed: () {
              final val = int.tryParse(controller.text) ?? 0;
              if (val > 0) {
                Navigator.pop(ctx, val > customer.debt ? customer.debt : val);
              }
            },
            child: Text(AppLang.t('Simpan Pembayaran', 'Save Payment', zh: '保存付款', nan: '儉付款')),
          ),
        ],
      ),
    );
    if (result != null && result > 0) {
      await _settleDebt(customer, customAmount: result);
    }
  }

  Future<void> _returnContainers(
      Customer customer, String unit, int count, {String? item}) async {
    if (customer.id == null || count <= 0) return;

    final tx = Transaction(
      customerId: customer.id,
      mode: widget.mode,
      type: TransactionType.containerOut,
      itemName: item ??
          AppLang.t('$unit kembali (${customer.name})', '$unit returned (${customer.name})', zh: '$unit 已归还(${customer.name})', nan: '$unit 還矣(${customer.name})'),
      quantity: count.toDouble(),
      unit: unit,
      unitPrice: 0,
      totalPrice: 0,
      note: AppLang.t('Dikembalikan penuh', 'Fully returned', zh: '已全部归还', nan: '全部還矣'),
    );

    await _record(tx);
  }

  /// Saves once (ignores double taps) and refreshes every tab.
  Future<bool> _record(Transaction tx) async {
    if (_busy) return false;
    _busy = true;
    final onChanged = widget.onDataChanged;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await DatabaseHelper.instance.insertTransaction(tx);
      await _loadDueCustomers();
      onChanged?.call();
      return true;
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(AppLang.t('Gagal menyimpan: $e', 'Failed to save: $e', zh: '保存失败:$e', nan: '儉袂落:$e')),
      ));
      await _loadDueCustomers();
      return false;
    } finally {
      _busy = false;
    }
  }

  Future<bool> _confirm(String message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLang.t('Ya', 'Yes', zh: '是', nan: '是')),
          ),
        ],
      ),
    );
    return ok == true && mounted;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(AppLang.t('Daftar Tagihan', 'Receivables List', zh: '账单列表', nan: '數單清單'))),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _customers.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      AppLang.t(
                        'Semua beres!\nTidak ada kasbon atau pinjaman galon/tabung saat ini.',
                        'All clear!\nNo unpaid debts or lent containers right now.', zh: '一切结清!\n目前没有欠款或借出的桶/瓶。', nan: '攏清矣!\n這馬無欠數,嘛無借出的桶矸。',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: SearchField(initial: _search, onChanged: _onSearch),
                    ),
                    if (_visible.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(AppLang.t('Tidak ada yang cocok.', 'No matches.', zh: '没有匹配项。', nan: '揣無。')),
                      ),
                    Expanded(
                child: RefreshIndicator(
                  onRefresh: _loadDueCustomers,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                    itemCount: _visible.length,
                    itemBuilder: (context, index) {
                      final c = _visible[index];
                      final lots = _lots[c.id] ?? const <RentalLot>[];
                      final txHistory = _creditHistoryByCustomer[c.id] ?? const [];
                      final latestItems = txHistory
                          .where((t) => t.type == TransactionType.credit)
                          .take(3)
                          .map((t) {
                            final d = parseStoredDateTime(t.createdAt);
                            final dStr = d == null ? '' : ' (${formatDate(d)})';
                            return '• ${t.itemName} (${WaHelper.formatRupiah(t.totalPrice)})$dStr';
                          })
                          .join('\n');

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => showCustomerDetailSheet(context, customer: c, mode: widget.mode, onUpdated: () { _loadDueCustomers(); widget.onDataChanged?.call(); }),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      c.name,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  if (c.debt > 0)
                                    Chip(
                                      backgroundColor: Colors.red.shade600,
                                      label: Text(
                                        '${AppLang.t('Sisa Utang', 'Debt', zh: '欠款', nan: '欠數')} ${WaHelper.formatRupiah(c.debt)}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              Padding(padding: const EdgeInsets.only(top: 4), child: Text((c.phone ?? '').isNotEmpty ? 'WA: ${c.phone}' : AppLang.t('WA: belum diisi', 'WA: not set', zh: 'WA:未填', nan: 'WA:猶未填'), style: TextStyle(fontSize: 13, color: Colors.teal.shade800, fontWeight: FontWeight.w500))),
                              if ((c.address ?? '').isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('${AppLang.t('Alamat', 'Address', zh: '地址', nan: '地址')}: ${c.address}'),
                                ),
                              if (latestItems.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    latestItems,
                                    style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                                  ),
                                ),
                              if (c.hasLentContainers)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    widget.mode == BusinessMode.rental
                                        ? '${AppLang.t('Unit disewa', 'Units out', zh: '租出数量', nan: '租出的數量')}: ${c.containerBalance}'
                                        : '${AppLang.t('Dipinjam', 'Lent', zh: '借出', nan: '借出')}: ${BusinessMode.amount(c.gallonBalance, 'galon')} • ${BusinessMode.amount(c.containerBalance, 'tabung')}',
                                    style: TextStyle(
                                      color: Colors.orange.shade800,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              for (final lot in lots)
                                Text(
                                  '${lot.isOverdue ? AppLang.t('TERLAMBAT • ', 'OVERDUE • ', zh: '逾期 • ', nan: '過期 • ') : ''}${lot.label}',
                                  style: TextStyle(
                                    color: lot.isOverdue ? Colors.red.shade700 : null,
                                    fontWeight: lot.isOverdue ? FontWeight.bold : null,
                                  ),
                                ),
                              const Divider(height: 20),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green.shade600,
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: const Icon(Icons.chat, size: 18),
                                    label: Text(widget.mode == BusinessMode.rental
                                        ? AppLang.t('Kirim WA Pengingat', 'Send WA Reminder', zh: '发送 WA 提醒', nan: '寄 WA 提醒')
                                        : AppLang.t('Kirim WA', 'Send WA', zh: '发送 WA', nan: '寄 WA')),
                                    onPressed: () async {
                                      final summaryText = lots.isNotEmpty
                                          ? lots.map((l) => l.label).join(', ')
                                          : latestItems.isNotEmpty
                                          ? latestItems.replaceAll('\n', ', ')
                                          : '${AppLang.t('Layanan', 'Service', zh: '服务', nan: '工課')} ${widget.mode.label}';
                                      await sendBill(
                                        context,
                                        phone: c.phone ?? '',
                                        debt: c.debt,
                                        message: (transfer, qris) => WaHelper.buildReminderMessage(
                                          customerName: c.name,
                                          serviceType: widget.mode.name,
                                          itemsSummary: summaryText,
                                          unpaidAmount: c.debt,
                                          borrowedContainers: c.gallonBalance + c.containerBalance,
                                          includeTransfer: transfer,
                                          payByQris: qris,
                                          address: c.address ?? '',
                                        ),
                                      );
                                    },
                                  ),
                                  if (c.debt > 0) ...[
                                    if (ShopProfile.qris.isNotEmpty)
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.qr_code, size: 18),
                                        label: Text(AppLang.t('Bayar QRIS', 'Pay with QRIS', zh: 'QRIS 付款', nan: '用 QRIS 付')),
                                        onPressed: () async {
                                          if (await QrisScreen.show(context, c.debt)) {
                                            await _settleDebt(c, method: PaymentMethod.qris);
                                          }
                                        },
                                      ),
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.payments_outlined, size: 18),
                                      label: Text(AppLang.t('Cicil / Bayar', 'Pay Part', zh: '分期 / 付款', nan: '分期 / 付款')),
                                      onPressed: () => _showPartialPayDialog(c),
                                    ),
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.check_circle_outline, size: 18),
                                      label: Text(AppLang.t('Tandai Lunas', 'Mark Paid', zh: '标记已付清', nan: '記付清')),
                                      onPressed: () async {
                                        if (await _confirm(AppLang.t(
                                            '${c.name} melunasi ${WaHelper.formatRupiah(c.debt)} secara tunai?',
                                            '${c.name} pays ${WaHelper.formatRupiah(c.debt)} in cash?', zh: '${c.name} 用现金付 ${WaHelper.formatRupiah(c.debt)}?', nan: '${c.name} 用現金付 ${WaHelper.formatRupiah(c.debt)}?'))) {
                                          await _settleDebt(c);
                                        }
                                      },
                                    ),
                                  ],
                                  for (final (unit, count) in [
                                    ('galon', c.gallonBalance),
                                    (
                                      widget.mode == BusinessMode.rental ? 'unit' : 'tabung',
                                      c.containerBalance
                                    ),
                                  ])
                                    if (count > 0 && widget.mode != BusinessMode.rental)
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.undo, size: 18),
                                        label: Text(unit == 'unit'
                                            ? AppLang.t('Unit Kembali', 'Unit Returned', zh: '物品归还', nan: '物件還轉來')
                                            : unit == 'galon'
                                            ? AppLang.t('Galon Kembali', 'Gallons Back', zh: '水桶归还', nan: '水桶還轉來')
                                            : AppLang.t('Tabung Kembali', 'Cylinders Back', zh: '煤气瓶归还', nan: '瓦斯矸還轉來')),
                                        onPressed: () async {
                                          if (await _confirm(AppLang.t(
                                              '$count $unit dari ${c.name} sudah kembali semua?',
                                              'All $count $unit returned by ${c.name}?', zh: '${c.name} 的 $count $unit 已全部归还?', nan: '${c.name} 的 $count $unit 攏還矣?'))) {
                                            await _returnContainers(c, unit, count);
                                          }
                                        },
                                      ),
                                  for (final lot in lots)
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.undo, size: 18),
                                      label: Text('${AppLang.t('Kembali', 'Returned', zh: '归还', nan: '還轉來')}: ${lot.item} x${lot.count}'),
                                      onPressed: () async {
                                        if (await _confirm(AppLang.t(
                                            '${lot.item} x${lot.count} sudah dikembalikan ${c.name}?',
                                            '${c.name} returned ${lot.item} x${lot.count}?', zh: '${c.name} 已归还 ${lot.item} x${lot.count}?', nan: '${c.name} 已經還 ${lot.item} x${lot.count}?'))) {
                                          await _returnContainers(c, 'unit', lot.count, item: lot.item);
                                        }
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        ),
                      );
                    },
                  ),
                ),
                    ),
                  ],
                ),
    );
  }
}
