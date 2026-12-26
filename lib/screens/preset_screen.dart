// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/preset.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';
import '../utils/preset_names.dart';
import '../utils/local_image.dart';
import '../utils/preset_card.dart';

class PresetScreen extends StatefulWidget {
  const PresetScreen({super.key, required this.mode});

  final BusinessMode mode;

  @override
  State<PresetScreen> createState() => _PresetScreenState();
}

class _PresetScreenState extends State<PresetScreen> {
  List<Preset> _presets = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await DatabaseHelper.instance.getPresets(mode: widget.mode);
    if (mounted) setState(() => _presets = list);
  }

  Future<void> _edit([Preset? preset]) async {
    final name = TextEditingController(text: preset?.itemName ?? '');
    final price = TextEditingController(text: '${preset?.unitPrice ?? ''}');
    final qty = TextEditingController(
        text: formatQuantity(preset?.defaultQty ?? 1));
    final cost = TextEditingController(
        text: (preset?.costPrice ?? 0) > 0 ? '${preset!.costPrice}' : '');
    final initialStock = preset?.stock;
    final stock = TextEditingController(
        text: initialStock == null ? '' : formatQuantity(initialStock));
    var unit = preset?.unit ?? widget.mode.defaultUnit;
    var error = '';
    var image = preset?.imagePath;

    final result = await showDialog<Preset>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          scrollable: true,
          title: Text(preset == null
              ? AppLang.t('Tambah Preset', 'Add Preset')
              : AppLang.t('Edit Preset', 'Edit Preset')),
          content: Column(
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(
                    labelText: AppLang.t('Nama Item', 'Item Name')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: price,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                    labelText: AppLang.t('Harga Satuan', 'Unit Price'),
                    prefixText: 'Rp '),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cost,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                    labelText:
                        AppLang.t('Harga Modal (opsional)', 'Cost Price (optional)'),
                    prefixText: 'Rp '),
              ),
              if (widget.mode.supportsStock) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: stock,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                      labelText: AppLang.t('Stok saat ini', 'Stock on hand'),
                      helperText: AppLang.t('Kosongkan bila tidak dilacak',
                          'Leave empty to not track')),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: qty,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText: AppLang.t('Jumlah Awal', 'Default Quantity')),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: unit,
                decoration:
                    InputDecoration(labelText: AppLang.t('Satuan', 'Unit')),
                items: [
                  for (final u in {...widget.mode.units, unit})
                    DropdownMenuItem(
                        value: u, child: Text(BusinessMode.unitLabel(u))),
                ],
                onChanged: (v) => unit = v ?? unit,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.upload),
                      label: Text(AppLang.t('Unggah Gambar', 'Upload Picture')),
                      onPressed: () async {
                        final path = await pickLocalImage('preset', 256);
                        if (path != null && ctx.mounted) {
                          setLocal(() => image = path);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(border: Border.all()),
                    child: image == null
                        ? const Icon(Icons.image_outlined)
                        : Image.file(File(image!),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.broken_image_outlined)),
                  ),
                ],
              ),
              if (error.isNotEmpty)
                Text(error, style: const TextStyle(color: Colors.red)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(AppLang.t('Batal', 'Cancel')),
            ),
            TextButton(
              onPressed: () {
                final n = name.text.trim();
                final p = int.tryParse(price.text) ?? 0;
                final q = double.tryParse(qty.text.replaceAll(',', '.')) ?? 0;
                if (n.isEmpty || p < 1000 || q <= 0) {
                  setLocal(() => error = AppLang.t(
                      'Isi nama dan jumlah. Minimal harga satuan adalah Rp 1.000,00.',
                      'Enter a name and quantity. Minimum unit price is Rp 1.000,00.'));
                  return;
                }
                final stockText = stock.text.trim().replaceAll(',', '.');
                if (stockText.isNotEmpty &&
                    double.tryParse(stockText) == null) {
                  setLocal(() => error = AppLang.t(
                      'Stok harus berupa angka.', 'Stock must be a number.'));
                  return;
                }
                Navigator.pop(
                  ctx,
                  Preset(
                    id: preset?.id,
                    mode: widget.mode,
                    name: n,
                    itemName: n,
                    unit: unit,
                    unitPrice: p,
                    imagePath: image,
                    costPrice: int.tryParse(cost.text) ?? 0,
                    stock: widget.mode.supportsStock
                        ? double.tryParse(stockText)
                        : null,
                    defaultQty: q,
                    sortOrder: preset?.sortOrder ??
                        (_presets.isEmpty ? 1 : _presets.last.sortOrder + 1),
                  ),
                );
              },
              child: Text(AppLang.t('Simpan', 'Save')),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    final db = DatabaseHelper.instance;
    if (result.id == null) {
      await db.insertPreset(result);
    } else {
      await db.updatePreset(result);
    }
    await _load();
  }

  Future<void> _addStock(Preset preset) async {
    final input = TextEditingController(text: '1');
    final amount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
            '${AppLang.t('Stok masuk', 'Stock in')}: ${presetName(preset.itemName)}'),
        content: Column(
          children: [
            TextField(
              controller: input,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  InputDecoration(labelText: AppLang.t('Jumlah', 'Quantity')),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final n in const [1, 5, 10, 24])
                  ActionChip(
                      label: Text('+$n'),
                      onPressed: () => input.text = '$n'),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLang.t('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () {
              final n = double.tryParse(input.text.replaceAll(',', '.'));
              if (n != null && n > 0) Navigator.pop(ctx, n);
            },
            child: Text(AppLang.t('Tambah', 'Add')),
          ),
        ],
      ),
    );
    if (amount == null) return;
    await DatabaseHelper.instance.addStock(preset.id!, amount);
    await _load();
  }

  Future<void> _delete(Preset preset) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(AppLang.t('Hapus preset "${preset.itemName}"?',
            'Delete preset "${preset.itemName}"?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLang.t('Hapus', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await DatabaseHelper.instance.deletePreset(preset.id!);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppLang.t('Kelola Preset', 'Manage Presets'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(AppLang.t('Preset', 'Preset')),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          for (final p in _presets)
            ListTile(
              leading: PresetThumb(path: p.imagePath),
              title: Text(presetName(p.itemName)),
              subtitle: Text(
                  '${formatRupiah(p.unitPrice)} / ${BusinessMode.unitLabel(p.unit)} • ${formatQuantity(p.defaultQty)}'
                  '${widget.mode.supportsStock && p.stock != null ? '\n${AppLang.t('Stok', 'Stock')}: ${formatQuantity(p.stock!)}' : ''}'),
              onTap: () => _edit(p),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.mode.supportsStock)
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      tooltip: AppLang.t('Tambah stok', 'Add stock'),
                      onPressed: () => _addStock(p),
                    ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: AppLang.t('Hapus', 'Delete'),
                    onPressed: () => _delete(p),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
