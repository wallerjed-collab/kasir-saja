/// Offline EMVCo (QRIS) helpers. Pure Dart.
class QrisHelper {
  /// Top-level tag/value pairs, or null if the text is malformed.
  static List<(String, String)>? _parse(String s) {
    final out = <(String, String)>[];
    var i = 0;
    while (i < s.length) {
      if (i + 4 > s.length) return null;
      final len = int.tryParse(s.substring(i + 2, i + 4));
      if (len == null || len < 0 || i + 4 + len > s.length) return null;
      out.add((s.substring(i, i + 2), s.substring(i + 4, i + 4 + len)));
      i += 4 + len;
    }
    return out;
  }

  /// CRC-16/CCITT-FALSE as four uppercase hex digits.
  static String crc(String s) {
    var c = 0xFFFF;
    for (final unit in s.codeUnits) {
      c ^= unit << 8;
      for (var i = 0; i < 8; i++) {
        c = (c & 0x8000) != 0 ? ((c << 1) ^ 0x1021) & 0xFFFF : (c << 1) & 0xFFFF;
      }
    }
    return c.toRadixString(16).toUpperCase().padLeft(4, '0');
  }

  static bool isValid(String s) {
    if (s.length < 12 || !s.startsWith('000201')) return false;
    final tags = _parse(s);
    if (tags == null || tags.last.$1 != '63') return false;
    return crc(s.substring(0, s.length - 4)) ==
        s.substring(s.length - 4).toUpperCase();
  }

  /// Returns a one-off payload with [amount] rupiah locked in.
  static String withAmount(String payload, int amount) {
    if (!isValid(payload) || amount <= 0) {
      throw const FormatException('Invalid QRIS or amount');
    }
    String tlv(String tag, String v) =>
        '$tag${v.length.toString().padLeft(2, '0')}$v';
    final tags = _parse(payload)!
        .where((t) => t.$1 != '54' && t.$1 != '63')
        .map((t) => t.$1 == '01' ? ('01', '12') : t)
        .toList();
    // Tag 54 goes before the first higher tag, keeping EMV order.
    var at = tags.indexWhere((t) => int.parse(t.$1) > 54);
    if (at < 0) at = tags.length;
    tags.insert(at, ('54', '$amount'));
    final body = '${tags.map((t) => tlv(t.$1, t.$2)).join()}6304';
    return '$body${crc(body)}';
  }
}
