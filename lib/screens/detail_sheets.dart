// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/billing.dart';
import 'receipt_screen.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_helper.dart';
import '../utils/wa_helper.dart';

Future<void> showTransactionDetailSheet(
  BuildContext context, {
  required Transaction tx,
  Customer? customer,
  VoidCallback? onChanged,
}) async {
  final date = parseStoredDateTime(tx.createdAt);
  final dateText = date == null ? '-' : formatDateTime(date);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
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
              Expanded(
                child: Text(
                  AppLang.t('Detail Transaksi', 'Transaction Detail'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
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
            '${formatQuantity(tx.quantity)} ${BusinessMode.unitLabel(tx.unit)} × ${formatRupiah(tx.unitPrice)}',
          ),
          _detailRow(
            AppLang.t('Total', 'Total'),
            formatRupiah(tx.totalPrice),
            boldValue: true,
          ),
          _detailRow(AppLang.t('Waktu', 'Time'), dateText),
          if ((tx.note ?? '').isNotEmpty)
            _detailRow(AppLang.t('Catatan', 'Note'), tx.note!),
          const SizedBox(height: 12),
          Row(
            children: [
              // Automatic correction rows can only be voided.
              if (tx.totalPrice >= 0 && tx.quantity >= 0) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(AppLang.t('Edit', 'Edit')),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _editTransaction(context, tx, onChanged);
                    },
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(AppLang.t('Batalkan', 'Void')),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _voidTransaction(context, tx, onChanged);
                  },
                ),
              ),
            ],
          ),
          TextButton.icon(
            icon: const Icon(Icons.receipt_long_outlined),
            label: Text(AppLang.t('Lihat / Cetak Nota', 'View / Print Receipt')),
            onPressed: () => Navigator.push(
              ctx,
              MaterialPageRoute<void>(
                  builder: (_) => ReceiptScreen(txId: tx.id!)),
            ),
          ),
          if (tx.workStatus == Transaction.statusInProgress)
            TextButton.icon(
              icon: const Icon(Icons.task_alt),
              label: Text(AppLang.t(
                  'Tandai Selesai & Kabari WA', 'Mark Done & Notify')),
              onPressed: () {
                Navigator.pop(ctx);
                markOrderDone(context, tx, onChanged);
              },
            ),
          if (tx.workStatus == Transaction.statusDone)
            TextButton.icon(
              icon: const Icon(Icons.undo),
              label: Text(AppLang.t('Kembalikan ke Proses', 'Back to In Progress')),
              onPressed: () async {
                Navigator.pop(ctx);
                await DatabaseHelper.instance
                    .setWorkStatus(tx, Transaction.statusInProgress);
                onChanged?.call();
              },
            ),
          if (tx.mode == BusinessMode.laundry &&
              tx.workStatus != Transaction.statusInProgress &&
              (customer?.phone ?? '').isNotEmpty)
            TextButton.icon(
              icon: const Icon(Icons.local_laundry_service_outlined),
              label: Text(AppLang.t('Info Cucian Selesai', 'Laundry Ready Notice')),
              onPressed: () => WaHelper.sendWhatsApp(
                phone: customer!.phone!,
                message: WaHelper.buildReminderMessage(
                  customerName: customer.name,
                  serviceType: tx.mode.name,
                  itemsSummary: tx.itemName,
                  unpaidAmount: customer.debt,
                  status: 'SELESAI',
                ),
              ),
            ),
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
                label: Text(tx.mode == BusinessMode.servis
                    ? AppLang.t('Kirim Rincian & Info Selesai', 'Send Details & Ready Notice')
                    : AppLang.t('Kirim Nota ke WhatsApp', 'Send Receipt via WA')),
                onPressed: () async {
                  var servisLines = '';
                  if (tx.mode == BusinessMode.servis) {
                    final rows = await DatabaseHelper.instance.getTransactions(
                        mode: tx.mode, customerId: customer!.id);
                    servisLines = rows
                        .where((t) =>
                            t.createdAt == tx.createdAt &&
                            t.type != TransactionType.repayment)
                        .map((t) =>
                            '- ${t.itemName}: ${formatRupiah(t.totalPrice)}'
                            '${(t.note ?? '').isEmpty ? '' : ' (${t.note})'}')
                        .join('\n');
                  }
                  if (!ctx.mounted) return;
                  await sendBill(
                    ctx,
                    phone: customer!.phone!,
                    debt: customer.debt,
                    message: (transfer, qris) => WaHelper.buildReminderMessage(
                    status: tx.mode == BusinessMode.servis ? 'SELESAI' : '',
                    customerName: customer.name,
                    serviceType: tx.mode.name,
                    itemsSummary: servisLines.isNotEmpty
                        ? servisLines
                        : '${formatQuantity(tx.quantity)} ${tx.unit} ${tx.itemName}'
                        '${tx.totalPrice > 0 ? ' (${formatRupiah(tx.totalPrice)})' : ''}',
                    unpaidAmount: customer.debt,
                    includeTransfer: transfer,
                    payByQris: qris,
                    address: customer.address ?? '',
                    note: tx.note ?? '',
                  ),
                  );
                },
              ),
            ),
        ],
      ),
      ),
    ),
  );
}

