// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/preset.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';
import 'preset_screen.dart';
import 'receipt_screen.dart';
import '../utils/preset_names.dart';

class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key, required this.mode});

  final BusinessMode mode;

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  static const int _newCustomerSentinel = -1;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _qtyController = TextEditingController(text: '1');
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _newCustomerNameController = TextEditingController();
  final TextEditingController _newCustomerPhoneController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  String _unit = 'galon';
  TransactionType _type = TransactionType.sale;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  int? _customerId;
  String _kind = 'galon';
  final Set<int> _addons = {};
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _partNameController = TextEditingController();
  final TextEditingController _partPriceController = TextEditingController();
  final TextEditingController _dpController = TextEditingController();
  bool _feeUnpaid = false;
  final TextEditingController _feeController = TextEditingController();

  List<Customer> _customers = const [];
  List<Preset> _presets = const [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _unit = widget.mode.defaultUnit;
    if (widget.mode == BusinessMode.rental) _kind = 'unit';
    _loadLookups();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _feeController.dispose();
    _noteController.dispose();
    _partNameController.dispose();
    _partPriceController.dispose();
    _dpController.dispose();
    _qtyController.dispose();
    _priceController.dispose();
    _amountController.dispose();
    _newCustomerNameController.dispose();
    _newCustomerPhoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _loadLookups() async {
    final db = DatabaseHelper.instance;
    final customers = await db.getCustomers(mode: widget.mode);
    final presets = await db.getPresets(mode: widget.mode);
    final lots = widget.mode == BusinessMode.rental
        ? await db.getRentalLots()
        : <int, List<RentalLot>>{};
    if (!mounted) return;
    setState(() {
      _customers = customers;
      _presets = presets;
      _lots = lots;
    });
  }

  bool get _needsCustomer => _type != TransactionType.sale;
  bool get _isCreatingNewCustomer => _customerId == _newCustomerSentinel;

  double get _quantityStep => widget.mode == BusinessMode.laundry ? 0.5 : 1;

  double get _quantity =>
      double.tryParse(_qtyController.text.replaceAll(',', '.')) ?? 0;

  int get _unitPrice => int.tryParse(_priceController.text) ?? 0;

  void _applyPreset(Preset preset) {
    setState(() {
      _nameController.text = presetName(preset.itemName);
      _unit = preset.unit;
      _priceController.text =
          preset.unitPrice > 0 ? '${preset.unitPrice}' : '';
      _qtyController.text = formatQuantity(preset.defaultQty);
      // Keep "Kasbon" if the cashier already chose it.
      if (_type != TransactionType.credit) _type = TransactionType.sale;
    });
    // Barber services are saved with a single tap once a price is set.
    if (widget.mode == BusinessMode.pangkas &&
        preset.unit == 'kepala' &&
        preset.unitPrice > 0 &&
        _type == TransactionType.sale) {
      _save();
    }
  }

  void _bumpQuantity(double delta) {
    final next = _quantity + delta;
    setState(() => _qtyController.text = formatQuantity(next <= 0 ? 0 : next));
  }

  String _autoName = '';
  Map<int, List<RentalLot>> _lots = {};
  DateTime? _due;

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final date = await showDatePicker(
        context: context,
        initialDate: _due ?? now,
        firstDate: now,
        lastDate: DateTime(now.year + 2));
    if (date == null || !mounted) return;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_due ?? now));
    if (time == null || !mounted) return;
    setState(() => _due = DateTime(
        date.year, date.month, date.day, time.hour, time.minute));
  }

  void _changeType(TransactionType type) {
    setState(() {
      _type = type;
      if (type != TransactionType.sale && _customerId == null) {
        _customerId = _newCustomerSentinel;
      }
      if (type == TransactionType.sale &&
          _isCreatingNewCustomer &&
          _newCustomerNameController.text.trim().isEmpty) {
        _customerId = null;
      }
      // Lend/return rows name themselves, so drop that name when selling.
      if (type == TransactionType.sale || type == TransactionType.credit) {
        if (_nameController.text == _autoName) _nameController.clear();
      }
    });
  }

  /// Rental fee per unit; only charged when lending.
  int get _fee => _type == TransactionType.containerIn
      ? int.tryParse(_feeController.text) ?? 0
      : 0;

  bool _isAddon(Preset p) =>
      widget.mode == BusinessMode.steam && p.unit == 'paket';

  String _serve = '';
  String _temperature = '';

  bool get _allowsDp => const {
        BusinessMode.rental,
        BusinessMode.online_shop,
        BusinessMode.katering,
        BusinessMode.sekolah,
      }.contains(widget.mode);

  int get _partPrice => widget.mode == BusinessMode.servis ||
          widget.mode == BusinessMode.online_shop
      ? int.tryParse(_partPriceController.text) ?? 0
      : 0;

  int get _extrasTotal => _presets
      .where((p) => _addons.contains(p.id))
      .fold(_partPrice, (sum, p) => sum + p.unitPrice);

  Widget _tile(Preset preset) {
    final image = preset.imagePath;
    const placeholder = Center(child: Icon(Icons.inventory_2_outlined));
    return SizedBox(
      width: 112,
      height: 150,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _applyPreset(preset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ColoredBox(
                  color: Colors.white,
                  child: image == null
                      ? placeholder
                      : Image.file(File(image),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => placeholder),
                ),
              ),
            ),
            Text(presetName(preset.itemName),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12)),
            FittedBox(
              child: Text(formatRupiah(preset.unitPrice),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) =>
      ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap());

  Future<void> _save() async {
    if (_saving) return;

    final int? resolvedCustomerId = _isCreatingNewCustomer ? null : _customerId;
    Customer? newCustomer;

    if (_isCreatingNewCustomer) {
      final newName = _newCustomerNameController.text.trim();
      if (newName.isEmpty) {
        _showError(AppLang.t('Nama pelanggan baru wajib diisi.', 'New customer name is required.'));
        return;
      }
      final phone = _newCustomerPhoneController.text.trim();
      if (phone.isNotEmpty && phone.replaceAll(RegExp(r'[^0-9]'), '').length < 8) {
        _showError(AppLang.t('Nomor WhatsApp terlalu pendek.', 'WhatsApp number is too short.'));
        return;
      }
      newCustomer = Customer(
        mode: widget.mode,
        name: newName,
        phone: phone.isEmpty ? null : phone,
        address: _addressController.text.trim().isEmpty
            ? null
            : _addressController.text.trim(),
      );
    }

    if (_needsCustomer && resolvedCustomerId == null && newCustomer == null) {
      _showError(AppLang.t('Pilih atau tambah pelanggan baru terlebih dahulu.', 'Please select or add a customer first.'));
      return;
    }

    final isLoanType = _type == TransactionType.containerIn ||
        _type == TransactionType.containerOut;
    if (isLoanType) {
      _autoName = _type == TransactionType.containerIn
          ? AppLang.t('Pinjam $_kind', 'Lend ${_kind == 'galon' ? 'gallon' : 'gas cylinder'}')
          : AppLang.t('$_kind kembali', '${_kind == 'galon' ? 'gallon' : 'gas cylinder'} returned');
    }
    final typed = _nameController.text.trim();
    final name = isLoanType &&
            (widget.mode != BusinessMode.rental || typed.isEmpty)
        ? _autoName
        : typed;
    if (name.isEmpty) {
      _showError(AppLang.t('Nama item wajib diisi.', 'Item name is required.'));
      return;
    }

    if (widget.mode == BusinessMode.rental && isLoanType) {
      if (typed.isEmpty) {
        _showError(AppLang.t('Isi nama unit yang disewa.', 'Enter the rented item name.'));
        return;
      }
      if (_type == TransactionType.containerOut) {
        final count = int.tryParse(_qtyController.text) ?? 0;
        final held = (_lots[_customerId] ?? const <RentalLot>[]).any((l) =>
            l.item.trim().toLowerCase() == typed.toLowerCase() &&
            l.count >= count);
        if (!held) {
          _showError(AppLang.t('Pilih unit yang sedang disewa pelanggan ini, sesuai jumlahnya.', 'Pick a unit this customer holds, within its count.'));
          return;
        }
      }
    }
    final Transaction tx;
    final extras = <Transaction>[];
    var downPayment = 0;
    final note = [
      if (widget.mode == BusinessMode.online_shop &&
          _type == TransactionType.credit)
        'COD / ${AppLang.t('Belum bayar', 'Unpaid')}',
      _serve,
      _temperature,
      _noteController.text.trim(),
    ].where((s) => s.isNotEmpty).join(', ');
    switch (_type) {
      case TransactionType.sale:
      case TransactionType.credit:
        final qty = _quantity;
        final price = _unitPrice;
        if (qty <= 0) {
          _showError(AppLang.t('Jumlah harus lebih dari 0.', 'Quantity must be greater than 0.'));
          return;
        }
        if (price < 1000) {
          _showError(AppLang.t('Minimal harga satuan adalah Rp 1.000,00', 'Minimum unit price is Rp 1.000,00'));
          return;
        }
        tx = Transaction(
          customerId: resolvedCustomerId,
          mode: widget.mode,
          type: _type,
          itemName: name,
          quantity: qty,
          unit: _unit,
          unitPrice: price,
          totalPrice: (qty * price).round(),
          paymentMethod: _type == TransactionType.sale ? _paymentMethod : null,
          note: note.isEmpty ? null : note,
        );
        Transaction extra(String item, String unit, int amount) => Transaction(
              mode: widget.mode,
              type: _type,
              itemName: item,
              quantity: 1,
              unit: unit,
              unitPrice: amount,
              totalPrice: amount,
              paymentMethod: tx.paymentMethod,
            );
        for (final p in _presets.where((p) => _addons.contains(p.id))) {
          extras.add(extra(p.itemName, p.unit, p.unitPrice));
        }
        if (_partPrice > 0) {
          final part = _partNameController.text.trim();
          final fallback = widget.mode == BusinessMode.online_shop
              ? AppLang.t('Ongkos kirim', 'Shipping fee')
              : 'Sparepart';
          extras.add(extra(part.isEmpty ? fallback : part, 'pcs', _partPrice));
        }
        if (_allowsDp && _type == TransactionType.credit) {
          downPayment = int.tryParse(_dpController.text) ?? 0;
          if (downPayment >= tx.totalPrice) {
            _showError(AppLang.t('DP harus lebih kecil dari total. Bila dibayar penuh, pilih Lunas.', 'Down payment must be below the total. If paid in full, choose Paid.'));
            return;
          }
        }
      case TransactionType.repayment:
        final amount = int.tryParse(_amountController.text) ?? 0;
        if (amount <= 0) {
          _showError(AppLang.t('Nominal pelunasan harus lebih dari 0.', 'Repayment amount must be greater than 0.'));
          return;
        }
        tx = Transaction(
          customerId: resolvedCustomerId,
          mode: widget.mode,
          type: _type,
          itemName: name,
          quantity: 1,
          unit: 'kali',
          unitPrice: amount,
          totalPrice: amount,
          paymentMethod: _paymentMethod,
        );
      case TransactionType.containerIn:
      case TransactionType.containerOut:
        final count = int.tryParse(_qtyController.text) ?? 0;
        if (count <= 0) {
          _showError(AppLang.t('Jumlah pinjam/kembali harus bilangan bulat lebih dari 0.', 'Count must be a whole number above 0.'));
          return;
        }
        tx = Transaction(
          customerId: resolvedCustomerId,
          mode: widget.mode,
          type: _type,
          itemName: name,
          quantity: count.toDouble(),
          unit: _kind,
          unitPrice: _fee,
          totalPrice: count * _fee,
          paymentMethod: _type == TransactionType.containerIn && !_feeUnpaid
              ? _paymentMethod
              : null,
          dueAt: widget.mode == BusinessMode.rental &&
                  _type == TransactionType.containerIn
              ? _due?.toString().substring(0, 19)
              : null,
        );
    }

    setState(() => _saving = true);
    try {
      final id = await DatabaseHelper.instance.insertTransaction(tx,
          newCustomer: newCustomer,
          extras: extras,
          downPayment: downPayment);
      if (!mounted) return;
      if (tx.type == TransactionType.sale ||
          tx.type == TransactionType.credit ||
          tx.type == TransactionType.containerIn) {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => ReceiptScreen(txId: id)),
        );
        if (!mounted) return;
      }
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showError(AppLang.t('Gagal menyimpan: $error', 'Failed to save: $error'));
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isLineItem =
        _type == TransactionType.sale || _type == TransactionType.credit;
    final total = (_quantity * _unitPrice).round() + _extrasTotal;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${AppLang.t('Tambah Transaksi', 'Add Transaction')} • ${widget.mode.label}',
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  AppLang.t('Preset Cepat', 'Quick Presets'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.tune),
                label: Text(AppLang.t('Tambah / Kelola', 'Add / Manage')),
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => PresetScreen(mode: widget.mode),
                    ),
                  );
                  await _loadLookups();
                },
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in _presets.where((p) => !_isAddon(p)))
                _tile(preset),
              for (final preset in _presets.where(_isAddon))
                FilterChip(
                  label: Text('+ ${presetName(preset.itemName)} (${formatRupiah(preset.unitPrice)})'),
                  selected: _addons.contains(preset.id),
                  onSelected: preset.unitPrice == 0
                      ? null
                      : (on) => setState(() => on
                          ? _addons.add(preset.id!)
                          : _addons.remove(preset.id)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (widget.mode.tracksLoans) ...[
            Wrap(
              spacing: 8,
              children: [
                _choice(widget.mode == BusinessMode.rental
                    ? AppLang.t('Sewa', 'Rent')
                    : AppLang.t('Jual', 'Sell'), isLineItem,
                    () => _changeType(TransactionType.sale)),
                _choice(widget.mode == BusinessMode.rental
                    ? AppLang.t('Pinjam Unit', 'Unit Out')
                    : AppLang.t('Pinjam', 'Lend'),
                    _type == TransactionType.containerIn,
                    () => _changeType(TransactionType.containerIn)),
                _choice(widget.mode == BusinessMode.rental
                    ? AppLang.t('Unit Kembali', 'Unit Returned')
                    : AppLang.t('Kembali', 'Return'),
                    _type == TransactionType.containerOut,
                    () => _changeType(TransactionType.containerOut)),
              ],
            ),
            const Divider(),
          ],
          Wrap(
            spacing: 8,
            children: isLineItem
                ? [
                    _choice(AppLang.t('Lunas', 'Paid'),
                        _type == TransactionType.sale,
                        () => _changeType(TransactionType.sale)),
                    _choice(widget.mode == BusinessMode.online_shop
                        ? AppLang.t('COD / Belum Bayar', 'COD / Unpaid')
                        : AppLang.t('Kasbon', 'Credit'),
                        _type == TransactionType.credit,
                        () => _changeType(TransactionType.credit)),
                  ]
                : widget.mode != BusinessMode.galon
                ? const []
                : [
                    _choice(AppLang.t('Galon', 'Gallon'), _kind == 'galon',
                        () => setState(() => _kind = 'galon')),
                    _choice(AppLang.t('Tabung', 'Gas cylinder'),
                        _kind == 'tabung',
                        () => setState(() => _kind = 'tabung')),
                  ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int?>(
            initialValue: _customerId,
            decoration: InputDecoration(
              labelText: _needsCustomer
                  ? widget.mode == BusinessMode.sekolah
                  ? AppLang.t('Siswa *', 'Student *')
                  : AppLang.t('Pelanggan *', 'Customer *')
                  : AppLang.t('Pelanggan (opsional)', 'Customer (optional)'),
              border: const OutlineInputBorder(),
            ),
            items: [
              if (!_needsCustomer)
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text(
                    AppLang.t('Umum (tanpa nama)', 'Walk-in (no name)'),
                  ),
                ),
              DropdownMenuItem<int?>(
                value: _newCustomerSentinel,
                child: Text(
                  AppLang.t('+ Tambah Pelanggan Baru', '+ Add New Customer'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.indigo,
                  ),
                ),
              ),
              for (final customer in _customers)
                DropdownMenuItem<int?>(
                  value: customer.id,
                  child: Text(customer.name),
                ),
            ],
            onChanged: (value) => setState(() => _customerId = value),
          ),
          if (_isCreatingNewCustomer) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _newCustomerNameController,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: widget.mode == BusinessMode.sekolah
                    ? AppLang.t('Nama Siswa Baru *', 'New Student Name *')
                    : AppLang.t('Nama Pelanggan Baru *', 'New Customer Name *'),
                hintText: AppLang.t('Contoh: Bu Sari Blok B2', 'e.g. Mrs. Sari'),
                prefixIcon: const Icon(Icons.person_add_alt_1),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _newCustomerPhoneController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: AppLang.t(
                  'No. WhatsApp (opsional)',
                  'WhatsApp Number (optional)',
                ),
                hintText: '08123456789',
                prefixIcon: const Icon(Icons.chat_outlined),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          if (isLineItem || widget.mode == BusinessMode.rental) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: AppLang.t('Nama Item', 'Item Name'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_type == TransactionType.repayment)
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: AppLang.t('Nominal Pelunasan', 'Repayment Amount'),
                prefixText: 'Rp ',
                border: const OutlineInputBorder(),
              ),
            )
          else ...[
            Row(
              children: [
                IconButton.outlined(
                  onPressed: () => _bumpQuantity(-_quantityStep),
                  icon: const Icon(Icons.remove),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _qtyController,
                    onChanged: (_) => setState(() {}),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: AppLang.t('Jumlah', 'Quantity'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  onPressed: () => _bumpQuantity(_quantityStep),
                  icon: const Icon(Icons.add),
                ),
                if (isLineItem) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 112,
                    child: DropdownButtonFormField<String>(
                      initialValue: _unit,
                      decoration: InputDecoration(
                        labelText: AppLang.t('Satuan', 'Unit'),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        for (final unit in {...widget.mode.units, _unit})
                          DropdownMenuItem<String>(
                            value: unit,
                            child: Text(BusinessMode.unitLabel(unit)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _unit = value);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (isLineItem) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _priceController,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: AppLang.t('Harga Satuan', 'Unit Price'),
                prefixText: 'Rp ',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          if (_type == TransactionType.sale ||
              _type == TransactionType.repayment) ...[
            const SizedBox(height: 16),
            SegmentedButton<PaymentMethod>(
              segments: [
                for (final method in PaymentMethod.values)
                  ButtonSegment<PaymentMethod>(
                    value: method,
                    label: Text(method == PaymentMethod.cash ? AppLang.t('Tunai', 'Cash') : method == PaymentMethod.qris ? 'QRIS' : 'Transfer'),
                  ),
              ],
              selected: {_paymentMethod},
              onSelectionChanged: (values) =>
                  setState(() => _paymentMethod = values.first),
            ),
          ],
          if (isLineItem) ...[
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(AppLang.t('Total', 'Total')),
                    Text(
                      formatRupiah(total),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (widget.mode == BusinessMode.rental &&
              _type == TransactionType.containerOut)
            Wrap(
              spacing: 8,
              children: [
                for (final lot in _lots[_customerId] ?? const <RentalLot>[])
                  ActionChip(
                    label: Text(lot.label),
                    onPressed: () => setState(() {
                      _nameController.text = lot.item;
                      _qtyController.text = '${lot.count}';
                    }),
                  ),
              ],
            ),
          if (widget.mode == BusinessMode.rental &&
              _type == TransactionType.containerIn) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: Text(_due == null
                  ? AppLang.t('Atur jatuh tempo (opsional)', 'Set return time (optional)')
                  : '${AppLang.t('Jatuh tempo', 'Due')}: ${_due.toString().substring(0, 16)}'),
              onPressed: _pickDue,
            ),
          ],
          if (_isCreatingNewCustomer &&
              (widget.mode == BusinessMode.online_shop ||
                  widget.mode == BusinessMode.sekolah)) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _addressController,
              decoration: InputDecoration(
                  labelText: widget.mode == BusinessMode.sekolah
                      ? AppLang.t('Kelas', 'Class')
                      : AppLang.t('Alamat pembeli', 'Buyer address')),
            ),
          ],
          if (isLineItem &&
              (widget.mode == BusinessMode.katering ||
                  widget.mode == BusinessMode.coffee_shop)) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final v in [
                  AppLang.t('Makan di Tempat', 'Dine-in'),
                  AppLang.t('Bungkus', 'Takeaway'),
                ])
                  _choice(v, _serve == v,
                      () => setState(() => _serve = _serve == v ? '' : v)),
                if (widget.mode == BusinessMode.coffee_shop)
                  for (final v in ['Hot', 'Ice'])
                    _choice(
                        v,
                        _temperature == v,
                        () => setState(() =>
                            _temperature = _temperature == v ? '' : v)),
              ],
            ),
          ],
          if (widget.mode == BusinessMode.online_shop) ...[
            if (isLineItem) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                decoration: InputDecoration(
                    labelText: AppLang.t('Kurir / No. Resi', 'Courier / Tracking No.')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _partPriceController,
                onChanged: (_) => setState(() {}),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                    labelText: AppLang.t('Ongkos kirim', 'Shipping fee'),
                    prefixText: 'Rp '),
              ),
            ],
          ],
          if (isLineItem && widget.mode == BusinessMode.servis) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              decoration: InputDecoration(
                  labelText: AppLang.t('Kendala / plat nomor / tipe unit', 'Issue / plate / unit type')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _partNameController,
              decoration: InputDecoration(
                  labelText: AppLang.t('Nama sparepart (opsional)', 'Part name (optional)')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _partPriceController,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                  labelText: AppLang.t('Harga sparepart', 'Part price'),
                  prefixText: 'Rp '),
            ),
          ],
          if (_type == TransactionType.credit && _allowsDp) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _dpController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                  labelText: AppLang.t('DP dibayar tunai (opsional)', 'Cash down payment (optional)'),
                  prefixText: 'Rp '),
            ),
          ],
          if (_type == TransactionType.containerIn) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _feeController,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: AppLang.t('Biaya sewa per unit', 'Rental fee per unit'),
                prefixText: 'Rp ',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                _choice(AppLang.t('Sewa lunas', 'Fee paid'), !_feeUnpaid,
                    () => setState(() => _feeUnpaid = false)),
                _choice(AppLang.t('Sewa kasbon', 'Fee on credit'), _feeUnpaid,
                    () => setState(() => _feeUnpaid = true)),
                if (!_feeUnpaid)
                  for (final m in PaymentMethod.values)
                    _choice(m.value, _paymentMethod == m,
                        () => setState(() => _paymentMethod = m)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${AppLang.t('Total sewa', 'Total fee')}: ${formatRupiah(_quantity.round() * _fee)}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check),
            label: Text(
              _saving
                  ? AppLang.t('Menyimpan...', 'Saving...')
                  : AppLang.t('Simpan Transaksi', 'Save Transaction'),
            ),
          ),
        ],
      ),
      ),
      ),
    );
  }
}
