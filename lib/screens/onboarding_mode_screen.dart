// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/business_mode.dart';
import '../utils/app_lang.dart';
import '../utils/app_reload.dart';
import '../utils/exit_dialog.dart';
import '../utils/language_button.dart';
import 'custom_mode_screen.dart';
import 'preset_screen.dart';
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
        _ => Icons.business_center_outlined,
      };

  Future<void> _create(BuildContext context) async {
    final mode = await Navigator.push<BusinessMode>(
      context,
      MaterialPageRoute<BusinessMode>(
          builder: (_) => const CustomModeScreen()),
    );
    if (mode != null) {
      await ShopProfile.markUsed(mode.name);
      onModeSelected(mode);
    } else {
      // The form may have loaded an empty profile; put the active one back.
      final previous = activeMode;
      if (previous != null) await ShopProfile.load(previous.name);
    }
  }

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
                'Not set up • Tap to create a profile', zh: '尚未设置 • 点此建立资料', nan: '猶未設定 • 揤遮開資料'))
            : null,
        trailing: mode.isCustom
            ? IconButton(
                icon: const Icon(Icons.sell_outlined),
                tooltip: AppLang.t('Kelola Preset', 'Manage Presets', zh: '管理预设', nan: '管理預設'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => PresetScreen(mode: mode)),
                ),
              )
            : const Icon(Icons.chevron_right),
        onTap: () => _choose(context, mode),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Custom businesses always come first.
    final used = [
      ...BusinessMode.customModes,
      for (final n in ShopProfile.used)
        ...BusinessMode.builtIn.where((m) => m.name == n),
    ];
    final current = activeMode;
    final categories = [
      AppLang.t('Kuliner & Minuman', 'Food & Drinks', zh: '餐饮', nan: '食物佮飲料'),
      AppLang.t('Retail, Online & Harian', 'Retail, Online & Daily', zh: '零售、网店与日常', nan: '零售、網路佮日常'),
      AppLang.t('Jasa, Bengkel & Sewa', 'Services, Repair & Rentals', zh: '服务、维修与租赁', nan: '服務、修理佮出租'),
      AppLang.t('Pendidikan & Lembaga', 'Education & Institutions', zh: '教育与机构', nan: '教育佮機構'),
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
                child: LanguageButton(key: ValueKey(AppLang.current.value)),
              ),
              if (current != null)
                FilledButton.icon(
                  onPressed: () => onModeSelected(current),
                  icon: const Icon(Icons.arrow_back),
                  label: Text(
                    '${AppLang.t('Kembali ke Dashboard', 'Back to Dashboard', zh: '返回主页', nan: '轉去頭頁')} ${ShopProfile.name}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _create(context),
                icon: const Icon(Icons.add_business_outlined),
                label: Text(AppLang.t('+ Buat Usaha Baru / Kustom',
                    '+ Create Custom Business', zh: '+ 新建自定义行业', nan: '+ 開新的生理')),
              ),
              if (used.isNotEmpty) ...[
                _header(context,
                    AppLang.t('Usaha Aktif Saya', 'My Active Businesses', zh: '我的营业项目', nan: '我咧做的生理')),
                _grid(used),
              ],
              for (var i = 0; i < categories.length; i++) ...[
                if (BusinessMode.builtIn
                    .any((m) => m.category == i && !used.contains(m))) ...[
                  _header(context, categories[i]),
                  _grid(BusinessMode.builtIn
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
