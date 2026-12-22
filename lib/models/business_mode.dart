import '../utils/app_lang.dart';

/// The three home-business modes supported by Kasir saja.
///
/// The enum [name] (lowercase) is the raw value stored in the database
/// `mode` column: `galon`, `laundry`, `katering` (SPEC.md §3.1).
enum BusinessMode {
  galon,
  laundry,
  katering;

  /// Human-readable label shown in the UI.
  String get label {
    switch (this) {
      case BusinessMode.galon:
        return 'Galon/Gas';
      case BusinessMode.laundry:
        return AppLang.t('Laundry Kiloan', 'Kilo Laundry');
      case BusinessMode.katering:
        return AppLang.t('Katering Harian', 'Daily Catering');
    }
  }

  /// Most common unit for quick transactions in this mode.
  String get defaultUnit {
    switch (this) {
      case BusinessMode.galon:
        return 'galon';
      case BusinessMode.laundry:
        return 'kg';
      case BusinessMode.katering:
        return 'porsi';
    }
  }

  /// Parses the raw database value; throws [ArgumentError] if unknown.
  static BusinessMode fromValue(String value) {
    return BusinessMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => throw ArgumentError('Unknown business mode: $value'),
    );
  }
}