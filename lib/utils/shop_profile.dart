import 'package:shared_preferences/shared_preferences.dart';

/// One business profile per mode. The static fields hold the loaded mode.
class ShopProfile {
  static const _keys = ['name', 'contact', 'bank', 'account', 'holder', 'qris', 'logo', 'wa_open', 'wa_close'];

  static String mode = '';
  static String name = '';
  static String contact = '';
  static String bankName = '';
  static String accountNumber = '';
  static String accountHolder = '';
  static String qris = '';
  static String logo = '';

  /// Optional WhatsApp opening and closing; empty uses the built-in text.
  static String waOpen = '';
  static String waClose = '';

  static bool exists = false;

  /// Saved business names by mode, and modes in most-recently-used order.
  static final Map<String, String> names = {};
  static List<String> used = [];

  static Future<void> init(Iterable<String> modes) async {
    try {
      final p = await SharedPreferences.getInstance();
      names.clear();
      for (final m in modes) {
        final saved = p.getString('shop_${m}_name');
        if (saved != null) names[m] = saved;
      }
      used = p.getStringList('used_modes') ?? [];
    } catch (_) {}
  }

  /// Loads [m]. A mode without a profile is pre-filled from the old single
  /// profile, so the owner only has to confirm it.
  static Future<void> load(String m) async {
    final p = await SharedPreferences.getInstance();
    mode = m;
    exists = p.getString('shop_${m}_name') != null;
    String read(String key) =>
        p.getString(exists ? 'shop_${m}_$key' : 'shop_$key') ?? '';
    final values = [for (final k in _keys) read(k)];
    name = values[0];
    contact = values[1];
    bankName = values[2].isEmpty && !exists
        ? p.getString('shop_payment') ?? ''
        : values[2];
    accountNumber = values[3];
    accountHolder = values[4];
    qris = values[5];
    logo = values[6];
    waOpen = values[7];
    waClose = values[8];
  }

  static Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    final values = [name, contact, bankName, accountNumber, accountHolder, qris, logo, waOpen, waClose];
    for (var i = 0; i < _keys.length; i++) {
      await p.setString('shop_${mode}_${_keys[i]}', values[i]);
    }
    exists = true;
    names[mode] = name;
  }

  static Future<void> markUsed(String m) async {
    used = [m, ...used.where((u) => u != m)];
    final p = await SharedPreferences.getInstance();
    await p.setStringList('used_modes', used);
  }
}
