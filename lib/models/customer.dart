import 'business_mode.dart';

/// A customer of Kasir saja; mirrors the `customers` table (SPEC.md §3.2).
///
/// Money fields ([debt]) are whole-IDR integers, never doubles
/// (AGENTS.md §2.4).
class Customer {
  final int? id;
  final String name;
  final String? phone;
  final String? address;
  final BusinessMode mode;

  /// Galon/tabung currently lent out to this customer (galon/gas mode).
  final int containerBalance; // tabung
  final int gallonBalance;

  /// Outstanding debt in whole IDR; grows on `piutang`, shrinks on `pelunasan`.
  final int debt;

  final String? note;

  /// Local-time timestamps managed by the database
  /// (`datetime('now', 'localtime')`); empty for brand-new rows.
  final String createdAt;
  final String updatedAt;

  const Customer({
    this.id,
    required this.name,
    this.phone,
    this.address,
    required this.mode,
    this.containerBalance = 0,
    this.gallonBalance = 0,
    this.debt = 0,
    this.note,
    this.createdAt = '',
    this.updatedAt = '',
  });

  factory Customer.fromMap(Map<String, dynamic> map) {
    return Customer(
      id: map['id'] as int?,
      name: map['name'] as String,
      phone: map['phone'] as String?,
      address: map['address'] as String?,
      mode: BusinessMode.fromValue(map['mode'] as String),
      containerBalance: (map['container_balance'] as int?) ?? 0,
      debt: (map['debt'] as int?) ?? 0,
      gallonBalance: (map['gallon_balance'] as int?) ?? 0,
      note: map['note'] as String?,
      createdAt: (map['created_at'] as String?) ?? '',
      updatedAt: (map['updated_at'] as String?) ?? '',
    );
  }

  /// Serializes for INSERT/UPDATE. `id` and timestamps are omitted while
  /// empty so database defaults (autoincrement, `datetime('now')`) apply.
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'name': name,
      'phone': phone,
      'address': address,
      'mode': mode.name,
      'container_balance': containerBalance,
      'gallon_balance': gallonBalance,
      'debt': debt,
      'note': note,
    };
    if (id != null) map['id'] = id;
    if (createdAt.isNotEmpty) map['created_at'] = createdAt;
    if (updatedAt.isNotEmpty) map['updated_at'] = updatedAt;
    return map;
  }

  Customer copyWith({
    String? name,
    String? phone,
    String? address,
    BusinessMode? mode,
    int? containerBalance,
    int? debt,
    String? note,
  }) {
    return Customer(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      mode: mode ?? this.mode,
      containerBalance: containerBalance ?? this.containerBalance,
      gallonBalance: gallonBalance,
      debt: debt ?? this.debt,
      note: note ?? this.note,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// True when this customer still owes money.
  bool get hasDebt => debt > 0;

  /// True when this customer still holds lent containers.
  bool get hasLentContainers => containerBalance + gallonBalance > 0;

  @override
  String toString() =>
      'Customer(id: $id, name: $name, mode: ${mode.name}, '
      'debt: $debt, containers: $containerBalance)';
}