/// Marks the whole order done, then opens WhatsApp with the ready notice.
Future<void> markOrderDone(
    BuildContext context, Transaction tx, VoidCallback? onChanged) async {
  final messenger = ScaffoldMessenger.of(context);
  void message(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  try {
    final db = DatabaseHelper.instance;
    await db.setWorkStatus(tx, Transaction.statusDone);
    final receipt = await db.getReceipt(tx.id!);
    onChanged?.call();
    final customer = receipt.customer;
    if ((customer?.phone ?? '').isEmpty) {
      message(AppLang.t(
          'Ditandai selesai. Nomor WA pelanggan belum ada.',
          'Marked done. The customer has no WhatsApp number.'));
      return;
    }
    final sent = await WaHelper.sendWhatsApp(
      phone: customer!.phone!,
      message: WaHelper.buildReminderMessage(
        customerName: customer.name,
        serviceType: tx.mode.name,
        itemsSummary: receipt.rows.map((t) => t.itemName).join(', '),
        unpaidAmount: customer.debt,
        status: 'SELESAI',
        address: customer.address ?? '',
        note: tx.note ?? '',
      ),
    );
    message(sent
        ? AppLang.t('Ditandai selesai.', 'Marked done.')
        : AppLang.t('Ditandai selesai, tetapi WhatsApp gagal dibuka.',
            'Marked done, but WhatsApp could not be opened.'));
  } catch (e) {
    message(AppLang.t('Gagal mengubah status: $e', 'Failed to update: $e'));
  }
}

Future<void> _revise(BuildContext context, Transaction old,
    Transaction? updated, VoidCallback? onChanged,
    {bool allowRefund = false}) async {
  try {
    await DatabaseHelper.instance.reviseTransaction(old,
        updated: updated, allowRefund: allowRefund);
    onChanged?.call();
  } on RefundRequired catch (e) {
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(e.money > 0
            ? AppLang.t(
                'Sebagian sudah dibayar. Kembalikan ${formatRupiah(e.money)} kepada pelanggan, lalu lanjutkan.',
                'Part was already paid. Hand ${formatRupiah(e.money)} back to the customer, then continue.')
            : AppLang.t(
                '${e.containers} tabung sudah tercatat kembali. Catat koreksi dan lanjutkan?',
                '${e.containers} container(s) already returned. Record a correction and continue?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLang.t('Lanjutkan', 'Continue')),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await _revise(context, old, updated, onChanged, allowRefund: true);
    }
  } on BalanceException catch (e) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(content: Text('$e')),
    );
  }
}

Future<void> _voidTransaction(
    BuildContext context, Transaction tx, VoidCallback? onChanged) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(AppLang.t(
          'Batalkan "${tx.itemName}" (${formatRupiah(tx.totalPrice)})? Saldo pelanggan ikut dikoreksi.',
          'Void "${tx.itemName}" (${formatRupiah(tx.totalPrice)})? The customer balance is corrected.')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(AppLang.t('Tidak', 'No')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(AppLang.t('Ya, Batalkan', 'Yes, Void')),
        ),
      ],
    ),
  );
  if (ok == true && context.mounted) {
    await _revise(context, tx, null, onChanged);
  }
}

