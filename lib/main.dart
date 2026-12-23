// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'models/business_mode.dart';
import 'screens/add_transaction_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_mode_screen.dart';
import 'utils/app_lang.dart';
import 'utils/shop_profile.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  Intl.defaultLocale = 'id_ID';
  await ShopProfile.init(BusinessMode.values.map((m) => m.name));
  runApp(const KasirMikroApp());
}

class KasirMikroApp extends StatefulWidget {
  const KasirMikroApp({super.key});

  @override
  State<KasirMikroApp> createState() => _KasirMikroAppState();
}

class _KasirMikroAppState extends State<KasirMikroApp> {
  BusinessMode? _activeMode;

  bool _choosing = false;

  void _selectMode(BusinessMode mode) => setState(() {
        _activeMode = mode;
        _choosing = false;
      });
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
        locale: Locale(lang),
        supportedLocales: const [Locale('id'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: _buildModernTheme(),
        home: mode == null || _choosing
            ? OnboardingModeScreen(
                onModeSelected: _selectMode, activeMode: mode)
            : HomeScreen(mode: mode, onSwitchMode: _switchMode),
        onGenerateRoute: _onGenerateRoute,
      ),
    );
  }
}
