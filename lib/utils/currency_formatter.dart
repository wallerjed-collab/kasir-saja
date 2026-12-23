import 'package:intl/intl.dart';

final NumberFormat _rupiah = NumberFormat.currency(
    locale: 'id_ID', symbol: 'Rp ', decimalDigits: 2);

/// Accounting style, e.g. "Rp 15.000,00". Stored money stays integer IDR.
String formatRupiah(int amount) => _rupiah.format(amount);

/// Formats a quantity without a trailing `.0` (`3` or `0.5`).
String formatQuantity(double value) {
  if (value == value.roundToDouble()) {
    return value.toInt().toString();
  }
  return value.toString();
}