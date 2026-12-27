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
    final buffer = StringBuffer();
    if (ShopProfile.name.isNotEmpty) {
      buffer.writeln('*${ShopProfile.name}*\n');
    }
    final school = serviceType == 'sekolah';
    if (ShopProfile.waOpen.isNotEmpty) {
      buffer.writeln(ShopProfile.waOpen.replaceAll('{nama}', customerName));
    } else if (school) {
      final grade = address.isEmpty ? '' : ' ($address)';
      buffer.writeln(AppLang.t('Yth. Bapak/Ibu Wali dari *$customerName*$grade,',
          'Dear Parent/Guardian of *$customerName*$grade,',
          zh: '尊敬的 *$customerName*$grade 家长:',
          nan: '*$customerName*$grade 的家長你好:'));
    } else {
      buffer.writeln(AppLang.t('Halo Kak *$customerName*,', 'Hello *$customerName*,',
          zh: '*$customerName* 您好:', nan: '*$customerName* 你好:'));
    }

    if (school) {
      buffer.writeln(AppLang.t(
          'Berikut rincian administrasi sekolah: $itemsSummary',
          'School fee details: $itemsSummary',
          zh: '学校费用明细:$itemsSummary',
          nan: '學校費用的詳情:$itemsSummary'));
    } else if (serviceType.toLowerCase().contains('laundry') &&
        status.toUpperCase() == 'SELESAI') {
      buffer.writeln(AppLang.t(
          'Cucian Anda (*$itemsSummary*) sudah *SELESAI* dan siap diambil/diantar.',
          'Your laundry (*$itemsSummary*) is *READY* for pickup/delivery.',
          zh: '您的衣物(*$itemsSummary*)已*洗好*,可取件或派送。',
          nan: '你的衫褲(*$itemsSummary*)*洗好矣*,會當來提抑是送去。'));
    } else if (serviceType == 'servis' && status == 'SELESAI') {
      buffer.writeln(AppLang.t('Unit Anda sudah *SELESAI* diservis.',
          'Your unit has been serviced and is *READY*.',
          zh: '您的物件已*维修完成*。', nan: '你的物件*修理好矣*。'));
      buffer.writeln(itemsSummary);
    } else if (serviceType == 'online_shop' && status == 'SELESAI') {
      buffer.writeln(AppLang.t(
          'Pesanan Anda (*$itemsSummary*) sudah *SIAP* dikirim/diambil.',
          'Your order (*$itemsSummary*) is *READY* to be shipped/picked up.',
          zh: '您的订单(*$itemsSummary*)已*备好*,可发货或自取。',
          nan: '你的訂單(*$itemsSummary*)*攢好矣*,會當寄抑是來提。'));
    } else if (serviceType == 'rental' && borrowedContainers > 0) {
      buffer.writeln(AppLang.t(
          'Pengingat: *$borrowedContainers unit sewaan* belum dikembalikan ($itemsSummary).',
          'Reminder: *$borrowedContainers rented unit(s)* not yet returned ($itemsSummary).',
          zh: '提醒:尚有 *$borrowedContainers 台租用物品*未归还($itemsSummary)。',
          nan: '提醒:猶有 *$borrowedContainers 台租的物件*未還($itemsSummary)。'));
    } else if (borrowedContainers > 0) {
      buffer.writeln(AppLang.t(
          'Sekadar mengingatkan untuk peminjaman *$borrowedContainers galon/tabung* ($itemsSummary).',
          'Friendly reminder: *$borrowedContainers borrowed gallon/gas container(s)* ($itemsSummary).',
          zh: '温馨提醒:您借用了 *$borrowedContainers 个水桶/煤气瓶*($itemsSummary)。',
          nan: '共你提醒:你借 *$borrowedContainers 个水桶/瓦斯矸*($itemsSummary)。'));
    } else {
      buffer.writeln(AppLang.t('Berikut info pesanan Anda (*$itemsSummary*):',
          'Here are your order details (*$itemsSummary*):',
          zh: '您的订单信息(*$itemsSummary*):',
          nan: '你的訂單資料(*$itemsSummary*):'));
    }

    if (unpaidAmount > 0) {
      final due = formatRupiah(unpaidAmount);
      buffer.writeln(AppLang.t('Sisa tagihan yang belum dibayar: *$due*.',
          'Remaining unpaid balance: *$due*.',
          zh: '未付余额:*$due*。', nan: '猶欠:*$due*。'));
    } else {
      buffer.writeln(AppLang.t(
          'Status pembayaran: *LUNAS*.', 'Payment status: *PAID*.',
          zh: '付款状态:*已付清*。', nan: '付款情形:*付清矣*。'));
    }

    buffer.write('\n${ShopProfile.waClose.isNotEmpty ? ShopProfile.waClose.replaceAll('{nama}', customerName) : AppLang.t('Terima kasih banyak!', 'Thank you!', zh: '非常感谢!', nan: '真多謝!')}');
    final online = serviceType == 'online_shop';
    if (online && address.isNotEmpty) {
      buffer.write('\n\n${AppLang.t('Alamat kirim', 'Ship to', zh: '收货地址', nan: '寄貨地址')}: $address');
    }
    if (online && note.isNotEmpty) {
      buffer.write('\n${AppLang.t('Kurir / resi', 'Courier / tracking', zh: '快递 / 单号', nan: '送貨 / 單號')}: $note');
    }
    final settled = status == 'SELESAI' && unpaidAmount <= 0;
    if ((includeTransfer || (online && !settled)) &&
        ShopProfile.accountNumber.isNotEmpty) {
      buffer.write('\n\n${AppLang.t('Transfer ke', 'Transfer to', zh: '转账至', nan: '轉數去')}: '
          '${ShopProfile.bankName} ${ShopProfile.accountNumber} '
          'a.n. ${ShopProfile.accountHolder}');
    }
    if (payByQris) {
      buffer.write('\n\n${AppLang.t('Silakan bayar dengan memindai gambar QRIS terlampir.', 'Please pay by scanning the attached QRIS.', zh: '请扫描所附 QRIS 图片付款。', nan: '請掃附的 QRIS 圖付錢。')}');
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
