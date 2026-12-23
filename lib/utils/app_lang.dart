// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

class AppLang {
  static final ValueNotifier<String> current = ValueNotifier<String>('id');

  static bool get isEn => current.value == 'en';

  static void toggle() {
    current.value = isEn ? 'id' : 'en';
  }

  static String t(String idText, String enText) => isEn ? enText : idText;
}
