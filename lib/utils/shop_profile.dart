import 'package:shared_preferences/shared_preferences.dart';

/// Shop identity and payment info, stored on this phone only.
class ShopProfile {
  static String name = '';
  static String contact = '';
  static String payment = '';
  static String qris = '';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      name = p.getString('shop_name') ?? '';
      contact = p.getString('shop_contact') ?? '';
      payment = p.getString('shop_payment') ?? '';
      qris = p.getString('shop_qris') ?? '';
    } catch (_) {}
  }

  static Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('shop_name', name);
    await p.setString('shop_contact', contact);
    await p.setString('shop_payment', payment);
    await p.setString('shop_qris', qris);
  }
}
