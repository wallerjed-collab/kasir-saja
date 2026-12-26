import '../utils/app_lang.dart';

/// The three home-business modes supported by Kasir Saja.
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
  online_shop,
  // ignore: constant_identifier_names
  coffee_shop,
  sekolah;

  /// 0 food, 1 retail, 2 services and rentals, 3 education.
  int get category => switch (this) {
        katering || coffee_shop => 0,
        galon || warung || online_shop => 1,
        sekolah => 3,
        _ => 2,
      };

  bool get tracksLoans => this == galon || this == rental;

  /// Modes that sell physical goods, so stock can be counted.
  bool get supportsStock => const {warung, galon, online_shop, coffee_shop, katering}
      .contains(this);

  /// Modes whose orders are finished later (in progress / done).
  bool get tracksWorkStatus =>
      this == laundry || this == servis || this == online_shop;

  List<String> get units => switch (this) {
        galon => const ['galon', 'tabung', 'pcs'],
        laundry => const ['kg', 'pcs', 'pasang', 'paket'],
        katering => const ['porsi', 'box', 'paket', 'hari', 'minggu'],
        warung => const ['pcs', 'renceng', 'liter', 'ons', 'kg'],
        servis => const ['servis', 'unit', 'pcs', 'paket'],
        pangkas => const ['kepala', 'paket'],
        steam => const ['unit', 'paket'],
        rental => const ['bulan', 'hari', 'jam', 'minggu', 'unit'],
        online_shop => const ['pcs', 'paket', 'lusin', 'kg', 'box'],
        coffee_shop => const ['cup', 'gelas', 'porsi', 'botol', 'paket'],
        sekolah => const ['bulan', 'paket', 'stel', 'pcs', 'kali'],
      };

  static String unitLabel(String unit) {
    const en = {
      'galon': 'gallon', 'tabung': 'cylinder', 'porsi': 'portion',
      'renceng': 'strip', 'ons': '100 g', 'servis': 'service',
      'kepala': 'head', 'paket': 'package', 'jam': 'hour', 'hari': 'day',
      'minggu': 'week', 'kali': 'time', 'lusin': 'dozen', 'botol': 'bottle',
      'gelas': 'glass', 'pasang': 'pair', 'stel': 'set', 'bulan': 'month',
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
        return AppLang.t('Rumah Makan & Katering', 'Eatery & Catering');
      case BusinessMode.warung:
        return AppLang.t('Warung Sembako', 'Grocery Stall');
      case BusinessMode.servis:
        return AppLang.t('Servis & Bengkel', 'Repair Shop');
      case BusinessMode.pangkas:
        return AppLang.t('Pangkas & Salon', 'Barber & Salon');
      case BusinessMode.steam:
        return AppLang.t('Cuci Motor & Mobil', 'Car & Bike Wash');
      case BusinessMode.rental:
        return AppLang.t('Rental, Kos & Kontrakan', 'Rentals & Boarding');
      case BusinessMode.online_shop:
        return AppLang.t('Toko Online, Reseller & COD', 'Online Shop, Reseller & COD');
      case BusinessMode.coffee_shop:
        return AppLang.t('Coffee Shop & Kafe', 'Coffee Shop & Cafe');
      case BusinessMode.sekolah:
        return AppLang.t('Sekolah & Lembaga', 'School & Institution');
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