Future<void> _editTransaction(
    BuildContext context, Transaction tx, VoidCallback? onChanged) async {
  final isSale = tx.type == TransactionType.sale ||
      tx.type == TransactionType.credit;
  final isPayment = tx.type == TransactionType.repayment;
  final isLoan = tx.type == TransactionType.containerIn;
  final name = TextEditingController(text: tx.itemName);
  final qty = TextEditingController(text: formatQuantity(tx.quantity));
  final price = TextEditingController(text: '${tx.unitPrice}');
  // null means "Kasbon" (credit).
  var method = tx.type == TransactionType.credit || isLoan
      ? tx.paymentMethod
      : tx.paymentMethod ?? PaymentMethod.cash;

  final due = ValueNotifier<String?>(tx.dueAt);
  Future<void> pickDue(BuildContext ctx) async {
    final current = DateTime.tryParse(due.value ?? '') ?? DateTime.now();
    final date = await showDatePicker(
        context: ctx,
        initialDate: current,
        firstDate: DateTime(2020),
        lastDate: DateTime(DateTime.now().year + 2));
    if (date == null || !ctx.mounted) return;
    final time = await showTimePicker(
        context: ctx, initialTime: TimeOfDay.fromDateTime(current));
    if (time == null) return;
    due.value = DateTime(date.year, date.month, date.day, time.hour, time.minute)
        .toString()
        .substring(0, 19);
  }

  final updated = await showDialog<Transaction>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(AppLang.t('Edit Transaksi', 'Edit Transaction')),
      content: Column(
        children: [
          if (isSale)
            TextField(
              controller: name,
              decoration: InputDecoration(
                  labelText: AppLang.t('Nama Item', 'Item Name')),
            ),
          if (!isPayment) ...[
            const SizedBox(height: 12),
            TextField(
              controller: qty,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  InputDecoration(labelText: AppLang.t('Jumlah', 'Quantity')),
            ),
          ],
          if (isLoan && tx.mode == BusinessMode.rental)
            ValueListenableBuilder<String?>(
              valueListenable: due,
              builder: (ctx, value, _) => Column(
                children: [
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event),
                    label: Text(value == null
                        ? AppLang.t('Atur jatuh tempo', 'Set return time')
                        : '${AppLang.t('Jatuh tempo', 'Due')}: ${value.substring(0, 16)}'),
                    onPressed: () => pickDue(ctx),
                  ),
                  if (value != null)
                    TextButton(
                      onPressed: () => due.value = null,
                      child: Text(AppLang.t('Hapus jatuh tempo', 'Remove return time')),
                    ),
                ],
              ),
            ),
          if (isSale || isPayment || isLoan) ...[
            const SizedBox(height: 12),
            TextField(
              controller: price,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  helperText: isSale ? 'Min. Rp 1.000,00' : null,
                  labelText: isPayment
                      ? AppLang.t('Nominal', 'Amount')
                      : isLoan
                          ? AppLang.t('Biaya sewa per unit', 'Rental fee per unit')
                          : AppLang.t('Harga Satuan', 'Unit Price')),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<PaymentMethod?>(
              initialValue: method,
              decoration: InputDecoration(
                  labelText: AppLang.t('Pembayaran', 'Payment')),
              items: [
                if ((isSale || isLoan) && tx.customerId != null)
                  DropdownMenuItem(
                      value: null,
                      child: Text(AppLang.t('Kasbon', 'Credit'))),
                for (final m in PaymentMethod.values)
                  DropdownMenuItem(value: m, child: Text(m.value)),
              ],
              onChanged: (v) => method = v,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(AppLang.t('Batal', 'Cancel')),
        ),
        TextButton(
          onPressed: () {
            final q = isPayment
                ? 1.0
                : double.tryParse(qty.text.replaceAll(',', '.')) ?? 0;
            final p = isSale || isPayment || isLoan
                ? int.tryParse(price.text) ?? 0
                : 0;
            final n = name.text.trim();
            // Invalid input keeps the dialog open.
            if (n.isEmpty || q <= 0) return;
            if (p < 0) return;
            if (isSale && p < 1000) return;
            if ((isSale || isPayment) && p <= 0) return;
            if (!isSale && !isPayment && q != q.roundToDouble()) return;
            Navigator.pop(
              ctx,
              Transaction(
                id: tx.id,
                customerId: tx.customerId,
                mode: tx.mode,
                type: !isSale
                    ? tx.type
                    : method == null
                        ? TransactionType.credit
                        : TransactionType.sale,
                itemName: n,
                quantity: q,
                unit: tx.unit,
                unitPrice: p,
                totalPrice: (q * p).round(),
                paymentMethod: isSale || isPayment || isLoan ? method : null,
                note: tx.note,
                dueAt: due.value,
                invoiceNo: tx.invoiceNo,
                createdAt: tx.createdAt,
              ),
            );
          },
          child: Text(AppLang.t('Simpan', 'Save')),
        ),
      ],
    ),
  );
  if (updated != null && context.mounted) {
    await _revise(context, tx, updated, onChanged);
  }
}

