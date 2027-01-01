// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_lang.dart';

Future<void> confirmExit(BuildContext context) async {
  final exit = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(scrollable: true, 
      content: Text(AppLang.t('Ingin keluar dari aplikasi?', 'Exit app?', zh: '要退出应用吗?', nan: '欲離開 app?')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(AppLang.t('Keluar', 'Exit', zh: '退出', nan: '離開')),
        ),
      ],
    ),
  );
  if (exit == true) await SystemNavigator.pop();
}
