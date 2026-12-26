// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/business_mode.dart';
import '../utils/app_lang.dart';
import '../utils/app_reload.dart';
import '../utils/exit_dialog.dart';
import '../utils/shop_profile.dart';
import 'profile_screen.dart';

/// Pick a business. Used businesses come first, the rest by category.
class OnboardingModeScreen extends StatelessWidget {
  const OnboardingModeScreen({
    super.key,
    required this.onModeSelected,
    this.activeMode,
  });

  final ValueChanged<BusinessMode> onModeSelected;
  final BusinessMode? activeMode;

  Future<void> _choose(BuildContext context, BusinessMode mode) async {
    await ShopProfile.load(mode.name);
    if (!context.mounted) return;
    if (!ShopProfile.exists) {
      final generation = appReload.value;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (ctx) =>
              BusinessProfileScreen(onDone: () => Navigator.pop(ctx)),
        ),
      );
      // A restore replaced everything; the app reloads by itself.
      if (generation != appReload.value) return;
      if (!ShopProfile.exists) {
        // Cancelled: put the active business back.
        final previous = activeMode;
        if (previous != null) await ShopProfile.load(previous.name);
        return;
      }
    }
    await ShopProfile.markUsed(mode.name);
    onModeSelected(mode);
  }

  IconData _icon(BusinessMode mode) => switch (mode) {
        BusinessMode.katering => Icons.restaurant_outlined,
        BusinessMode.coffee_shop => Icons.local_cafe_outlined,
        BusinessMode.galon => Icons.water_drop_outlined,
        BusinessMode.warung => Icons.storefront_outlined,
        BusinessMode.online_shop => Icons.local_shipping_outlined,
        BusinessMode.laundry => Icons.local_laundry_service_outlined,
        BusinessMode.rental => Icons.home_work_outlined,
        BusinessMode.servis => Icons.build_outlined,
        BusinessMode.pangkas => Icons.content_cut,
        BusinessMode.steam => Icons.local_car_wash_outlined,
        BusinessMode.sekolah => Icons.school_outlined,
      };

  Widget _header(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
      );

  /// One column on phones, three or four on tablets.
  Widget _grid(Iterable<BusinessMode> modes) => LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= 900
              ? 4
              : box.maxWidth >= 560
                  ? 3
                  : 1;
          final width = (box.maxWidth - (columns - 1) * 8) / columns;
          return Wrap(
            spacing: 8,
            children: [
              for (final m in modes)
                SizedBox(width: width, child: _card(context, m)),
            ],
          );
        },
      );

  Widget _card(BuildContext context, BusinessMode mode) {
    final name = ShopProfile.names[mode.name];
    return Card(
      child: ListTile(
        leading: Icon(_icon(mode), color: Theme.of(context).colorScheme.primary),
        title: Text(name == null ? mode.label : '${mode.label} • $name'),
        subtitle: name == null
            ? Text(AppLang.t('Belum diatur • Ketuk untuk buat profil',
                'Not set up • Tap to create a profile'))
            : null,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _choose(context, mode),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final used = [
      for (final n in ShopProfile.used)
        ...BusinessMode.values.where((m) => m.name == n),
    ];
    final current = activeMode;
    final categories = [
      AppLang.t('Kuliner & Minuman', 'Food & Drinks'),
      AppLang.t('Retail, Online & Harian', 'Retail, Online & Daily'),
      AppLang.t('Jasa, Bengkel & Sewa', 'Services, Repair & Rentals'),
      AppLang.t('Pendidikan & Lembaga', 'Education & Institutions'),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) confirmExit(context);
      },
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: AppLang.toggle,
                  icon: const Icon(Icons.language),
                  label: Text(AppLang.isEn ? 'Bahasa Indonesia' : 'English'),
                ),
              ),
              if (current != null)
                FilledButton.icon(
                  onPressed: () => onModeSelected(current),
                  icon: const Icon(Icons.arrow_back),
                  label: Text(
                    '${AppLang.t('Kembali ke Dashboard', 'Back to Dashboard')} ${ShopProfile.name}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (used.isNotEmpty) ...[
                _header(context,
                    AppLang.t('Usaha Aktif Saya', 'My Active Businesses')),
                _grid(used),
              ],
              for (var i = 0; i < categories.length; i++) ...[
                if (BusinessMode.values
                    .any((m) => m.category == i && !used.contains(m))) ...[
                  _header(context, categories[i]),
                  _grid(BusinessMode.values
                      .where((m) => m.category == i && !used.contains(m))),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