Future<void> showChangeLogSheet(BuildContext context, BusinessMode mode) async {
  final rows = await DatabaseHelper.instance.getChangeLog(mode);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    builder: (_) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(AppLang.t('Riwayat Ubah & Batal', 'Edit & Void History'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        if (rows.isEmpty)
          Text(AppLang.t('Belum ada catatan.', 'No records yet.')),
        for (final r in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                '${r['action'] == 'void' ? AppLang.t('Dibatalkan', 'Voided') : AppLang.t('Diubah', 'Edited')} • ${r['created_at']}'),
            subtitle: Text('${r['detail']}'),
          ),
      ],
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
            if (customer.id == null) return;
            if (newName.isEmpty) {
              await showDialog<void>(
                context: ctx,
                builder: (_) => AlertDialog(
                  content: Text(AppLang.t('Nama pelanggan wajib diisi.', 'Customer name is required.')),
                ),
              );
              return;
            }
            final phone = phoneCtrl.text.trim();
            final address = addrCtrl.text.trim();
            await DatabaseHelper.instance.updateCustomerContact(
              customer.id!,
              name: newName,
              phone: phone.isEmpty ? null : phone,
              address: address.isEmpty ? null : address,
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
          'Hapus "${customer.name}"? Riwayat penjualan tetap tersimpan.'
          '${customer.debt > 0 || customer.hasLentContainers ? '\n\nPERHATIAN: sisa utang ${formatRupiah(customer.debt)} dan ${customer.gallonBalance} galon dan ${customer.containerBalance} tabung dipinjam akan hilang dari daftar tagihan.' : ''}',
          'Delete "${customer.name}"? Sales history is kept.'
          '${customer.debt > 0 || customer.hasLentContainers ? '\n\nWARNING: unpaid ${formatRupiah(customer.debt)} and ${customer.gallonBalance} gallon(s) and ${customer.containerBalance} cylinder(s) will leave the collection list.' : ''}',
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
    await DatabaseHelper.instance.deleteCustomer(customer.id!);
    onUpdated?.call();
  }
}

Future<void> showCustomerDetailSheet(
  BuildContext context, {
  required Customer customer,
  required BusinessMode mode,
  VoidCallback? onUpdated,
}) async {
  final customerTx = await DatabaseHelper.instance
      .getTransactions(mode: mode, customerId: customer.id, limit: 1000000);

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
                  color: customer.hasLentContainers ? Colors.orange.shade50 : Colors.grey.shade100,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(AppLang.t('Dipinjam', 'Lent'), style: const TextStyle(fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          mode == BusinessMode.rental
                              ? '${customer.containerBalance} unit'
                              : '${customer.gallonBalance} galon • ${customer.containerBalance} tabung',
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
                  tx.totalPrice != 0 ? formatRupiah(tx.totalPrice) : '—',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: tx.unpaidAmount > 0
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
