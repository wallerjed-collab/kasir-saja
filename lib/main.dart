import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'models/business_mode.dart';
import 'screens/add_transaction_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_mode_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  Intl.defaultLocale = 'id_ID';
  runApp(const KasirMikroApp());
}

class KasirMikroApp extends StatefulWidget {
  const KasirMikroApp({super.key});

  @override
  State<KasirMikroApp> createState() => _KasirMikroAppState();
}

class _KasirMikroAppState extends State<KasirMikroApp> {
  BusinessMode? _activeMode;

  void _selectMode(BusinessMode mode) {
    setState(() => _activeMode = mode);
  }

  void _switchMode() {
    setState(() => _activeMode = null);
  }

  Route<dynamic>? _onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case '/add-transaction':
        final mode = settings.arguments;
        if (mode is BusinessMode) {
          return MaterialPageRoute<dynamic>(
            builder: (context) => AddTransactionScreen(mode: mode),
          );
        }
        return null;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = _activeMode;
    return MaterialApp(
      title: 'Kasir Mikro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
      ),
      home: mode == null
          ? OnboardingModeScreen(onModeSelected: _selectMode)
          : HomeScreen(mode: mode, onSwitchMode: _switchMode),
      onGenerateRoute: _onGenerateRoute,
    );
  }
}