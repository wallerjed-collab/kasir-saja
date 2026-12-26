import 'package:flutter/foundation.dart';

/// Bumped after a restore so the app reloads its mode, profile and screens.
final ValueNotifier<int> appReload = ValueNotifier<int>(0);
