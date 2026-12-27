import '../utils/app_lang.dart';
import 'business_mode.dart';

/// Kinds of transactions stored in `transactions.type`.
///
/// Constant names are English (AGENTS.md §2.6); [value] is the raw
/// Indonesian string stored in the database (SPEC.md §3.3).
enum TransactionType {
  sale('penjualan'),
  credit('piutang'),
  repayment('pelunasan'),
  containerIn('setor_tabung'),
  containerOut('retur_tabung');

  const TransactionType(this.value);

  /// Raw value stored in the database.
  final String value;

  /// Bilingual label shown in the UI.
  String get label {
    switch (this) {
      case TransactionType.sale:
        return AppLang.t('Lunas', 'Paid', zh: '已付清', nan: '付清');
      case TransactionType.credit:
        return AppLang.t('Kasbon', 'Credit Sale', zh: '赊账', nan: '賒數');
      case TransactionType.repayment:
        return AppLang.t('Bayar Utang', 'Debt Payment', zh: '还款', nan: '還數');
      case TransactionType.containerIn:
        return AppLang.t('Pinjam', 'Lent', zh: '借出', nan: '借出');
      case TransactionType.containerOut:
        return AppLang.t('Kembali', 'Returned', zh: '归还', nan: '還轉來');
    }
  }

  /// Parses the raw database value; throws [ArgumentError] if unknown.
  static TransactionType fromValue(String value) {
    return TransactionType.values.firstWhere(
      (type) => type.value == value,
      orElse: () => throw ArgumentError('Unknown transaction type: $value'),
    );
  }
}

/// Payment methods stored in `transactions.payment_method`.
enum PaymentMethod {
  cash('tunai'),
  qris('qris'),
  transfer('transfer');

  const PaymentMethod(this.value);

  /// Raw value stored in the database.
  final String value;

  String get label => switch (this) {
        cash => AppLang.t('Tunai', 'Cash', zh: '现金', nan: '現金'),
        qris => 'QRIS',
        transfer => AppLang.t('Transfer', 'Transfer', zh: '转账', nan: '轉數'),
      };

  /// Parses a nullable raw database value; returns `null` for SQL NULL.
  static PaymentMethod? fromValue(String? value) {
    if (value == null) return null;
    return PaymentMethod.values.firstWhere(
      (method) => method.value == value,
      orElse: () => throw ArgumentError('Unknown payment method: $value'),
    );
  }
}

/// One sales/ledger row; mirrors the `transactions` table (SPEC.md §3.3).
///
/// Money fields ([unitPrice], [totalPrice]) are whole-IDR integers.
/// [quantity] is a double so laundry can record 0.5 kg.
class Transaction {
  final int? id;

  /// Owning customer; `null` for cash sales to walk-in buyers.
  final int? customerId;

  final BusinessMode mode;
  final TransactionType type;
  final String itemName;
  final double quantity;
  final String unit;
  final int unitPrice;
  final int totalPrice;
  final PaymentMethod? paymentMethod;
  final String? note;
  final String createdAt;

  /// Rental return deadline, stored as `yyyy-MM-dd HH:mm:ss`.
  final String? dueAt;

  /// Receipt number, `INV-YYYYMMDD-XXX`.
  final String? invoiceNo;

  /// Cash handed over by the buyer, in whole IDR; used to print the change.
  final int? cashReceived;

  /// [statusInProgress], [statusDone], or `null` when the order is not tracked.
  final String? workStatus;

  /// Cost per ONE unit at the time of sale (never a line total); stored as 0
  /// when not filled in.
  final int? costPrice;

  /// Set only when the sale reduced the stock of this preset.
  final int? presetId;

  static const String statusInProgress = 'proses';
  static const String statusDone = 'selesai';

  const Transaction({
    this.id,
    this.customerId,
    required this.mode,
    required this.type,
    required this.itemName,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.totalPrice,
    this.paymentMethod,
    this.note,
    this.dueAt,
    this.invoiceNo,
    this.cashReceived,
    this.workStatus,
    this.costPrice,
    this.presetId,
    this.createdAt = '',
  });

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id'] as int?,
      customerId: map['customer_id'] as int?,
      mode: BusinessMode.fromValue(map['mode'] as String),
      type: TransactionType.fromValue(map['type'] as String),
      itemName: map['item_name'] as String,
      quantity: (map['quantity'] as num?)?.toDouble() ?? 1,
      unit: map['unit'] as String,
      unitPrice: map['unit_price'] as int,
      totalPrice: map['total_price'] as int,
      paymentMethod: PaymentMethod.fromValue(map['payment_method'] as String?),
      note: map['note'] as String?,
      dueAt: map['due_at'] as String?,
      invoiceNo: map['invoice_no'] as String?,
      cashReceived: map['cash_received'] as int?,
      workStatus: map['work_status'] as String?,
      costPrice: map['cost_price'] as int?,
      presetId: map['preset_id'] as int?,
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }

  /// Serializes for INSERT/UPDATE. `id`/`created_at` are omitted while empty
  /// so database defaults apply.
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'customer_id': customerId,
      'mode': mode.name,
      'type': type.value,
      'item_name': itemName,
      'quantity': quantity,
      'unit': unit,
      'unit_price': unitPrice,
      'total_price': totalPrice,
      'payment_method': paymentMethod?.value,
      'note': note,
      'due_at': dueAt,
      'invoice_no': invoiceNo,
      'cost_price': costPrice ?? 0,
      'preset_id': presetId,
    };
    // Omitted while empty so editing a row never wipes what is stored.
    if (cashReceived != null) map['cash_received'] = cashReceived;
    if (workStatus != null) map['work_status'] = workStatus;
    if (id != null) map['id'] = id;
    if (createdAt.isNotEmpty) map['created_at'] = createdAt;
    return map;
  }

  /// Which balance column a lend/return row belongs to.
  String get balanceColumn =>
      unit == 'galon' ? 'gallon_balance' : 'container_balance';

  /// Amount this row adds to debt: a credit sale or an unpaid rental fee.
  int get unpaidAmount => type == TransactionType.credit ||
          (type == TransactionType.containerIn && paymentMethod == null)
      ? totalPrice
      : 0;

  /// True when this row changes a customer's debt or container balance.
  bool get affectsCustomerBalance =>
      type != TransactionType.sale && customerId != null;

  @override
  String toString() =>
      'Transaction(id: $id, type: ${type.value}, '
      'item: $itemName x$quantity $unit, total: $totalPrice)';
}