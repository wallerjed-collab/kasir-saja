import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/preset.dart';
import '../models/transaction.dart';
import '../utils/currency_formatter.dart';

/// Quick transaction entry used by all three modes (SPEC.md §1).
///
/// Big preset buttons fill the form in one tap; the type selector covers
/// cash sales, credit sales, debt repayment, and (galon mode only)
/// container deposit/return. Saving runs [DatabaseHelper.insertTransaction],
/// which keeps debt/container balances consistent in one SQLite transaction
/// (SPEC.md §3.3). Popping with `true` tells [HomeScreen] to reload.
class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key, required this.mode});

  final BusinessMode mode;

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  static const List<String> _units = ['galon', 'tabung', 'kg', 'porsi', 'pcs'];

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _qtyController = TextEditingController(text: '1');
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();

  String _unit = 'galon';
  TransactionType _type = TransactionType.sale;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  int? _customerId;

  List<Customer> _customers = const [];
  List<Preset> _presets = const [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _unit = widget.mode.defaultUnit;
    _loadLookups();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _qtyController.dispose();
    _priceController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadLookups() async {
    final db = DatabaseHelper.instance;
    final customers = await db.getCustomers(mode: widget.mode);
    final presets = await db.getPresets(mode: widget.mode);
    if (!mounted) return;
    setState(() {
      _customers = customers;
      _presets = presets;
    });
  }

  /// Container movements only make sense in the galon/gas mode.
  List<TransactionType> get _availableTypes {
    if (widget.mode == BusinessMode.galon) {
      return TransactionType.values;
    }
    return const [
      TransactionType.sale,
      TransactionType.credit,
      TransactionType.repayment,
    ];
  }

  bool get _needsCustomer => _type != TransactionType.sale;

  double get _quantityStep =>
      widget.mode == BusinessMode.laundry ? 0.5 : 1;

  double get _quantity =>
      double.tryParse(_qtyController.text.replaceAll(',', '.')) ?? 0;

  int get _unitPrice => int.tryParse(_priceController.text) ?? 0;

  void _applyPreset(Preset preset) {
    setState(() {
      _nameController.text = preset.itemName;
      _unit = preset.unit;
      _priceController.text = '${preset.unitPrice}';
      _qtyController.text = formatQuantity(preset.defaultQty);
      _type = TransactionType.sale;
      _paymentMethod = PaymentMethod.cash;
    });
  }

  void _bumpQuantity(double delta) {
    final next = _quantity + delta;
    _qtyController.text = formatQuantity(next <= 0 ? 0 : next);
  }

  void _changeType(TransactionType type) {
    setState(() {
      _type = type;
      switch (type) {
        case TransactionType.sale:
        case TransactionType.credit:
          _nameController.clear();
        case TransactionType.repayment:
          _nameController.text = 'Pelunasan utang';
        case TransactionType.containerIn:
          _nameController.text = 'Setor tabung';
        case TransactionType.containerOut:
          _nameController.text = 'Retur tabung';
      }
    });
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    String? error;
    Transaction? tx;

    switch (_type) {
      case TransactionType.sale:
      case TransactionType.credit:
        final name = _nameController.text.trim();
        final price = _unitPrice;
        if (name.isEmpty) {
          error = 'Nama item wajib diisi.';
        } else if (_quantity <= 0) {
          error = 'Jumlah harus lebih dari 0.';
        } else if (price <= 0) {
          error = 'Harga satuan harus lebih dari 0.';
        } else {
          tx = Transaction(
            mode: widget.mode,
            type: _type,
            customerId: _customerId,
            itemName: name,
            quantity: _quantity,
            unit: _unit,
            unitPrice: price,
            totalPrice: (_quantity * price).round(),
            paymentMethod: _paymentMethod,
          );
        }
      case TransactionType.repayment:
        final amount = int.tryParse(_amountController.text) ?? 0;
        if (_customerId == null) {
          error = 'Pilih pelanggan untuk pelunasan.';
        } else if (amount <= 0) {
          error = 'Nominal pelunasan harus lebih dari 0.';
        } else {
          tx = Transaction(
            mode: widget.mode,
            type: _type,
            customerId: _customerId,
            itemName: 'Pelunasan utang',
            quantity: 1,
            unit: _unit,
            unitPrice: amount,
            totalPrice: amount,
            paymentMethod: _paymentMethod,
          );
        }
      case TransactionType.containerIn:
      case TransactionType.containerOut:
        if (_customerId == null) {
          error = 'Pilih pelanggan untuk pencatatan tabung.';
        } else if (_quantity < 1) {
          error = 'Jumlah tabung minimal 1.';
        } else {
          tx = Transaction(
            mode: widget.mode,
            type: _type,
            customerId: _customerId,
            itemName: _type == TransactionType.containerIn
                ? 'Setor tabung'
                : 'Retur tabung',
            quantity: _quantity.round().toDouble(),
            unit: _unit,
            unitPrice: 0,
            totalPrice: 0,
          );
        }
    }

    if (error != null || tx == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(error ?? 'Transaksi gagal dibuat.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await DatabaseHelper.instance.insertTransaction(tx);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(content: Text('Gagal menyimpan: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSaleLike =
        _type == TransactionType.sale || _type == TransactionType.credit;
    final isRepayment = _type == TransactionType.repayment;
    final needsCustomer = _needsCustomer;

    return Scaffold(
      appBar: AppBar(
        title: Text('Transaksi Baru • ${widget.mode.label}'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // --- Quick presets ------------------------------------------------
          if (_presets.isNotEmpty) ...[
            Text('Pilih cepat', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _presets)
                  _PresetButton(
                    preset: preset,
                    onTap: () => _applyPreset(preset),
                  ),
              ],
            ),
            const SizedBox(height: 20),
          ],

          // --- Item ----------------------------------------------------------
          Text('Item', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          TextFormField(
            controller: _nameController,
            readOnly: !isSaleLike,
            decoration: InputDecoration(
              labelText: 'Nama item',
              hintText: isSaleLike ? 'Contoh: Air galon 19L' : null,
              border: const OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),

          // --- Unit + quantity stepper --------------------------------------
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 130,
                child: DropdownButtonFormField<String>(
                  value: _unit,
                  decoration: const InputDecoration(
                    labelText: 'Satuan',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final unit in _units)
                      DropdownMenuItem(value: unit, child: Text(unit)),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _unit = value);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Jumlah', style: theme.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton.filledTonal(
                            icon: const Icon(Icons.remove),
                            onPressed: () => _bumpQuantity(-_quantityStep),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            child: TextFormField(
                              controller: _qtyController,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.,]'),
                                ),
                              ],
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton.filledTonal(
                            icon: const Icon(Icons.add),
                            onPressed: () => _bumpQuantity(_quantityStep),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          // --- Price / amount ------------------------------------------------
          if (isSaleLike) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _priceController,
              decoration: const InputDecoration(
                labelText: 'Harga satuan (Rp)',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
          ] else if (isRepayment) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountController,
              decoration: const InputDecoration(
                labelText: 'Nominal dibayar (Rp)',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
          ],

          // --- Customer ------------------------------------------------------
          const SizedBox(height: 20),
          Text('Pelanggan', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            value: _customerId,
            decoration: InputDecoration(
              labelText: needsCustomer
                  ? 'Pelanggan (wajib)'
                  : 'Pelanggan (opsional)',
              border: const OutlineInputBorder(),
              helperText: needsCustomer && _customerId == null
                  ? 'Jenis transaksi ini membutuhkan pelanggan.'
                  : null,
            ),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('Pelanggan umum'),
              ),
              for (final customer in _customers)
                DropdownMenuItem<int?>(
                  value: customer.id,
                  child: Text(
                    customer.phone == null || customer.phone!.isEmpty
                        ? customer.name
                        : '${customer.name} • ${customer.phone}',
                  ),
                ),
            ],
            onChanged: (value) => setState(() => _customerId = value),
          ),

          // --- Transaction type ----------------------------------------------
          const SizedBox(height: 20),
          Text('Jenis transaksi', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in _availableTypes)
                ChoiceChip(
                  label: Text(_typeShortLabel(type)),
                  selected: _type == type,
                  onSelected: (_) => _changeType(type),
                ),
            ],
          ),

          // --- Payment method -------------------------------------------------
          if (isSaleLike || isRepayment) ...[
            const SizedBox(height: 20),
            Text('Pembayaran', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final method in PaymentMethod.values)
                  ChoiceChip(
                    label: Text(_paymentLabel(method)),
                    selected: _paymentMethod == method,
                    onSelected: (_) =>
                        setState(() => _paymentMethod = method),
                  ),
              ],
            ),
          ],

          // --- Total preview + save -------------------------------------------
          const SizedBox(height: 24),
          if (isSaleLike)
            Text(
              'Total: ${formatRupiah((_quantity * _unitPrice).round())}',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_circle_outline),
            label: Text(_saving ? 'Menyimpan…' : 'Simpan Transaksi'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              textStyle: theme.textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// Big two-line preset button: name on top, price/unit below.
class _PresetButton extends StatelessWidget {
  const _PresetButton({required this.preset, required this.onTap});

  final Preset preset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FilledButton.tonal(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(preset.name, style: theme.textTheme.labelLarge),
          const SizedBox(height: 2),
          Text(
            '${formatRupiah(preset.unitPrice)}/${preset.unit}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

String _typeShortLabel(TransactionType type) {
  switch (type) {
    case TransactionType.sale:
      return 'Penjualan';
    case TransactionType.credit:
      return 'Bon (Piutang)';
    case TransactionType.repayment:
      return 'Pelunasan';
    case TransactionType.containerIn:
      return 'Setor Tabung';
    case TransactionType.containerOut:
      return 'Retur Tabung';
  }
}

String _paymentLabel(PaymentMethod method) {
  switch (method) {
    case PaymentMethod.cash:
      return 'Tunai';
    case PaymentMethod.qris:
      return 'QRIS';
    case PaymentMethod.transfer:
      return 'Transfer';
  }
}