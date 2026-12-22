import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_helper.dart';
import '../utils/wa_helper.dart';

Future<void> showTransactionDetailSheet(
  BuildContext context, {
  required Transaction tx,
  Customer? customer,
}) async {
  final date = parseStoredDateTime(tx.createdAt);
  final dateText = date == null ? '-' : formatDateTime(date);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppLang.t('Detail Transaksi', 'Transaction Detail'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Chip(
                label: Text(tx.type.label),
                backgroundColor: tx.type == TransactionType.credit
                    ? Colors.red.shade50
                    : Colors.teal.shade50,
              ),
            ],
          ),
          const Divider(height: 24),
          _detailRow(AppLang.t('Item', 'Item'), tx.itemName),
          _detailRow(
            AppLang.t('Pelanggan', 'Customer'),
            customer?.name ?? AppLang.t('Umum', 'Walk-in'),
          ),
          if ((customer?.phone ?? '').isNotEmpty)
            _detailRow('WhatsApp', customer!.phone!),
          _detailRow(
            AppLang.t('Jumlah', 'Quantity'),
            '${formatQuantity(tx.quantity)} ${tx.unit} × ${formatRupiah(tx.unitPrice)}',
          ),
          _detailRow(
            AppLang.t('Total', 'Total'),
            formatRupiah(tx.totalPrice),
            boldValue: true,
          ),
          _detailRow(AppLang.t('Waktu', 'Time'), dateText),
          if ((tx.note ?? '').isNotEmpty)
            _detailRow(AppLang.t('Catatan', 'Note'), tx.note!),
          const SizedBox(height: 20),
          if ((customer?.phone ?? '').isNotEmpty)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade600,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.chat),
                label: Text(AppLang.t('Kirim Nota ke WhatsApp', 'Send Receipt via WA')),
                onPressed: () async {
                  final msg = WaHelper.buildReminderMessage(
                    customerName: customer!.name,
                    serviceType: tx.mode.name,
                    itemsSummary:
                        '${formatQuantity(tx.quantity)} ${tx.unit} ${tx.itemName} (${formatRupiah(tx.totalPrice)})',
                    unpaidAmount: tx.type == TransactionType.credit ? tx.totalPrice : 0,
                  );
                  await WaHelper.sendWhatsApp(phone: customer.phone!, message: msg);
                },
              ),
            ),
        ],
      ),
    ),
  );
}

Future<void> _showEditCustomerDialog(
  BuildContext context, {
  required Customer customer,
  VoidCallback? onUpdated,
}) async {
  final nameCtrl = TextEditingController(text: customer.name);
  final phoneCtrl = TextEditingController(text: customer.phone ?? '');
  final addrCtrl = TextEditingController(text: customer.address ?? '');

  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(AppLang.t('Edit Pelanggan', 'Edit Customer')),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameCtrl,
            decoration: InputDecoration(
              labelText: AppLang.t('Nama Pelanggan *', 'Customer Name *'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: AppLang.t('No. WhatsApp', 'WhatsApp Number'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: addrCtrl,
            decoration: InputDecoration(
              labelText: AppLang.t('Alamat / Blok', 'Address / Note'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(AppLang.t('Batal', 'Cancel')),
        ),
        FilledButton(
          onPressed: () async {
            final newName = nameCtrl.text.trim();
            if (newName.isEmpty || customer.id == null) return;
            final db = await DatabaseHelper.instance.database;
            await db.update(
              'customers',
              {
                'name': newName,
                'phone': phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
                'address': addrCtrl.text.trim().isEmpty ? null : addrCtrl.text.trim(),
              },
              where: 'id = ?',
              whereArgs: [customer.id],
            );
            if (ctx.mounted) Navigator.pop(ctx, true);
          },
          child: Text(AppLang.t('Simpan', 'Save')),
        ),
      ],
    ),
  );

  if (saved == true) {
    onUpdated?.call();
  }
}

Future<void> _confirmDeleteCustomer(
  BuildContext context, {
  required Customer customer,
  VoidCallback? onUpdated,
}) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(AppLang.t('Hapus Pelanggan?', 'Delete Customer?')),
      content: Text(
        AppLang.t(
          'Yakin ingin menghapus "${customer.name}" beserta riwayat transaksinya?',
          'Are you sure you want to delete "${customer.name}" and their transaction history?',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(AppLang.t('Batal', 'Cancel')),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(AppLang.t('Hapus', 'Delete')),
        ),
      ],
    ),
  );

  if (confirm == true && customer.id != null) {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      await txn.delete('transactions', where: 'customer_id = ?', whereArgs: [customer.id]);
      await txn.delete('customers', where: 'id = ?', whereArgs: [customer.id]);
    });
    onUpdated?.call();
  }
}

Future<void> showCustomerDetailSheet(
  BuildContext context, {
  required Customer customer,
  required BusinessMode mode,
  VoidCallback? onUpdated,
}) async {
  final allTx = await DatabaseHelper.instance.getTransactions(mode: mode, limit: 1000000);
  final customerTx = allTx.where((t) => t.customerId == customer.id).toList();

  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (_, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                child: Text(
                  customer.name.isNotEmpty ? customer.name[0].toUpperCase() : '?',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.name,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      (customer.phone ?? '').isNotEmpty
                          ? 'WA: ${customer.phone}'
                          : AppLang.t('Nomor WA belum diisi', 'No WhatsApp number'),
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                    if ((customer.address ?? '').isNotEmpty)
                      Text(
                        customer.address!,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: AppLang.t('Edit Pelanggan', 'Edit Customer'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _showEditCustomerDialog(context, customer: customer, onUpdated: onUpdated);
                },
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                tooltip: AppLang.t('Hapus Pelanggan', 'Delete Customer'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _confirmDeleteCustomer(context, customer: customer, onUpdated: onUpdated);
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Card(
                  color: customer.debt > 0 ? Colors.red.shade50 : Colors.grey.shade100,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(AppLang.t('Sisa Piutang', 'Unpaid Debt'), style: const TextStyle(fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          formatRupiah(customer.debt),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: customer.debt > 0 ? Colors.red.shade700 : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Card(
                  color: customer.containerBalance > 0 ? Colors.orange.shade50 : Colors.grey.shade100,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(AppLang.t('Pinjam Tabung', 'Lent Containers'), style: const TextStyle(fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          '${customer.containerBalance} unit',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            AppLang.t('Riwayat Jual Beli & Piutang (${customerTx.length})', 'Transaction & Debt History (${customerTx.length})'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (customerTx.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                AppLang.t('Belum ada riwayat transaksi.', 'No transactions yet.'),
                style: const TextStyle(color: Colors.grey),
              ),
            )
          else
            for (final tx in customerTx)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tx.itemName),
                subtitle: Text('${tx.type.label} • ${formatQuantity(tx.quantity)} ${tx.unit}'),
                trailing: Text(
                  formatRupiah(tx.totalPrice),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: tx.type == TransactionType.credit
                        ? Colors.red.shade700
                        : tx.type == TransactionType.repayment
                            ? Colors.green.shade700
                            : Colors.black87,
                  ),
                ),
              ),
        ],
      ),
    ),
  );
}

Widget _detailRow(String label, String value, {bool boldValue = false}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Colors.grey.shade600)),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontWeight: boldValue ? FontWeight.bold : FontWeight.w500,
              fontSize: boldValue ? 16 : 14,
            ),
          ),
        ),
      ],
    ),
  );
}
