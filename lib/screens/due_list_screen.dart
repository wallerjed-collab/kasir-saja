import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/transaction.dart';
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
        SnackBar(content: Text('Gagal memuat daftar tagihan: $e')),
      );
    }
  }

  Future<void> _settleDebt(Customer customer) async {
    if (customer.id == null || customer.debt <= 0) return;

    final tx = Transaction(
      customerId: customer.id,
      mode: widget.mode,
      type: TransactionType.repayment,
      itemName: 'Pelunasan Kasbon',
      quantity: 1,
      unit: 'kali',
      unitPrice: customer.debt,
      totalPrice: customer.debt,
      paymentMethod: PaymentMethod.cash,
      note: 'Dilunasi dari daftar tagihan',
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
      itemName: 'Pengembalian Galon/Tabung',
      quantity: customer.containerBalance.toDouble(),
      unit: 'unit',
      unitPrice: 0,
      totalPrice: 0,
      note: 'Dikembalikan penuh',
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
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Semua beres!\nTidak ada kasbon atau pinjaman galon/tabung saat ini.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: Colors.grey),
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
                                        'Kasbon ${WaHelper.formatRupiah(c.debt)}',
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
                                  child: Text('Alamat: ${c.address}'),
                                ),
                              if (c.containerBalance > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Pinjam Galon/Tabung: ${c.containerBalance} unit',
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
                                    label: const Text('Kirim WA'),
                                    onPressed: () async {
                                      final msg = WaHelper.buildReminderMessage(
                                        customerName: c.name,
                                        serviceType: widget.mode.name,
                                        itemsSummary: 'Layanan ${widget.mode.name}',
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
                                          const SnackBar(
                                            content: Text(
                                              'Nomor WA kosong atau WhatsApp tidak terpasang.',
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
                                      label: const Text('Lunasi'),
                                      onPressed: () => _settleDebt(c),
                                    ),
                                  if (c.containerBalance > 0)
                                    OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.local_drink_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('Galon Kembali'),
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