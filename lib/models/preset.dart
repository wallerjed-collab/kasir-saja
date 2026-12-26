import 'business_mode.dart';

/// A quick-tap product/price template; mirrors the `presets` table
/// (SPEC.md §3.4). Presets are the fast-path buttons on transaction
/// screens so the cashier does not retype prices.
class Preset {
  final int? id;
  final BusinessMode mode;

  /// Name shown on the quick button (e.g. "Aqua 19L Isi Ulang").
  final String name;

  /// Item name copied into `transactions.item_name` when used.
  final String itemName;

  /// Unit: `galon`, `tabung`, `kg`, `porsi`, `pcs`.
  final String unit;

  /// Price per unit in whole IDR.
  final int unitPrice;

  /// Quantity pre-filled when the button is tapped.
  final double defaultQty;

  /// `false` hides the preset (soft delete); history stays intact.
  final bool isActive;

  /// Display order on the transaction screen.
  final int sortOrder;

  final String createdAt;

  /// Optional local picture.
  final String? imagePath;

  /// Cost per unit in whole IDR; `null` when not filled in.
  final int? costPrice;

  /// Whether sales of this item reduce [stockQty].
  final bool trackStock;
  final double stockQty;

  /// The item is flagged once [stockQty] is at or below this.
  final double minStock;

  bool get isLowStock => trackStock && stockQty <= minStock;

  const Preset({
    this.id,
    required this.mode,
    required this.name,
    required this.itemName,
    required this.unit,
    required this.unitPrice,
    this.defaultQty = 1,
    this.isActive = true,
    this.sortOrder = 0,
    this.createdAt = '',
    this.imagePath,
    this.costPrice,
    this.trackStock = false,
    this.stockQty = 0,
    this.minStock = 0,
  });

  factory Preset.fromMap(Map<String, dynamic> map) {
    return Preset(
      id: map['id'] as int?,
      mode: BusinessMode.fromValue(map['mode'] as String),
      name: map['name'] as String,
      itemName: map['item_name'] as String,
      unit: map['unit'] as String,
      unitPrice: map['unit_price'] as int,
      defaultQty: (map['default_qty'] as num?)?.toDouble() ?? 1,
      isActive: ((map['is_active'] as int?) ?? 1) == 1,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      createdAt: (map['created_at'] as String?) ?? '',
      imagePath: map['image_path'] as String?,
      costPrice: map['cost_price'] as int?,
      trackStock: ((map['track_stock'] as int?) ?? 0) == 1 &&
          BusinessMode.fromValue(map['mode'] as String).supportsStock,
      stockQty: (map['stock_qty'] as num?)?.toDouble() ?? 0,
      minStock: (map['min_stock'] as num?)?.toDouble() ?? 0,
    );
  }

  /// Serializes for INSERT/UPDATE; `id`/`created_at` omitted while empty.
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'mode': mode.name,
      'name': name,
      'item_name': itemName,
      'unit': unit,
      'unit_price': unitPrice,
      'default_qty': defaultQty,
      'is_active': isActive ? 1 : 0,
      'sort_order': sortOrder,
      'image_path': imagePath,
      'cost_price': costPrice,
      'track_stock': trackStock ? 1 : 0,
      'stock_qty': stockQty,
      'min_stock': minStock,
    };
    if (id != null) map['id'] = id;
    if (createdAt.isNotEmpty) map['created_at'] = createdAt;
    return map;
  }

  Preset copyWith({
    String? name,
    String? itemName,
    String? unit,
    int? unitPrice,
    double? defaultQty,
    bool? isActive,
    int? sortOrder,
  }) {
    return Preset(
      id: id,
      mode: mode,
      name: name ?? this.name,
      itemName: itemName ?? this.itemName,
      unit: unit ?? this.unit,
      unitPrice: unitPrice ?? this.unitPrice,
      defaultQty: defaultQty ?? this.defaultQty,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt,
      imagePath: imagePath,
      costPrice: costPrice,
      trackStock: trackStock,
      stockQty: stockQty,
      minStock: minStock,
    );
  }

  @override
  String toString() =>
      'Preset(id: $id, mode: ${mode.name}, name: $name, '
      'unitPrice: $unitPrice)';
}