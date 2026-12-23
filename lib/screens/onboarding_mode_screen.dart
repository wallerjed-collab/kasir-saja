// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/business_mode.dart';
import '../utils/app_lang.dart';

/// First screen of the session: pick the business mode (SPEC.md "Mode
/// Usaha"). The choice is session-only and handed back via [onModeSelected];
/// the root widget then swaps in [HomeScreen].
class OnboardingModeScreen extends StatelessWidget {
  const OnboardingModeScreen({super.key, required this.onModeSelected});

  final ValueChanged<BusinessMode> onModeSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: AppLang.toggle,
                      icon: const Icon(Icons.language),
                      label: Text(AppLang.isEn ? 'Bahasa Indonesia' : 'English'),
                    ),
                  ),
                  Text(
                    'Kasir saja',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    AppLang.t('Pilih mode usaha Anda', 'Choose your business type'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 32),
                  for (final mode in BusinessMode.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _ModeCard(
                        mode: mode,
                        onTap: () => onModeSelected(mode),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One big tappable card per business mode.
class _ModeCard extends StatelessWidget {
  const _ModeCard({required this.mode, required this.onTap});

  final BusinessMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, description) = switch (mode) {
      BusinessMode.galon => (
          Icons.local_drink_outlined,
          AppLang.t('Jual air galon & gas, catat pinjam/kembali tabung', 'Sell water & gas, track lent/returned containers'),
        ),
      BusinessMode.laundry => (
          Icons.local_laundry_service_outlined,
          AppLang.t('Catat jasa laundry per kilogram', 'Record laundry services per kilogram'),
        ),
      BusinessMode.katering => (
          Icons.rice_bowl_outlined,
          AppLang.t('Catat penjualan katering harian per porsi', 'Record daily catering sales per portion'),
        ),
      BusinessMode.warung => (
          Icons.storefront_outlined,
          AppLang.t('Barang harian, buku kasbon, rekap penjualan', 'Daily goods, credit book, sales recap'),
        ),
      BusinessMode.servis => (
          Icons.build_outlined,
          AppLang.t('Jasa + sparepart, catatan unit, info selesai', 'Labour + parts, unit notes, ready notice'),
        ),
      BusinessMode.pangkas => (
          Icons.content_cut,
          AppLang.t('Layanan sekali ketuk dan omzet harian', 'One-tap services and daily takings'),
        ),
      BusinessMode.steam => (
          Icons.local_car_wash_outlined,
          AppLang.t('Jenis kendaraan, paket tambahan, rekap harian', 'Vehicle type, add-ons, daily count'),
        ),
      BusinessMode.rental => (
          Icons.videogame_asset_outlined,
          AppLang.t('Sewa konsol, kendaraan, tenda, atau alat', 'Rent consoles, vehicles, tents or gear'),
        ),
      BusinessMode.online_shop => (
          Icons.local_shipping_outlined,
          AppLang.t('Pesanan, pre-order, ongkir, dan resi', 'Orders, pre-orders, shipping and tracking'),
        ),
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Icon(
                  icon,
                  size: 28,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mode.label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}