import 'package:url_launcher/url_launcher.dart';

import 'app_lang.dart';
import 'shop_profile.dart';
import 'currency_formatter.dart' as money;

class WaHelper {
  static String formatPhone(String rawPhone) {
    String clean = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.startsWith('0')) {
      clean = '62${clean.substring(1)}';
    } else if (!clean.startsWith('62') && clean.isNotEmpty) {
      clean = '62$clean';
    }
    if (clean.startsWith('620')) clean = '62${clean.substring(3)}';
    return clean;
  }

  static String formatRupiah(num amount) => money.formatRupiah(amount.round());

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
    if (ShopProfile.name.isNotEmpty) {
      buffer.writeln('*${ShopProfile.name}*\n');
    }
    buffer.writeln(isEn ? 'Hello *$customerName*,' : 'Halo Kak *$customerName*,');

    if (serviceType.toLowerCase().contains('laundry') &&
        status.toUpperCase() == 'SELESAI') {
      buffer.writeln(
        isEn
            ? 'Your laundry (*$itemsSummary*) is *READY* for pickup/delivery.'
            : 'Cucian Anda (*$itemsSummary*) sudah *SELESAI* dan siap diambil/diantar.',
      );
    } else if (serviceType == 'servis' && status == 'SELESAI') {
      buffer.writeln(isEn
          ? 'Your unit has been serviced and is *READY*.'
          : 'Unit Anda sudah *SELESAI* diservis.');
      buffer.writeln(itemsSummary);
    } else if (serviceType == 'rental' && borrowedContainers > 0) {
      buffer.writeln(isEn
          ? 'Reminder: *$borrowedContainers rented unit(s)* not yet returned ($itemsSummary).'
          : 'Pengingat: *$borrowedContainers unit sewaan* belum dikembalikan ($itemsSummary).');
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
    if (unpaidAmount > 0 && ShopProfile.payment.isNotEmpty) {
      buffer.write(
          '\n\n${isEn ? 'Payment to' : 'Pembayaran ke'}: ${ShopProfile.payment}');
    }
    if (ShopProfile.contact.isNotEmpty) {
      buffer.write('\n\n_${ShopProfile.contact}_');
    }
    return buffer.toString();
  }

  static Future<bool> sendWhatsApp({
    required String phone,
    required String message,
  }) async {
    final formattedPhone = formatPhone(phone);
    if (formattedPhone.isEmpty) return false;

    final waUri = Uri.https('wa.me', '/$formattedPhone', {'text': message});
    // No canLaunchUrl: on Android 11+ it returns false without <queries>.
    try {
      return await launchUrl(waUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
