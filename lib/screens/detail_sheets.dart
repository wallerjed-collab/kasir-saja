// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/responsive.dart';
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
                  AppLang.t('Detail Transaksi', 'Transaction Detail', zh: '交易详情', nan: '交易詳情'),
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
          _detailRow(AppLang.t('Item', 'Item', zh: '商品', nan: '貨'), tx.itemName),
          _detailRow(
            AppLang.t('Pelanggan', 'Customer', zh: '顾客', nan: '人客'),
            customer?.name ?? AppLang.t('Umum', 'Walk-in', zh: '散客', nan: '過路客'),
          ),
          if ((customer?.phone ?? '').isNotEmpty)
            _detailRow('WhatsApp', customer!.phone!),
          _detailRow(
            AppLang.t('Jumlah', 'Quantity', zh: '数量', nan: '數量'),
            '${formatQuantity(tx.quantity)} ${BusinessMode.unitLabel(tx.unit)} × ${formatRupiah(tx.unitPrice)}',
          ),
          _detailRow(
            AppLang.t('Total', 'Total', zh: '合计', nan: '總計'),
            formatRupiah(tx.totalPrice),
            boldValue: true,
          ),
          _detailRow(AppLang.t('Waktu', 'Time', zh: '时间', nan: '時間'), dateText),
          if ((tx.note ?? '').isNotEmpty)
            _detailRow(AppLang.t('Catatan', 'Note', zh: '备注', nan: '備註'), tx.note!),
          const SizedBox(height: 12),
          Row(
            children: [
              // Automatic correction rows can only be voided.
              if (tx.totalPrice >= 0 && tx.quantity >= 0) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(AppLang.t('Edit', 'Edit', zh: '编辑', nan: '改')),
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
                  label: Text(AppLang.t('Batalkan', 'Void', zh: '作废', nan: '取消這筆')),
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
            label: Text(AppLang.t('Lihat / Cetak Nota', 'View / Print Receipt', zh: '查看 / 打印小票', nan: '看 / 印單')),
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
                  'Tandai Selesai & Kabari WA', 'Mark Done & Notify', zh: '标记完成并通知', nan: '記做好矣並通知')),
              onPressed: () {
                Navigator.pop(ctx);
                markOrderDone(context, tx, onChanged);
              },
            ),
          if (tx.workStatus == Transaction.statusDone)
            TextButton.icon(
              icon: const Icon(Icons.undo),
              label: Text(AppLang.t('Kembalikan ke Proses', 'Back to In Progress', zh: '改回处理中', nan: '改轉做當咧做')),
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
              label: Text(AppLang.t('Info Cucian Selesai', 'Laundry Ready Notice', zh: '洗衣完成通知', nan: '衫洗好通知')),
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
                    ? AppLang.t('Kirim Rincian & Info Selesai', 'Send Details & Ready Notice', zh: '发送明细与完成通知', nan: '寄詳情佮做好通知')
                    : AppLang.t('Kirim Nota ke WhatsApp', 'Send Receipt via WA', zh: '用 WhatsApp 发送小票', nan: '用 WhatsApp 寄單')),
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
          'Marked done. The customer has no WhatsApp number.', zh: '已标记完成;顾客没有 WhatsApp 号码。', nan: '記做好矣;人客無 WhatsApp 號碼。'));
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
        ? AppLang.t('Ditandai selesai.', 'Marked done.', zh: '已标记完成。', nan: '記做好矣。')
        : AppLang.t('Ditandai selesai, tetapi WhatsApp gagal dibuka.',
            'Marked done, but WhatsApp could not be opened.', zh: '已标记完成,但无法打开 WhatsApp。', nan: '記做好矣,毋過 WhatsApp 開袂起來。'));
  } catch (e) {
    message(AppLang.t('Gagal mengubah status: $e', 'Failed to update: $e', zh: '更新失败:$e', nan: '更新失敗:$e'));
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
      builder: (ctx) => AlertDialog(scrollable: true, 
        content: Text(e.money > 0
            ? AppLang.t(
                'Sebagian sudah dibayar. Kembalikan ${formatRupiah(e.money)} kepada pelanggan, lalu lanjutkan.',
                'Part was already paid. Hand ${formatRupiah(e.money)} back to the customer, then continue.', zh: '部分款项已付。请退还 ${formatRupiah(e.money)} 给顾客后继续。', nan: '有一部分付過矣。請退 ${formatRupiah(e.money)} 予人客才繼續。')
            : AppLang.t(
                '${e.containers} tabung sudah tercatat kembali. Catat koreksi dan lanjutkan?',
                '${e.containers} container(s) already returned. Record a correction and continue?', zh: '已有 ${e.containers} 个瓶记录归还。记录更正并继续?', nan: '已經有 ${e.containers} 矸記還矣。欲記改正並繼續?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLang.t('Lanjutkan', 'Continue', zh: '继续', nan: '繼續')),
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
      builder: (_) => AlertDialog(scrollable: true, content: Text('$e')),
    );
  }
}

Future<void> _voidTransaction(
    BuildContext context, Transaction tx, VoidCallback? onChanged) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(scrollable: true, 
      content: Text(AppLang.t(
          'Batalkan "${tx.itemName}" (${formatRupiah(tx.totalPrice)})? Saldo pelanggan ikut dikoreksi.',
          'Void "${tx.itemName}" (${formatRupiah(tx.totalPrice)})? The customer balance is corrected.', zh: '作废“${tx.itemName}”(${formatRupiah(tx.totalPrice)})?顾客余额会同步更正。', nan: '欲取消「${tx.itemName}」(${formatRupiah(tx.totalPrice)})?人客的數目會做伙改。')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(AppLang.t('Tidak', 'No', zh: '否', nan: '毋')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(AppLang.t('Ya, Batalkan', 'Yes, Void', zh: '是,作废', nan: '是,取消')),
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
  final cost = TextEditingController(text: '${tx.costPrice ?? ''}');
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
      title: Text(AppLang.t('Edit Transaksi', 'Edit Transaction', zh: '编辑交易', nan: '改交易')),
      content: Column(
        children: [
          if (isSale)
            TextField(
              controller: name,
              decoration: InputDecoration(
                  labelText: AppLang.t('Nama Item', 'Item Name', zh: '商品名称', nan: '貨名')),
            ),
          if (!isPayment) ...[
            const SizedBox(height: 12),
            TextField(
              controller: qty,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  InputDecoration(labelText: AppLang.t('Jumlah', 'Quantity', zh: '数量', nan: '數量')),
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
                        ? AppLang.t('Atur jatuh tempo', 'Set return time', zh: '设置归还时间', nan: '設還的時間')
                        : '${AppLang.t('Jatuh tempo', 'Due', zh: '到期', nan: '期限')}: ${value.substring(0, 16)}'),
                    onPressed: () => pickDue(ctx),
                  ),
                  if (value != null)
                    TextButton(
                      onPressed: () => due.value = null,
                      child: Text(AppLang.t('Hapus jatuh tempo', 'Remove return time', zh: '移除归还时间', nan: '提掉還的時間')),
                    ),
                ],
              ),
            ),
          if (isSale || isPayment || isLoan) ...[
            const SizedBox(height: 12),
            TextField(
              controller: price,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                  helperText: isSale ? 'Min. Rp 1.000,00' : null,
                  labelText: isPayment
                      ? AppLang.t('Nominal', 'Amount', zh: '金额', nan: '金額')
                      : isLoan
                          ? AppLang.t('Biaya sewa per unit', 'Rental fee per unit', zh: '每件租金', nan: '每項租金')
                          : AppLang.t('Harga Satuan', 'Unit Price', zh: '单价', nan: '單價')),
            ),
            if (isSale) ...[
              const SizedBox(height: 12),
              TextField(
                controller: cost,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                    labelText: AppLang.t(
                        'Harga Modal (opsional)', 'Cost Price (optional)', zh: '成本价(可选)', nan: '本錢價(會使毋填)')),
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<PaymentMethod?>(
              initialValue: method,
              decoration: InputDecoration(
                  labelText: AppLang.t('Pembayaran', 'Payment', zh: '付款', nan: '付款')),
              items: [
                if ((isSale || isLoan) && tx.customerId != null)
                  DropdownMenuItem(
                      value: null,
                      child: Text(AppLang.t('Kasbon', 'Credit', zh: '赊账', nan: '賒數'))),
                for (final m in PaymentMethod.values)
                  DropdownMenuItem(value: m, child: Text(m.label)),
              ],
              onChanged: (v) => method = v,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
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
                costPrice: isSale ? int.tryParse(cost.text) : tx.costPrice,
                // A renamed line no longer refers to the stocked item.
                presetId: n == tx.itemName ? tx.presetId : null,
              ),
            );
          },
          child: Text(AppLang.t('Simpan', 'Save', zh: '保存', nan: '儉起來')),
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
        Text(AppLang.t('Riwayat Ubah & Batal', 'Edit & Void History', zh: '修改与作废记录', nan: '改佮取消的記錄'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        if (rows.isEmpty)
          Text(AppLang.t('Belum ada catatan.', 'No records yet.', zh: '暂无记录。', nan: '猶無記錄。')),
        for (final r in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                '${r['action'] == 'void' ? AppLang.t('Dibatalkan', 'Voided', zh: '已作废', nan: '取消矣') : AppLang.t('Diubah', 'Edited', zh: '已修改', nan: '改過矣')} • ${r['created_at']}'),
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
    builder: (ctx) => FormDialog(
 title: Text(AppLang.t('Edit Pelanggan', 'Edit Customer', zh: '编辑顾客', nan: '改人客資料')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameCtrl,
            decoration: InputDecoration(
              labelText: AppLang.t('Nama Pelanggan *', 'Customer Name *', zh: '顾客姓名 *', nan: '人客的名 *'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: AppLang.t('No. WhatsApp', 'WhatsApp Number', zh: 'WhatsApp 号码', nan: 'WhatsApp 號碼'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: addrCtrl,
            decoration: InputDecoration(
              labelText: AppLang.t('Alamat / Blok', 'Address / Note', zh: '地址 / 备注', nan: '地址 / 備註'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
        ),
        FilledButton(
          onPressed: () async {
            final newName = nameCtrl.text.trim();
            if (customer.id == null) return;
            if (newName.isEmpty) {
              await showDialog<void>(
                context: ctx,
                builder: (_) => AlertDialog(scrollable: true, 
                  content: Text(AppLang.t('Nama pelanggan wajib diisi.', 'Customer name is required.', zh: '请填写顾客姓名。', nan: '請填人客的名。')),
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
          child: Text(AppLang.t('Simpan', 'Save', zh: '保存', nan: '儉起來')),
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
  // Deleting would drop money or containers still owed from the books.
  final current = await DatabaseHelper.instance.getCustomer(customer.id!);
  if (current == null || !context.mounted) return;
  if (current.debt > 0 || current.hasLentContainers) {
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(scrollable: true, 
        content: Text(AppLang.t(
            'Pelanggan ini belum bisa dihapus. Selesaikan dulu utang dan pinjamannya.',
            'This customer cannot be deleted yet. Settle the debt and lent items first.', zh: '暂时无法删除此顾客,请先结清欠款和借用物品。', nan: '這个人客猶袂當刣掉,請先清欠數佮借的物件。')),
      ),
    );
    return;
  }
  final confirm = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(scrollable: true, 
      title: Text(AppLang.t('Hapus Pelanggan?', 'Delete Customer?', zh: '删除顾客?', nan: '欲刣掉人客?')),
      content: Text([
        AppLang.t(
            'Hapus "${customer.name}"? Angka penjualan tetap tersimpan; namanya dilepas dari riwayat.',
            'Delete "${customer.name}"? Sales figures are kept; the name is removed from history.',
            zh: '删除“${customer.name}”?销售数据保留,姓名将从记录中移除。',
            nan: '欲刣掉「${customer.name}」?賣貨數字留咧,名會對記錄提掉。'),
      ].join('\n\n')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(AppLang.t('Hapus', 'Delete', zh: '删除', nan: '刣掉')),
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
                          : AppLang.t('Nomor WA belum diisi', 'No WhatsApp number', zh: '未填 WhatsApp 号码', nan: '猶未填 WhatsApp 號碼'),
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
                tooltip: AppLang.t('Edit Pelanggan', 'Edit Customer', zh: '编辑顾客', nan: '改人客資料'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _showEditCustomerDialog(context, customer: customer, onUpdated: onUpdated);
                },
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                tooltip: AppLang.t('Hapus Pelanggan', 'Delete Customer', zh: '删除顾客', nan: '刣掉人客'),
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
                        Text(AppLang.t('Sisa Piutang', 'Unpaid Debt', zh: '未付欠款', nan: '猶欠的數'), style: const TextStyle(fontSize: 12)),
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
                        Text(AppLang.t('Dipinjam', 'Lent', zh: '借出', nan: '借出'), style: const TextStyle(fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          mode == BusinessMode.rental
                              ? BusinessMode.amount(
                                  customer.containerBalance, 'unit')
                              : '${BusinessMode.amount(customer.gallonBalance, 'galon')} • ${BusinessMode.amount(customer.containerBalance, 'tabung')}',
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
            AppLang.t('Riwayat Jual Beli & Piutang (${customerTx.length})', 'Transaction & Debt History (${customerTx.length})', zh: '交易与欠款记录(${customerTx.length})', nan: '交易佮欠數記錄(${customerTx.length})'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (customerTx.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                AppLang.t('Belum ada riwayat transaksi.', 'No transactions yet.', zh: '暂无交易。', nan: '猶無交易。'),
                style: TextStyle(color: Colors.grey.shade700),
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
