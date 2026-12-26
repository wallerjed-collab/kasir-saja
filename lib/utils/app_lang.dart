import 'package:flutter/material.dart';

/// Four UI languages: Indonesian, English, Mandarin and Hokkien.
class AppLang {
  static final ValueNotifier<String> current = ValueNotifier<String>('id');

  static const List<String> codes = ['id', 'en', 'zh', 'nan'];

  static const Map<String, String> names = {
    'id': 'Bahasa Indonesia',
    'en': 'English',
    'zh': '简体中文',
    'nan': '閩南語 / 福建話',
  };

  /// Set only while building text for the Latin-1 PDF font.
  static String? _forced;

  static String get code => _forced ?? current.value;

  static bool get isCjk => code == 'zh' || code == 'nan';

  static String pick(String idText, String enText, String zh, String nan) =>
      switch (code) {
        'en' => enText,
        'zh' => zh,
        'nan' => nan,
        _ => idText,
      };

  static String t(String idText, String enText,
          {required String zh, required String nan}) =>
      pick(idText, enText, zh, nan);

  /// Runs [build] in Indonesian when the active language needs CJK glyphs.
  /// [build] must be synchronous.
  static T latin<T>(T Function() build) {
    if (!isCjk) return build();
    _forced = 'id';
    try {
      return build();
    } finally {
      _forced = null;
    }
  }

  /// Flutter ships no Hokkien widget texts, so Traditional Chinese is used.
  static Locale get materialLocale => switch (current.value) {
        'nan' => const Locale.fromSubtags(
            languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW'),
        final other => Locale(other),
      };

  static const List<Locale> materialLocales = [
    Locale('id'),
    Locale('en'),
    Locale('zh'),
    Locale.fromSubtags(
        languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW'),
  ];
}
