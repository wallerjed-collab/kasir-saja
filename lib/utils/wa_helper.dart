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
    bool includeTransfer = false,
    bool payByQris = false,
    String address = '',
    String note = '',
  }) {
    final isEn = AppLang.isEn;
    final buffer = StringBuffer();
    if (ShopProfile.name.isNotEmpty) {
      buffer.writeln('*${ShopProfile.name}*\n');
    }
    final school = serviceType == 'sekolah';
    if (school) {
      final grade = address.isEmpty ? '' : ' ($address)';
      buffer.writeln(isEn
          ? 'Dear Parent/Guardian of *$customerName*$grade,'
          : 'Yth. Bapak/Ibu Wali dari *$customerName*$grade,');
    } else {
      buffer.writeln(isEn ? 'Hello *$customerName*,' : 'Halo Kak *$customerName*,');
    }

    if (school) {
      buffer.writeln(isEn
          ? 'School fee details: $itemsSummary'
          : 'Berikut rincian administrasi sekolah: $itemsSummary');
    } else if (serviceType.toLowerCase().contains('laundry') &&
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
    } else if (serviceType == 'online_shop' && status == 'SELESAI') {
      buffer.writeln(isEn
          ? 'Your order (*$itemsSummary*) is *READY* to be shipped/picked up.'
          : 'Pesanan Anda (*$itemsSummary*) sudah *SIAP* dikirim/diambil.');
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
    final online = serviceType == 'online_shop';
    if (online && address.isNotEmpty) {
      buffer.write('\n\n${isEn ? 'Ship to' : 'Alamat kirim'}: $address');
    }
    if (online && note.isNotEmpty) {
      buffer.write('\n${isEn ? 'Courier / tracking' : 'Kurir / resi'}: $note');
    }
    final settled = status == 'SELESAI' && unpaidAmount <= 0;
    if ((includeTransfer || (online && !settled)) &&
        ShopProfile.accountNumber.isNotEmpty) {
      buffer.write('\n\n${isEn ? 'Transfer to' : 'Transfer ke'}: '
          '${ShopProfile.bankName} ${ShopProfile.accountNumber} '
          'a.n. ${ShopProfile.accountHolder}');
    }
    if (payByQris) {
      buffer.write('\n\n${isEn ? 'Please pay by scanning the attached QRIS.' : 'Silakan bayar dengan memindai gambar QRIS terlampir.'}');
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
