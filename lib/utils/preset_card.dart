import 'dart:io';

import 'package:flutter/material.dart';

import '../models/preset.dart';
import 'app_lang.dart';
import 'currency_formatter.dart';
import 'preset_names.dart';

/// Capsule-shaped preset row: round picture, name and unit price.
class PresetCard extends StatelessWidget {
  const PresetCard({super.key, required this.preset, required this.onTap});

  final Preset preset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.inventory_2_outlined, color: Color(0xFF15803D));
    final image = preset.imagePath;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        shape: const StadiumBorder(
            side: BorderSide(color: Color(0xFF15803D), width: 2)),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          leading: ClipOval(
            child: SizedBox.square(
              dimension: 48,
              child: image == null
                  ? icon
                  : Image.file(File(image),
                      fit: BoxFit.cover, errorBuilder: (_, __, ___) => icon),
            ),
          ),
          title: Text(presetName(preset.itemName),
              style: const TextStyle(
                  color: Colors.black, fontWeight: FontWeight.bold)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(formatRupiah(preset.unitPrice),
                  style: const TextStyle(color: Colors.black87)),
              if (preset.trackStock) StockBadge(preset: preset),
            ],
          ),
        ),
      ),
    );
  }
}

/// Remaining stock; turns into a red warning at the threshold.
class StockBadge extends StatelessWidget {
  const StockBadge({super.key, required this.preset});

  final Preset preset;

  @override
  Widget build(BuildContext context) {
    final low = preset.isLowStock;
    final left =
        '${AppLang.t('Sisa stok', 'Stock', zh: '库存', nan: '存貨')}: ${formatQuantity(preset.stockQty)}';
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: low ? Colors.red.shade700 : Colors.teal.shade50,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        low ? '${AppLang.t('Stok Menipis', 'Low Stock', zh: '库存偏低', nan: '存貨欲無矣')} • $left' : left,
        style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: low ? Colors.white : Colors.teal.shade900),
      ),
    );
  }
}

/// Small round preset picture with a fallback icon.
class PresetThumb extends StatelessWidget {
  const PresetThumb({super.key, required this.path, this.size = 40});

  final String? path;
  final double size;

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.inventory_2_outlined);
    final image = path;
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: image == null
            ? icon
            : Image.file(File(image),
                fit: BoxFit.cover, errorBuilder: (_, __, ___) => icon),
      ),
    );
  }
}
