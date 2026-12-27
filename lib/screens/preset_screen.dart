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
    final cost = TextEditingController(text: '${preset?.costPrice ?? ''}');
    final stock =
        TextEditingController(text: formatQuantity(preset?.stockQty ?? 0));
    final minimum =
        TextEditingController(text: formatQuantity(preset?.minStock ?? 0));
    var track = preset?.trackStock ?? false;
    var unit = preset?.unit ?? widget.mode.defaultUnit;
    var error = '';
    var image = preset?.imagePath;

    final result = await showDialog<Preset>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          scrollable: true,
          title: Text(preset == null
              ? AppLang.t('Tambah Preset', 'Add Preset', zh: '添加预设', nan: '加預設')
              : AppLang.t('Edit Preset', 'Edit Preset', zh: '编辑预设', nan: '改預設')),
          content: Column(
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(
                    labelText: AppLang.t('Nama Item', 'Item Name', zh: '商品名称', nan: '貨名')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: price,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                    labelText: AppLang.t('Harga Satuan', 'Unit Price', zh: '单价', nan: '單價'),
                    prefixText: 'Rp '),
              ),
              if (widget.mode.supportsStock) SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppLang.t('Lacak stok', 'Track stock', zh: '跟踪库存', nan: '追蹤存貨')),
                value: track,
                onChanged: (v) => setLocal(() => track = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cost,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                    labelText: AppLang.t(
                        'Harga Modal (opsional)', 'Cost Price (optional)', zh: '成本价(可选)', nan: '本錢價(會使毋填)'),
                    helperText: AppLang.t('Modal per 1 satuan, bukan total stok',
                        'Cost of 1 unit, not the whole stock', zh: '单件成本,非库存总额', nan: '一个單位的本錢,毋是全部存貨'),
                    helperMaxLines: 2,
                    prefixText: 'Rp '),
              ),
              if (track) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: stock,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                      labelText: AppLang.t('Jumlah Stok', 'Stock Quantity', zh: '库存数量', nan: '存貨數量')),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: minimum,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                      labelText: AppLang.t('Batas Pengingat Stok',
                          'Low Stock Threshold', zh: '库存提醒值', nan: '存貨提醒數')),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: qty,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText: AppLang.t('Jumlah Awal', 'Default Quantity', zh: '默认数量', nan: '預設數量')),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: unit,
                decoration:
                    InputDecoration(labelText: AppLang.t('Satuan', 'Unit', zh: '单位', nan: '單位')),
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
                      label: Text(AppLang.t('Unggah Gambar', 'Upload Picture', zh: '上传图片', nan: '傳圖')),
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
              child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
            ),
            TextButton(
              onPressed: () {
                final n = name.text.trim();
                final p = int.tryParse(price.text) ?? 0;
                final q = double.tryParse(qty.text.replaceAll(',', '.')) ?? 0;
                double number(TextEditingController c) =>
                    double.tryParse(c.text.replaceAll(',', '.')) ?? 0;
                if (n.isEmpty || p < 1000 || q <= 0) {
                  setLocal(() => error = AppLang.t(
                      'Isi nama dan jumlah. Minimal harga satuan adalah Rp 1.000,00.',
                      'Enter a name and quantity. Minimum unit price is Rp 1.000,00.', zh: '请填名称和数量。单价最低 Rp 1.000,00。', nan: '請填名佮數量。單價上少 Rp 1.000,00。'));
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
                    costPrice: int.tryParse(cost.text),
                    trackStock: track,
                    stockQty: number(stock),
                    minStock: number(minimum),
                    sortOrder: preset?.sortOrder ??
                        (_presets.isEmpty ? 1 : _presets.last.sortOrder + 1),
                  ),
                );
              },
              child: Text(AppLang.t('Simpan', 'Save', zh: '保存', nan: '儉起來')),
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

  Future<void> _restock(Preset preset) async {
    final amount = TextEditingController();
    final added = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Restock • ${presetName(preset.itemName)}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final n in const [1, 5, 10])
                  ActionChip(
                    label: Text('+$n'),
                    onPressed: () => Navigator.pop(ctx, n.toDouble()),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                  labelText: AppLang.t('Jumlah tambahan', 'Quantity to add', zh: '增加数量', nan: '欲加的數量'),
                  suffixText: BusinessMode.unitLabel(preset.unit)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
          ),
          TextButton(
            onPressed: () {
              final v = double.tryParse(amount.text.replaceAll(',', '.')) ?? 0;
              if (v > 0) Navigator.pop(ctx, v);
            },
            child: Text(AppLang.t('Simpan', 'Save', zh: '保存', nan: '儉起來')),
          ),
        ],
      ),
    );
    if (added == null) return;
    await DatabaseHelper.instance.restock(preset.id!, added);
    await _load();
  }

  Future<void> _delete(Preset preset) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(AppLang.t('Hapus preset "${preset.itemName}"?',
            'Delete preset "${preset.itemName}"?', zh: '删除预设“${preset.itemName}”?', nan: '欲刣掉預設「${preset.itemName}」?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLang.t('Hapus', 'Delete', zh: '删除', nan: '刣掉')),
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
      appBar: AppBar(title: Text(AppLang.t('Kelola Preset', 'Manage Presets', zh: '管理预设', nan: '管理預設'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(AppLang.t('Preset', 'Preset', zh: '预设', nan: '預設')),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          for (final p in _presets)
            ListTile(
              leading: PresetThumb(path: p.imagePath),
              title: Text(presetName(p.itemName)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      '${formatRupiah(p.unitPrice)} / ${BusinessMode.unitLabel(p.unit)} • ${formatQuantity(p.defaultQty)}'),
                  if (p.costPrice != null)
                    Text(
                        '${AppLang.t('Modal', 'Cost', zh: '成本', nan: '本錢')}: ${formatRupiah(p.costPrice!)}'),
                  if (p.trackStock) StockBadge(preset: p),
                ],
              ),
              onTap: () => _edit(p),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (p.trackStock)
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      tooltip: 'Restock (+)',
                      onPressed: () => _restock(p),
                    ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: AppLang.t('Hapus', 'Delete', zh: '删除', nan: '刣掉'),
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
