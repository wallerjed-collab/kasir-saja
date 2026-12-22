import 'package:intl/intl.dart';

final NumberFormat _decimal = NumberFormat.decimalPattern('id_ID');

/// Formats a whole-IDR amount for the UI: `formatRupiah(15000)` ->
/// "Rp 15.000" (SPEC.md §2; money is always integer IDR, AGENTS.md §2.4).
String formatRupiah(int amount) => 'Rp ${_decimal.format(amount)}';

/// Formats a quantity without a trailing `.0` (`3` or `0.5`).
String formatQuantity(double value) {
  if (value == value.roundToDouble()) {
    return value.toInt().toString();
  }
  return value.toString();
}