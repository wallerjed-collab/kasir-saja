import 'package:shared_preferences/shared_preferences.dart';

/// Shop identity and payment info, stored on this phone only.
class ShopProfile {
  static String name = '';
  static String contact = '';
  static String bankName = '';
  static String accountNumber = '';
  static String accountHolder = '';
  static String qris = '';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      name = p.getString('shop_name') ?? '';
      contact = p.getString('shop_contact') ?? '';
      // The old single payment text moves into the bank field.
      bankName = p.getString('shop_bank') ?? p.getString('shop_payment') ?? '';
      accountNumber = p.getString('shop_account') ?? '';
      accountHolder = p.getString('shop_holder') ?? '';
      qris = p.getString('shop_qris') ?? '';
    } catch (_) {}
  }

  static Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('shop_name', name);
    await p.setString('shop_contact', contact);
    await p.setString('shop_bank', bankName);
    await p.setString('shop_account', accountNumber);
    await p.setString('shop_holder', accountHolder);
    await p.setString('shop_qris', qris);
  }
}
