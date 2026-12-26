import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../db/database_helper.dart';
import '../models/transaction.dart';
import 'app_lang.dart';
import 'currency_formatter.dart';
import 'qris_helper.dart';
import 'shop_profile.dart';

/// A receipt drawn with the phone's fonts, so every language prints.
class ReceiptImage {
  ReceiptImage(this.width, this.height, this.rgba);
  final int width;
  final int height;
  final Uint8List rgba;
}

Future<ui.Image?> _loadLogo() async {
  if (ShopProfile.logo.isEmpty) return null;
  try {
    final bytes = await File(ShopProfile.logo).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetHeight: 110);
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
}

/// Lays the receipt out top to bottom; with `canvas == null` only measures.
double _layout(Canvas? canvas, Receipt r, double width, ui.Image? logo) {
  final base = width >= 500 ? 26.0 : 22.0;
  var y = 8.0;

  TextPainter painter(String text, double size, bool bold, TextAlign align,
          double maxWidth) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: Colors.black,
            fontSize: size,
            height: 1.25,
            fontWeight: bold ? FontWeight.bold : FontWeight.w500,
          ),
        ),
        textAlign: align,
        textDirection: TextDirection.ltr,
      )..layout(minWidth: maxWidth, maxWidth: maxWidth);

  void text(String value,
      {double? size, bool bold = false, TextAlign align = TextAlign.left}) {
    final p = painter(value, size ?? base, bold, align, width);
    if (canvas != null) p.paint(canvas, Offset(0, y));
    y += p.height;
  }

  void center(String value, {double? size, bool bold = false}) =>
      text(value, size: size, bold: bold, align: TextAlign.center);

  void pair(String left, String right, {double? size, bool bold = false}) {
    final half = width * 0.45;
    final a = painter(left, size ?? base, bold, TextAlign.left, width - half);
    final b = painter(right, size ?? base, bold, TextAlign.right, half);
    if (canvas != null) {
      a.paint(canvas, Offset(0, y));
      b.paint(canvas, Offset(width - half, y));
    }
    y += a.height > b.height ? a.height : b.height;
  }

  void rule() {
    y += 6;
    if (canvas != null) {
      final paint = Paint()
        ..color = Colors.black
        ..strokeWidth = 2;
      for (var x = 0.0; x < width; x += 14) {
        canvas.drawLine(Offset(x, y), Offset(x + 8, y), paint);
      }
    }
    y += 8;
  }

  if (logo != null) {
    if (canvas != null) {
      canvas.drawImage(
        logo,
        Offset(((width - logo.width) / 2).floorToDouble(), y),
        Paint()
          ..colorFilter = const ColorFilter.matrix(<double>[
            0.2126, 0.7152, 0.0722, 0, 0, //
            0.2126, 0.7152, 0.0722, 0, 0,
            0.2126, 0.7152, 0.0722, 0, 0,
            0, 0, 0, 1, 0,
          ]),
      );
    }
    y += logo.height + 8;
  }
  center(ShopProfile.name, size: base * 1.35, bold: true);
  if (ShopProfile.contact.isNotEmpty) center(ShopProfile.contact);
  center(r.number);
  center(r.date);
  if (r.customer != null) center(r.customer!.name);
  rule();
  for (final t in r.rows) {
    text(t.itemName, bold: true);
    pair('${formatQuantity(t.quantity)} x ${formatRupiah(t.unitPrice)}',
        formatRupiah(t.totalPrice),
        size: base * 0.9);
  }
  rule();
  pair('TOTAL', formatRupiah(r.total), size: base * 1.15, bold: true);
  pair(AppLang.t('Pembayaran', 'Payment', zh: '付款', nan: '付款'), r.method);
  if (r.downPayment > 0) pair('DP', formatRupiah(r.downPayment));
  if (r.cashReceived != null) {
    pair(AppLang.t('Tunai', 'Cash', zh: '现金', nan: '現金'), formatRupiah(r.cashReceived!));
    pair(AppLang.t('Kembalian', 'Change', zh: '找零', nan: '找錢'), formatRupiah(r.change!));
  }
  if ((r.isCredit || r.paymentMethod == PaymentMethod.transfer) &&
      ShopProfile.accountNumber.isNotEmpty) {
    text(
        '${ShopProfile.bankName} ${ShopProfile.accountNumber}\n'
        'a.n. ${ShopProfile.accountHolder}',
        size: base * 0.9);
  }
  if (r.paymentMethod == PaymentMethod.qris &&
      ShopProfile.qris.isNotEmpty &&
      r.total > 0) {
    const side = 280.0;
    y += 12;
    if (canvas != null) {
      canvas.save();
      canvas.translate(((width - side) / 2).floorToDouble(), y);
      QrPainter(
        data: QrisHelper.withAmount(ShopProfile.qris, r.total),
        version: QrVersions.auto,
      ).paint(canvas, const Size(side, side));
      canvas.restore();
    }
    y += side + 12;
  }
  rule();
  center(AppLang.t('Terima kasih!', 'Thank you!', zh: '谢谢惠顾!', nan: '多謝!'), bold: true);
  return y + 8;
}

/// [width] is the printable width in dots: 384 (58 mm) or 576 (80 mm).
Future<ReceiptImage> renderReceipt(Receipt r, int width) async {
  final logo = await _loadLogo();
  final height = _layout(null, r, width.toDouble(), logo).ceil();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = Colors.white);
  _layout(canvas, r, width.toDouble(), logo);
  final image = await recorder.endRecording().toImage(width, height);
  final bytes = await image.toByteData();
  return ReceiptImage(width, height, bytes!.buffer.asUint8List());
}

/// ESC/POS raster commands. Ordered dithering keeps the logo's grey tones;
/// near-black and near-white pixels are unaffected, so text stays sharp.
List<int> escPosRaster(ReceiptImage image) {
  const bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
  final bytesPerRow = image.width ~/ 8;
  final out = <int>[0x1B, 0x40]; // reset
  // Bands keep cheap printers from overflowing their buffer.
  const band = 128;
  for (var top = 0; top < image.height; top += band) {
    final rows = image.height - top < band ? image.height - top : band;
    out.addAll([
      0x1D, 0x76, 0x30, 0x00, //
      bytesPerRow & 0xFF, bytesPerRow >> 8, rows & 0xFF, rows >> 8,
    ]);
    for (var y = top; y < top + rows; y++) {
      for (var x = 0; x < bytesPerRow; x++) {
        var byte = 0;
        for (var bit = 0; bit < 8; bit++) {
          final px = x * 8 + bit;
          final i = (y * image.width + px) * 4;
          final grey = 0.2126 * image.rgba[i] +
              0.7152 * image.rgba[i + 1] +
              0.0722 * image.rgba[i + 2];
          final threshold = bayer[(y % 4) * 4 + px % 4] * 12 + 38;
          if (grey < threshold) byte |= 0x80 >> bit;
        }
        out.add(byte);
      }
    }
  }
  out.addAll([0x1B, 0x64, 0x04]); // feed 4 lines
  return out;
}
