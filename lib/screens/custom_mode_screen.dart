import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../utils/app_lang.dart';
import '../utils/shop_profile.dart';
import 'profile_screen.dart';

/// Defines a custom business, then collects its profile. Nothing is stored
/// until the profile is saved. Pops the new [BusinessMode].
class CustomModeScreen extends StatefulWidget {
  const CustomModeScreen({super.key});

  @override
  State<CustomModeScreen> createState() => _CustomModeScreenState();
}

class _CustomModeScreenState extends State<CustomModeScreen> {
  final _name = TextEditingController();
  final _term = TextEditingController();
  final _units = TextEditingController(text: 'pcs, paket');
  String _error = '';

  @override
  void dispose() {
    _name.dispose();
    _term.dispose();
    _units.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final name = _name.text.trim();
    final term = _term.text.trim();
    final units = {
      for (final u in _units.text.split(','))
        if (u.trim().isNotEmpty) u.trim(),
    }.toList();
    if (name.isEmpty || term.isEmpty || units.isEmpty) {
      setState(() => _error = AppLang.t(
          'Isi nama usaha, istilah transaksi, dan minimal satu satuan.',
          'Fill in the name, transaction term and at least one unit.', zh: '请填写名称、交易用语和至少一个单位。', nan: '請填名、交易叫法佮上少一个單位。'));
      return;
    }
    if (BusinessMode.values
        .any((m) => m.label.toLowerCase() == name.toLowerCase())) {
      setState(() => _error = AppLang.t(
          'Nama usaha ini sudah ada.', 'This business name already exists.',
          zh: '此行业名称已存在。', nan: '這个行業名已經有矣。'));
      return;
    }
    final mode = BusinessMode.custom(
      name: 'custom_${DateTime.now().millisecondsSinceEpoch}',
      customName: name,
      customTerm: term,
      customUnits: units,
    );
    await ShopProfile.load(mode.name);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (ctx) => BusinessProfileScreen(
            onDone: () => Navigator.pop(ctx), showBackup: false),
      ),
    );
    if (!mounted || !ShopProfile.exists) return;
    try {
      await DatabaseHelper.instance.insertCustomMode(mode);
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            AppLang.t('Gagal menyimpan: $e', 'Failed to save: $e', zh: '保存失败:$e', nan: '儉袂落:$e'));
      }
      return;
    }
    if (mounted) Navigator.pop(context, mode);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(AppLang.t('Usaha Kustom Baru', 'New Custom Business', zh: '新建自定义行业', nan: '開新的生理'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                    labelText: AppLang.t(
                        'Nama Bidang Usaha *', 'Line of Business *', zh: '行业名称 *', nan: '行業名 *'),
                    hintText: AppLang.t('Contoh: Toko Bangunan, Apotek',
                        'e.g. Hardware Store, Pharmacy', zh: '例如:建材店、药房', nan: '比如:建材行、藥房')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _term,
                decoration: InputDecoration(
                    labelText: AppLang.t('Istilah Transaksi Utama *',
                        'Main Transaction Term *', zh: '主要交易用语 *', nan: '主要交易叫法 *')),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final option in [
                    AppLang.t('Penjualan', 'Sales', zh: '销售', nan: '賣'),
                    AppLang.t('Jasa', 'Service', zh: '服务', nan: '工課'),
                    AppLang.t('Sewa', 'Rental', zh: '租赁', nan: '出租'),
                  ])
                    ActionChip(
                      label: Text(option),
                      onPressed: () => _term.text = option,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _units,
                decoration: InputDecoration(
                    labelText: AppLang.t('Daftar Satuan (pisahkan koma) *',
                        'Units (comma separated) *', zh: '单位列表(逗号分隔)*', nan: '單位清單(用逗點分開)*'),
                    hintText: 'pcs, sak, meter, paket'),
              ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error, style: const TextStyle(color: Colors.red)),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _next,
                icon: const Icon(Icons.storefront_outlined),
                label: Text(AppLang.t(
                    'Lanjut: Profil Usaha', 'Next: Business Profile', zh: '下一步:营业资料', nan: '下一步:生理資料')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
