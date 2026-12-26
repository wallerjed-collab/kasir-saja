// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db/database_helper.dart';
import 'models/business_mode.dart';
import 'screens/add_transaction_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_mode_screen.dart';
import 'utils/app_lang.dart';
import 'utils/app_reload.dart';
import 'utils/shop_profile.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  Intl.defaultLocale = 'id_ID';
  try {
    await DatabaseHelper.instance.loadCustomModes();
  } catch (_) {
    // The built-in modes still work; the screens report database errors.
  }
  await ShopProfile.init(BusinessMode.values.map((m) => m.name));

  // Restore the last language and business mode (only if its profile exists).
  BusinessMode? restored;
  try {
    final prefs = await SharedPreferences.getInstance();
    final savedLang = prefs.getString('lang');
    if (AppLang.codes.contains(savedLang)) AppLang.current.value = savedLang!;
    final savedMode = prefs.getString('last_mode');
    if (savedMode != null && BusinessMode.values.any((m) => m.name == savedMode)) {
      await ShopProfile.load(savedMode);
      if (ShopProfile.exists) restored = BusinessMode.fromValue(savedMode);
    }
  } catch (_) {
    // Unreadable preferences: fall back to the mode picker.
  }

  runApp(KasirMikroApp(initialMode: restored));
}

class KasirMikroApp extends StatefulWidget {
  const KasirMikroApp({super.key, this.initialMode});

  final BusinessMode? initialMode;

  @override
  State<KasirMikroApp> createState() => _KasirMikroAppState();
}

class _KasirMikroAppState extends State<KasirMikroApp> {
  late BusinessMode? _activeMode = widget.initialMode;

  bool _choosing = false;

  @override
  void initState() {
    super.initState();
    AppLang.current.addListener(_saveLang);
    appReload.addListener(_reload);
  }

  @override
  void dispose() {
    AppLang.current.removeListener(_saveLang);
    appReload.removeListener(_reload);
    super.dispose();
  }

  /// Re-reads language, mode and profile after a restore.
  Future<void> _reload() async {
    final prefs = await SharedPreferences.getInstance();
    await DatabaseHelper.instance.loadCustomModes();
    await ShopProfile.init(BusinessMode.values.map((m) => m.name));
    final saved = prefs.getString('last_mode');
    BusinessMode? mode;
    if (saved != null && BusinessMode.values.any((m) => m.name == saved)) {
      await ShopProfile.load(saved);
      if (ShopProfile.exists) mode = BusinessMode.fromValue(saved);
    }
    final lang = prefs.getString('lang');
    if (!mounted) return;
    if (AppLang.codes.contains(lang)) AppLang.current.value = lang!;
    setState(() {
      _activeMode = mode;
      _choosing = false;
    });
  }

  Future<void> _saveLang() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('lang', AppLang.current.value);
    } catch (_) {}
  }

  Future<void> _saveMode(BusinessMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('last_mode', mode.name);
    } catch (_) {}
  }

  void _selectMode(BusinessMode mode) {
    _saveMode(mode);
    setState(() {
      _activeMode = mode;
      _choosing = false;
    });
  }
  void _switchMode() => setState(() => _choosing = true);

  Route<dynamic>? _onGenerateRoute(RouteSettings settings) {
    if (settings.name == '/add-transaction' && settings.arguments is BusinessMode) {
      return MaterialPageRoute<dynamic>(
        builder: (context) => AddTransactionScreen(mode: settings.arguments as BusinessMode),
      );
    }
    return null;
  }

  ThemeData _buildModernTheme() {
    const seed = Color(0xFF0F766E); // Modern Emerald Teal
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
      surface: const Color(0xFFF3F6F5),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF3F6F5),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF111827),
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Color(0xFF111827),
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.grey.shade200, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: seed, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          side: BorderSide(color: Colors.grey.shade300),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: seed,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: seed,
        unselectedLabelColor: Colors.grey.shade600,
        indicatorColor: seed,
        indicatorSize: TabBarIndicatorSize.label,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mode = _activeMode;
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.current,
      builder: (context, lang, _) => MaterialApp(
        title: 'Kasir Saja',
        debugShowCheckedModeBanner: false,
        locale: AppLang.materialLocale,
        supportedLocales: AppLang.materialLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: _buildModernTheme(),
        home: mode == null || _choosing
            ? OnboardingModeScreen(
                onModeSelected: _selectMode, activeMode: mode)
            : HomeScreen(
                key: ValueKey(appReload.value),
                mode: mode,
                onSwitchMode: _switchMode),
        onGenerateRoute: _onGenerateRoute,
      ),
    );
  }
}
