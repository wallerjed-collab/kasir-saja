// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_lang.dart';

Future<void> confirmExit(BuildContext context) async {
  final exit = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(AppLang.t('Ingin keluar dari aplikasi?', 'Exit app?')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(AppLang.t('Batal', 'Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(AppLang.t('Keluar', 'Exit')),
        ),
      ],
    ),
  );
  if (exit == true) await SystemNavigator.pop();
}
