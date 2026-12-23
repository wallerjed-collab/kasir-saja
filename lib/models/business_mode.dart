import '../utils/app_lang.dart';

/// The three home-business modes supported by Kasir saja.
///
/// The enum [name] (lowercase) is the raw value stored in the database
/// `mode` column: `galon`, `laundry`, `katering` (SPEC.md §3.1).
enum BusinessMode {
  galon,
  laundry,
  katering,
  warung,
  servis,
  pangkas,
  steam,
  rental,
  // ignore: constant_identifier_names
  online_shop;

  bool get tracksLoans => this == galon || this == rental;

  List<String> get units => switch (this) {
        galon => const ['galon', 'tabung', 'kg', 'pcs'],
        laundry => const ['kg', 'pcs', 'paket'],
        katering => const ['porsi', 'pcs', 'paket'],
        warung => const ['pcs', 'renceng', 'liter', 'ons', 'kg'],
        servis => const ['servis', 'unit', 'pcs'],
        pangkas => const ['kepala', 'paket'],
        steam => const ['unit', 'paket'],
        rental => const ['jam', 'hari', 'minggu', 'unit', 'paket'],
        online_shop => const ['pcs', 'paket', 'lusin', 'kg', 'box'],
      };

  static String unitLabel(String unit) {
    const en = {
      'galon': 'gallon', 'tabung': 'cylinder', 'porsi': 'portion',
      'renceng': 'strip', 'ons': '100 g', 'servis': 'service',
      'kepala': 'head', 'paket': 'package', 'jam': 'hour', 'hari': 'day',
      'minggu': 'week', 'kali': 'time', 'lusin': 'dozen',
    };
    return AppLang.t(unit, en[unit] ?? unit);
  }

  /// Human-readable label shown in the UI.
  String get label {
    switch (this) {
      case BusinessMode.galon:
        return 'Galon/Gas';
      case BusinessMode.laundry:
        return AppLang.t('Laundry Kiloan', 'Kilo Laundry');
      case BusinessMode.katering:
        return AppLang.t('Katering Harian', 'Daily Catering');
      case BusinessMode.warung:
        return AppLang.t('Warung Sembako', 'Grocery Stall');
      case BusinessMode.servis:
        return AppLang.t('Servis & Bengkel', 'Repair Shop');
      case BusinessMode.pangkas:
        return AppLang.t('Pangkas & Salon', 'Barber & Salon');
      case BusinessMode.steam:
        return AppLang.t('Cuci Motor & Mobil', 'Car & Bike Wash');
      case BusinessMode.rental:
        return AppLang.t('Rental & Sewa', 'Rentals');
      case BusinessMode.online_shop:
        return AppLang.t('Toko Online & Reseller', 'Online Shop & Reseller');
    }
  }

  /// Most common unit for quick transactions in this mode.
  String get defaultUnit => units.first;

  /// Parses the raw database value; throws [ArgumentError] if unknown.
  static BusinessMode fromValue(String value) {
    return BusinessMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => throw ArgumentError('Unknown business mode: $value'),
    );
  }
}