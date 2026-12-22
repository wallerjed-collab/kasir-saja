import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_lang.dart';

class WaHelper {
  static String formatPhone(String rawPhone) {
    String clean = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.startsWith('0')) {
      clean = '62${clean.substring(1)}';
    } else if (!clean.startsWith('62') && clean.isNotEmpty) {
      clean = '62$clean';
    }
    return clean;
  }

  static String formatRupiah(num amount) {
    final formatter = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp',
      decimalDigits: 0,
    );
    return formatter.format(amount);
  }

  static String buildReminderMessage({
    required String customerName,
    required String serviceType,
    required String itemsSummary,
    required num unpaidAmount,
    int borrowedContainers = 0,
    String status = '',
  }) {
    final isEn = AppLang.isEn;
    final buffer = StringBuffer();
    buffer.writeln(isEn ? 'Hello *$customerName*,' : 'Halo Kak *$customerName*,');

    if (serviceType.toLowerCase().contains('laundry') &&
        status.toUpperCase() == 'SELESAI') {
      buffer.writeln(
        isEn
            ? 'Your laundry (*$itemsSummary*) is *READY* for pickup/delivery.'
            : 'Cucian Anda (*$itemsSummary*) sudah *SELESAI* dan siap diambil/diantar.',
      );
    } else if (borrowedContainers > 0) {
      buffer.writeln(
        isEn
            ? 'Friendly reminder: *$borrowedContainers borrowed gallon/gas container(s)* ($itemsSummary).'
            : 'Sekadar mengingatkan untuk peminjaman *$borrowedContainers galon/tabung* ($itemsSummary).',
      );
    } else {
      buffer.writeln(
        isEn
            ? 'Here are your order details (*$itemsSummary*):'
            : 'Berikut info pesanan Anda (*$itemsSummary*):',
      );
    }

    if (unpaidAmount > 0) {
      buffer.writeln(
        isEn
            ? 'Remaining unpaid balance: *${formatRupiah(unpaidAmount)}*.'
            : 'Sisa tagihan yang belum dibayar: *${formatRupiah(unpaidAmount)}*.',
      );
    } else {
      buffer.writeln(
        isEn ? 'Payment status: *PAID*.' : 'Status pembayaran: *LUNAS*.',
      );
    }

    buffer.write(isEn ? '\nThank you!' : '\nTerima kasih banyak!');
    return buffer.toString();
  }

  static Future<bool> sendWhatsApp({
    required String phone,
    required String message,
  }) async {
    final formattedPhone = formatPhone(phone);
    if (formattedPhone.isEmpty) return false;

    final waUri = Uri.https('wa.me', '/$formattedPhone', {'text': message});
    if (await canLaunchUrl(waUri)) {
      return await launchUrl(waUri, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}
