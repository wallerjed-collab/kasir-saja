import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

class WaHelper {
  /// Mengubah nomor HP lokal (0812xxx) menjadi format internasional (62812xxx)
  static String formatPhone(String rawPhone) {
    String clean = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.startsWith('0')) {
      clean = '62${clean.substring(1)}';
    } else if (!clean.startsWith('62') && clean.isNotEmpty) {
      clean = '62$clean';
    }
    return clean;
  }

  /// Format angka ke Rupiah (Rp15.000)
  static String formatRupiah(num amount) {
    final formatter = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp',
      decimalDigits: 0,
    );
    return formatter.format(amount);
  }

  /// Menyusun pesan otomatis sesuai jenis layanan & status
  static String buildReminderMessage({
    required String customerName,
    required String serviceType,
    required String itemsSummary,
    required num unpaidAmount,
    int borrowedContainers = 0,
    String status = '',
  }) {
    final buffer = StringBuffer();
    buffer.writeln('Halo Kak *$customerName*,');

    if (serviceType.toLowerCase().contains('laundry') &&
        status.toUpperCase() == 'SELESAI') {
      buffer.writeln(
          'Cucian Anda (*$itemsSummary*) sudah *SELESAI* dan siap diambil/diantar.');
    } else if (borrowedContainers > 0) {
      buffer.writeln(
          'Sekadar mengingatkan untuk peminjaman *$borrowedContainers galon/tabung* ($itemsSummary).');
    } else {
      buffer.writeln('Berikut info pesanan Anda (*$itemsSummary*):');
    }

    if (unpaidAmount > 0) {
      buffer.writeln(
          'Sisa tagihan yang belum dibayar: *${formatRupiah(unpaidAmount)}*.');
    } else {
      buffer.writeln('Status pembayaran: *LUNAS*.');
    }

    buffer.write('\nTerima kasih banyak!');
    return buffer.toString();
  }

  /// Membuka WhatsApp langsung ke chat pelanggan dengan nomor & pesan terisi otomatis
  static Future<bool> sendWhatsApp({
    required String phone,
    required String message,
  }) async {
    final formattedPhone = formatPhone(phone);
    if (formattedPhone.isEmpty) return false;

    final waUri = Uri.https(
      'wa.me',
      '/$formattedPhone',
      {'text': message},
    );

    if (await canLaunchUrl(waUri)) {
      return await launchUrl(waUri, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}