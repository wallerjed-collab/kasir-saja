// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/preset.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';
import '../utils/preset_names.dart';
import '../utils/local_image.dart';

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
              TextButton.icon(
                icon: const Icon(Icons.image_outlined),
                label: Text(image == null
                    ? AppLang.t('Unggah Gambar', 'Upload Picture')
                    : AppLang.t('Gambar terpilih, ganti', 'Picture set, change')),
                onPressed: () async {
                  final path = await pickLocalImage('preset', 256);
                  if (path != null && ctx.mounted) {
                    setLocal(() => image = path);
                  }
                },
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
              title: Text(presetName(p.itemName)),
              subtitle: Text(
                  '${formatRupiah(p.unitPrice)} / ${BusinessMode.unitLabel(p.unit)} • ${formatQuantity(p.defaultQty)}'),
              onTap: () => _edit(p),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _delete(p),
              ),
            ),
        ],
      ),
    );
  }
}
