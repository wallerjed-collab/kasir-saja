import 'package:flutter/material.dart';

import 'app_lang.dart';

/// Globe button that switches between the four languages.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.language),
      tooltip: AppLang.t('Bahasa', 'Language', zh: '语言', nan: '話語'),
      initialValue: AppLang.current.value,
      onSelected: (code) => AppLang.current.value = code,
      itemBuilder: (_) => [
        for (final code in AppLang.codes)
          PopupMenuItem<String>(value: code, child: Text(AppLang.names[code]!)),
      ],
    );
  }
}
