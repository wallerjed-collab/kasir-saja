import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/wa_helper.dart';

class DueListScreen extends StatefulWidget {
  const DueListScreen({super.key, required this.mode});

  final BusinessMode mode;

  @override
  State<DueListScreen> createState() => _DueListScreenState();
}

class _DueListScreenState extends State<DueListScreen> {
  bool _isLoading = true;
  List<Customer> _customers = [];

  @override
  void initState() {
    super.initState();
    _loadDueCustomers();
  }

  @override
  void didUpdateWidget(covariant DueListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      _loadDueCustomers();
    }
  }

  Future<void> _loadDueCustomers() async {
    setState(() => _isLoading = true);
    try {
      final all = await DatabaseHelper.instance.getCustomers(mode: widget.mode);
      final filtered = all
          .where((c) => c.debt > 0 || c.containerBalance > 0)
          .toList()
        ..sort((a, b) => b.debt.compareTo(a.debt));

      if (!mounted) return;
      setState(() {
        _customers = filtered;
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
              'Failed to load receivables: $e',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _settleDebt(Customer customer) async {
    if (customer.id == null || customer.debt <= 0) return;

    final tx = Transaction(
      customerId: customer.id,
      mode: widget.mode,
      type: TransactionType.repayment,
      itemName: AppLang.t('Pelunasan Kasbon', 'Debt Settlement'),
      quantity: 1,
      unit: 'kali',
      unitPrice: customer.debt,
      totalPrice: customer.debt,
      paymentMethod: PaymentMethod.cash,
      note: AppLang.t('Dilunasi dari daftar tagihan', 'Settled from due list'),
    );

    await DatabaseHelper.instance.insertTransaction(tx);
    await _loadDueCustomers();
  }

  Future<void> _returnContainers(Customer customer) async {
    if (customer.id == null || customer.containerBalance <= 0) return;

    final tx = Transaction(
      customerId: customer.id,
      mode: widget.mode,
      type: TransactionType.containerOut,
      itemName: AppLang.t('Pengembalian Galon/Tabung', 'Container Return'),
      quantity: customer.containerBalance.toDouble(),
      unit: 'unit',
      unitPrice: 0,
      totalPrice: 0,
      note: AppLang.t('Dikembalikan penuh', 'Fully returned'),
    );

    await DatabaseHelper.instance.insertTransaction(tx);
    await _loadDueCustomers();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _customers.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      AppLang.t(
                        'Semua beres!\nTidak ada kasbon atau pinjaman galon/tabung saat ini.',
                        'All clear!\nNo unpaid debts or lent containers right now.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadDueCustomers,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                    itemCount: _customers.length,
                    itemBuilder: (context, index) {
                      final c = _customers[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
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
                                        '${AppLang.t('Kasbon', 'Debt')} ${WaHelper.formatRupiah(c.debt)}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if ((c.address ?? '').isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    '${AppLang.t('Alamat', 'Address')}: ${c.address}',
                                  ),
                                ),
                              if (c.containerBalance > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    AppLang.t(
                                      'Pinjam Galon/Tabung: ${c.containerBalance} unit',
                                      'Lent Containers: ${c.containerBalance} unit(s)',
                                    ),
                                    style: TextStyle(
                                      color: Colors.orange.shade800,
                                      fontWeight: FontWeight.w600,
                                    ),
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
                                    label: Text(AppLang.t('Kirim WA', 'Send WA')),
                                    onPressed: () async {
                                      final msg = WaHelper.buildReminderMessage(
                                        customerName: c.name,
                                        serviceType: widget.mode.name,
                                        itemsSummary:
                                            '${AppLang.t('Layanan', 'Service')} ${widget.mode.name}',
                                        unpaidAmount: c.debt,
                                        borrowedContainers: c.containerBalance,
                                      );
                                      final sent = await WaHelper.sendWhatsApp(
                                        phone: c.phone ?? '',
                                        message: msg,
                                      );
                                      if (!sent && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              AppLang.t(
                                                'Nomor WA kosong atau WhatsApp tidak terpasang.',
                                                'WhatsApp number is empty or WhatsApp is not installed.',
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                  if (c.debt > 0)
                                    OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.check_circle_outline,
                                        size: 18,
                                      ),
                                      label: Text(AppLang.t('Lunasi', 'Settle')),
                                      onPressed: () => _settleDebt(c),
                                    ),
                                  if (c.containerBalance > 0)
                                    OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.local_drink_outlined,
                                        size: 18,
                                      ),
                                      label: Text(
                                        AppLang.t('Galon Kembali', 'Returned'),
                                      ),
                                      onPressed: () => _returnContainers(c),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
