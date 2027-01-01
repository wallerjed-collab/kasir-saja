// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/preset.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/cash_input.dart';
import '../utils/preset_card.dart';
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

/// One cart line; payment type, method and customer apply to the whole cart.
typedef _CartLine = ({
  String name,
  double quantity,
  String unit,
  int unitPrice,
  String? note,
  String? imagePath,
  int? costPrice,
  int? presetId,
});

int _lineTotal(_CartLine line) => (line.quantity * line.unitPrice).round();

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
  final TextEditingController _cashController = TextEditingController();
  bool _feeUnpaid = false;
  final TextEditingController _feeController = TextEditingController();

  final List<_CartLine> _cart = [];

  /// Month being paid (school mode only); null means not a monthly fee.
  int? _month;
  int _year = DateTime.now().year;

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
    _cashController.dispose();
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
    if (_cart.isNotEmpty &&
        type != TransactionType.sale &&
        type != TransactionType.credit) {
      _showError(AppLang.t('Simpan atau kosongkan keranjang terlebih dahulu.',
          'Save or empty the cart first.', zh: '请先保存或清空购物车。', nan: '請先儉起來抑是清掉購物籃。'));
      return;
    }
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

  /// Only money paid now in cash has change to give.
  bool get _takesCash =>
      _paymentMethod == PaymentMethod.cash &&
      (_type == TransactionType.sale ||
          (_type == TransactionType.containerIn && !_feeUnpaid && _fee > 0));

  int? get _cash => _takesCash ? int.tryParse(_cashController.text) : null;

  bool _cashCovers(int total) {
    final cash = _cash;
    if (cash == null || cash >= total) return true;
    _showError(AppLang.t('Uang diterima kurang dari total.',
        'Cash received is below the total.', zh: '实收现金少于总额。', nan: '收的錢比總數較少。'));
    return false;
  }

  int get _partPrice => widget.mode == BusinessMode.servis ||
          widget.mode == BusinessMode.online_shop
      ? int.tryParse(_partPriceController.text) ?? 0
      : 0;

  int get _extrasTotal => _presets
      .where((p) => _addons.contains(p.id))
      .fold(_partPrice, (sum, p) => sum + p.unitPrice);

  Future<void> _pickPreset() async {
    final picked = await showModalBottomSheet<Preset>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          TextButton.icon(
            icon: const Icon(Icons.tune),
            label: Text(AppLang.t('Tambah / Kelola', 'Add / Manage', zh: '添加 / 管理', nan: '加 / 管理')),
            onPressed: () {
              Navigator.pop(ctx);
              _managePresets();
            },
          ),
          if (_presets.every(_isAddon))
            Text(AppLang.t('Belum ada preset. Ketuk Tambah / Kelola.',
                'No presets yet. Tap Add / Manage.', zh: '暂无预设,请点“添加 / 管理”。', nan: '猶無預設,請揤「加 / 管理」。')),
          for (final p in _presets.where((p) => !_isAddon(p)))
            PresetCard(preset: p, onTap: () => Navigator.pop(ctx, p)),
        ],
      ),
    );
    if (picked != null && mounted) _applyPreset(picked);
  }

  Future<void> _managePresets() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => PresetScreen(mode: widget.mode)),
    );
    await _loadLookups();
  }

  Widget _bottomBar(int cartTotal) {
    final int? amount = switch (_type) {
      TransactionType.sale || TransactionType.credit => cartTotal,
      TransactionType.repayment => int.tryParse(_amountController.text) ?? 0,
      TransactionType.containerIn => _quantity.round() * _fee,
      TransactionType.containerOut => null,
    };
    // With the keyboard up on a short screen the bar would cover the form.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    if (keyboard > 0 && MediaQuery.sizeOf(context).height - keyboard < 300) {
      return const SizedBox.shrink();
    }
    // The padding keeps the bar above the keyboard.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(
        elevation: 8,
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (amount != null) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(AppLang.t('Total', 'Total', zh: '合计', nan: '總計')),
                      Text(
                        formatRupiah(amount),
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check),
                  label: Text(_saving
                      ? AppLang.t('Menyimpan...', 'Saving...', zh: '保存中…', nan: '咧儉…')
                      : AppLang.t('Simpan Transaksi', 'Save Transaction', zh: '保存交易', nan: '儉交易')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) =>
      ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap());

  String? _imageFor(String name) {
    final key = name.trim().toLowerCase();
    for (final p in _presets) {
      if (presetName(p.itemName).toLowerCase() == key) return p.imagePath;
    }
    return null;
  }

  /// The preset a typed line refers to, matched by name and unit.
  Preset? _presetFor(String name, String unit) {
    final key = name.trim().toLowerCase();
    for (final p in _presets) {
      if (p.unit == unit &&
          (p.itemName.toLowerCase() == key ||
              presetName(p.itemName).toLowerCase() == key)) {
        return p;
      }
    }
    return null;
  }

  /// Asks before a sale takes more than the recorded stock.
  Future<bool> _confirmStock(List<Transaction> rows) async {
    final needed = <int, double>{};
    for (final row in rows) {
      final id = row.presetId;
      if (id != null) needed[id] = (needed[id] ?? 0) + row.quantity;
    }
    final short = [
      for (final p in _presets)
        if (needed.containsKey(p.id) && needed[p.id]! > p.stockQty)
          '${presetName(p.itemName)}: ${formatQuantity(p.stockQty)}',
    ];
    if (short.isEmpty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(scrollable: true, 
        title: Text(AppLang.t('Stok tidak cukup', 'Not enough stock', zh: '库存不足', nan: '存貨無夠')),
        content: Text('${short.join('\n')}\n\n${AppLang.t('Tetap simpan? Stok akan menjadi minus.', 'Save anyway? Stock will go negative.', zh: '仍要保存?库存将为负数。', nan: '猶是欲儉?存貨會變負數。')}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLang.t('Lanjutkan', 'Continue', zh: '继续', nan: '繼續')),
          ),
        ],
      ),
    );
    return ok == true && mounted;
  }

  String _monthName(int month) => AppLang.pick(
        const ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'][month - 1],
        const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][month - 1],
        '$month月',
        '$month月',
      );

  String? get _monthLabel {
    final month = _month;
    if (widget.mode != BusinessMode.sekolah || month == null) return null;
    return '${_monthName(month)} $_year';
  }

  bool get _formHasItem =>
      _nameController.text.trim().isNotEmpty ||
      _priceController.text.isNotEmpty ||
      _addons.isNotEmpty ||
      _partPrice > 0;

  /// Lines described by the form, or null (after a message) when invalid.
  List<_CartLine>? _formLines() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showError(AppLang.t('Nama item wajib diisi.', 'Item name is required.', zh: '请填写商品名称。', nan: '請填貨名。'));
      return null;
    }
    if (_quantity <= 0) {
      _showError(AppLang.t('Jumlah harus lebih dari 0.', 'Quantity must be greater than 0.', zh: '数量必须大于 0。', nan: '數量愛比 0 較濟。'));
      return null;
    }
    if (_unitPrice < 1000) {
      _showError(AppLang.t('Minimal harga satuan adalah Rp 1.000,00', 'Minimum unit price is Rp 1.000,00', zh: '单价最低为 Rp 1.000,00', nan: '單價上少 Rp 1.000,00'));
      return null;
    }
    final note = [
      if (widget.mode == BusinessMode.online_shop &&
          _type == TransactionType.credit)
        'COD / ${AppLang.t('Belum bayar', 'Unpaid', zh: '未付款', nan: '猶未付')}',
      _serve,
      _temperature,
      _noteController.text.trim(),
    ].where((s) => s.isNotEmpty).join(', ');
    final month = _monthLabel;
    _CartLine extra(String item, String unit, int amount) => (
          name: item,
          quantity: 1,
          unit: unit,
          unitPrice: amount,
          note: null,
          imagePath: _imageFor(item),
          costPrice: 0,
          presetId: null,
        );
    final part = _partNameController.text.trim();
    return [
      (
        name: month == null ? name : '$name - $month',
        quantity: _quantity,
        unit: _unit,
        unitPrice: _unitPrice,
        note: note.isEmpty ? null : note,
        imagePath: _imageFor(name),
        costPrice: _presetFor(name, _unit)?.costPrice ?? 0,
        presetId: (_presetFor(name, _unit)?.trackStock ?? false)
            ? _presetFor(name, _unit)!.id
            : null,
      ),
      for (final p in _presets.where((p) => _addons.contains(p.id)))
        (
          name: p.itemName,
          quantity: 1,
          unit: p.unit,
          unitPrice: p.unitPrice,
          note: null,
          imagePath: p.imagePath,
          costPrice: p.costPrice ?? 0,
          presetId: p.trackStock ? p.id : null,
        ),
      if (_partPrice > 0)
        extra(
            part.isNotEmpty
                ? part
                : widget.mode == BusinessMode.online_shop
                    ? AppLang.t('Ongkos kirim', 'Shipping fee', zh: '运费', nan: '運費')
                    : 'Sparepart',
            'pcs',
            _partPrice),
    ];
  }

  void _addToCart() {
    final lines = _formLines();
    if (lines == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _cart.addAll(lines);
      _nameController.clear();
      _priceController.clear();
      _qtyController.text = '1';
      _noteController.clear();
      _partNameController.clear();
      _partPriceController.clear();
      _addons.clear();
      _serve = '';
      _temperature = '';
      _month = null;
      _unit = widget.mode.defaultUnit;
    });
  }

  Future<void> _confirmDiscard() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(scrollable: true, 
        content: Text(AppLang.t('Buang isi keranjang?', 'Discard the cart?', zh: '清空购物车?', nan: '欲擲掉購物籃?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLang.t('Batal', 'Cancel', zh: '取消', nan: '取消')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLang.t('Buang', 'Discard', zh: '丢弃', nan: '擲掉')),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  Future<void> _save() async {
    if (_saving) return;

    final int? resolvedCustomerId = _isCreatingNewCustomer ? null : _customerId;
    Customer? newCustomer;

    if (_isCreatingNewCustomer) {
      final newName = _newCustomerNameController.text.trim();
      if (newName.isEmpty) {
        _showError(AppLang.t('Nama pelanggan baru wajib diisi.', 'New customer name is required.', zh: '请填写新顾客姓名。', nan: '請填新人客的名。'));
        return;
      }
      final phone = _newCustomerPhoneController.text.trim();
      if (phone.isNotEmpty && phone.replaceAll(RegExp(r'[^0-9]'), '').length < 8) {
        _showError(AppLang.t('Nomor WhatsApp terlalu pendek.', 'WhatsApp number is too short.', zh: 'WhatsApp 号码太短。', nan: 'WhatsApp 號碼傷短。'));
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
      _showError(AppLang.t('Pilih atau tambah pelanggan baru terlebih dahulu.', 'Please select or add a customer first.', zh: '请先选择或添加顾客。', nan: '請先揀抑是加人客。'));
      return;
    }

    final isLoanType = _type == TransactionType.containerIn ||
        _type == TransactionType.containerOut;
    if (isLoanType) {
      final thing = _kind == 'unit' ? 'unit' : BusinessMode.unitLabel(_kind);
      _autoName = _type == TransactionType.containerIn
          ? AppLang.t('Pinjam $_kind', 'Lend $thing',
              zh: '借出 $thing', nan: '借出 $thing')
          : AppLang.t('$_kind kembali', '$thing returned',
              zh: '$thing 已归还', nan: '$thing 還矣');
    }
    final isSaleType = _type == TransactionType.sale ||
        _type == TransactionType.credit;
    final typed = _nameController.text.trim();
    final name = isLoanType &&
            (widget.mode != BusinessMode.rental || typed.isEmpty)
        ? _autoName
        : typed;
    if (!isSaleType && name.isEmpty) {
      _showError(AppLang.t('Nama item wajib diisi.', 'Item name is required.', zh: '请填写商品名称。', nan: '請填貨名。'));
      return;
    }

    if (widget.mode == BusinessMode.rental && isLoanType) {
      if (typed.isEmpty) {
        _showError(AppLang.t('Isi nama unit yang disewa.', 'Enter the rented item name.', zh: '请填写租赁物名称。', nan: '請填出租物件的名。'));
        return;
      }
      if (_type == TransactionType.containerOut) {
        final count = int.tryParse(_qtyController.text) ?? 0;
        final held = (_lots[_customerId] ?? const <RentalLot>[]).any((l) =>
            l.item.trim().toLowerCase() == typed.toLowerCase() &&
            l.count >= count);
        if (!held) {
          _showError(AppLang.t('Pilih unit yang sedang disewa pelanggan ini, sesuai jumlahnya.', 'Pick a unit this customer holds, within its count.', zh: '请按数量选择该顾客正在租用的物品。', nan: '請照數量揀這个人客當咧租的物件。'));
          return;
        }
      }
    }
    final Transaction tx;
    final extras = <Transaction>[];
    var downPayment = 0;
    switch (_type) {
      case TransactionType.sale:
      case TransactionType.credit:
        final lines = [..._cart];
        if (_cart.isEmpty || _formHasItem) {
          final current = _formLines();
          if (current == null) return;
          lines.addAll(current);
        }
        final rows = [
          for (final line in lines)
            Transaction(
              customerId: resolvedCustomerId,
              mode: widget.mode,
              type: _type,
              itemName: line.name,
              quantity: line.quantity,
              unit: line.unit,
              unitPrice: line.unitPrice,
              totalPrice: _lineTotal(line),
              paymentMethod:
                  _type == TransactionType.sale ? _paymentMethod : null,
              note: line.note,
              cashReceived: _cash,
              costPrice: line.costPrice,
              presetId: line.presetId,
            ),
        ];
        if (!_cashCovers(
            rows.fold<int>(0, (sum, row) => sum + row.totalPrice))) {
          return;
        }
        if (!await _confirmStock(rows)) return;
        tx = rows.first;
        extras.addAll(rows.skip(1));
        if (_allowsDp && _type == TransactionType.credit) {
          downPayment = int.tryParse(_dpController.text) ?? 0;
          // Compare against everything the customer owes, not just one line.
          final grandTotal =
              rows.fold<int>(0, (sum, row) => sum + row.totalPrice);
          if (downPayment >= grandTotal) {
            _showError(AppLang.t('DP harus lebih kecil dari total. Bila dibayar penuh, pilih Lunas.', 'Down payment must be below the total. If paid in full, choose Paid.', zh: '订金必须少于总额;全额付款请选“已付清”。', nan: '定金愛比總數較少;全付請揀「付清」。'));
            return;
          }
        }
      case TransactionType.repayment:
        final amount = int.tryParse(_amountController.text) ?? 0;
        if (amount <= 0) {
          _showError(AppLang.t('Nominal pelunasan harus lebih dari 0.', 'Repayment amount must be greater than 0.', zh: '还款金额必须大于 0。', nan: '還數金額愛比 0 較濟。'));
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
          _showError(AppLang.t('Jumlah pinjam/kembali harus bilangan bulat lebih dari 0.', 'Count must be a whole number above 0.', zh: '数量必须是大于 0 的整数。', nan: '數量愛是比 0 較濟的整數。'));
          return;
        }
        if (!_cashCovers(count * _fee)) return;
        tx = Transaction(
          customerId: resolvedCustomerId,
          cashReceived: _cash,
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
      _showError(AppLang.t('Gagal menyimpan: $error', 'Failed to save: $error', zh: '保存失败:$error', nan: '儉袂落:$error'));
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isLineItem =
        _type == TransactionType.sale || _type == TransactionType.credit;
    final total = _cart.fold<int>(0, (sum, line) => sum + _lineTotal(line)) +
        (_quantity * _unitPrice).round() +
        _extrasTotal;

    return PopScope(
      canPop: _cart.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.mode.actionLabel} • ${widget.mode.label}',
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: AppLang.t('Tambah / Kelola', 'Add / Manage', zh: '添加 / 管理', nan: '加 / 管理'),
            onPressed: _managePresets,
          ),
        ],
      ),
      bottomNavigationBar: _bottomBar(total),
      body: Theme(
        data: Theme.of(context).copyWith(
          visualDensity: VisualDensity.compact,
          inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
        ),
        child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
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
          const SizedBox(height: 10),
          if (widget.mode.tracksLoans) ...[
            Wrap(
              spacing: 8,
              children: [
                _choice(widget.mode == BusinessMode.rental
                    ? AppLang.t('Sewa', 'Rent', zh: '租赁', nan: '出租')
                    : AppLang.t('Jual', 'Sell', zh: '销售', nan: '賣'), isLineItem,
                    () => _changeType(TransactionType.sale)),
                _choice(widget.mode == BusinessMode.rental
                    ? AppLang.t('Pinjam Unit', 'Unit Out', zh: '租出', nan: '租出去')
                    : AppLang.t('Pinjam', 'Lend', zh: '借出', nan: '借出'),
                    _type == TransactionType.containerIn,
                    () => _changeType(TransactionType.containerIn)),
                _choice(widget.mode == BusinessMode.rental
                    ? AppLang.t('Unit Kembali', 'Unit Returned', zh: '物品归还', nan: '物件還轉來')
                    : AppLang.t('Kembali', 'Return', zh: '归还', nan: '還'),
                    _type == TransactionType.containerOut,
                    () => _changeType(TransactionType.containerOut)),
              ],
            ),
            const Divider(height: 10),
          ],
          Wrap(
            spacing: 8,
            children: isLineItem
                ? [
                    _choice(AppLang.t('Lunas', 'Paid', zh: '已付清', nan: '付清'),
                        _type == TransactionType.sale,
                        () => _changeType(TransactionType.sale)),
                    _choice(widget.mode == BusinessMode.online_shop
                        ? AppLang.t('COD / Belum Bayar', 'COD / Unpaid', zh: '货到付款 / 未付', nan: '到貨付款 / 未付')
                        : AppLang.t('Kasbon', 'Credit', zh: '赊账', nan: '賒數'),
                        _type == TransactionType.credit,
                        () => _changeType(TransactionType.credit)),
                  ]
                : widget.mode != BusinessMode.galon
                ? const []
                : [
                    _choice(AppLang.t('Galon', 'Gallon', zh: '水桶', nan: '水桶'), _kind == 'galon',
                        () => setState(() => _kind = 'galon')),
                    _choice(AppLang.t('Tabung', 'Gas cylinder', zh: '煤气瓶', nan: '瓦斯矸'),
                        _kind == 'tabung',
                        () => setState(() => _kind = 'tabung')),
                  ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<int?>(
            initialValue: _customerId,
            decoration: InputDecoration(
              labelText: _needsCustomer
                  ? widget.mode == BusinessMode.sekolah
                  ? AppLang.t('Siswa *', 'Student *', zh: '学生 *', nan: '學生 *')
                  : AppLang.t('Pelanggan *', 'Customer *', zh: '顾客 *', nan: '人客 *')
                  : AppLang.t('Pelanggan (opsional)', 'Customer (optional)', zh: '顾客(可选)', nan: '人客(會使毋填)'),
              border: const OutlineInputBorder(),
            ),
            items: [
              if (!_needsCustomer)
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text(
                    AppLang.t('Umum (tanpa nama)', 'Walk-in (no name)', zh: '散客(无名)', nan: '過路客(無名)'),
                  ),
                ),
              DropdownMenuItem<int?>(
                value: _newCustomerSentinel,
                child: Text(
                  AppLang.t('+ Tambah Pelanggan Baru', '+ Add New Customer', zh: '+ 添加新顾客', nan: '+ 加新人客'),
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
                    ? AppLang.t('Nama Siswa Baru *', 'New Student Name *', zh: '新学生姓名 *', nan: '新學生的名 *')
                    : AppLang.t('Nama Pelanggan Baru *', 'New Customer Name *', zh: '新顾客姓名 *', nan: '新人客的名 *'),
                hintText: AppLang.t('Contoh: Bu Sari Blok B2', 'e.g. Mrs. Sari', zh: '例如:Sari 女士', nan: '比如:Sari 阿姨'),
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
                  'WhatsApp Number (optional)', zh: 'WhatsApp 号码(可选)', nan: 'WhatsApp 號碼(會使毋填)',
                ),
                hintText: '08123456789',
                prefixIcon: const Icon(Icons.chat_outlined),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          if (isLineItem || widget.mode == BusinessMode.rental) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: AppLang.t('Nama Item', 'Item Name', zh: '商品名称', nan: '貨名'),
                      prefixIcon: _imageFor(_nameController.text) == null
                          ? null
                          : Padding(
                              padding: const EdgeInsets.all(4),
                              child: PresetThumb(
                                  path: _imageFor(_nameController.text)),
                            ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _pickPreset,
                  icon: const Icon(Icons.list_alt),
                  tooltip: AppLang.t('Pilih Preset', 'Choose Preset', zh: '选择预设', nan: '揀預設'),
                ),
              ],
            ),
          ],
          if (isLineItem && widget.mode == BusinessMode.sekolah) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int?>(
                    // The key rebuilds the field after it is reset.
                    key: ValueKey('month-${_month ?? 0}'),
                    initialValue: _month,
                    decoration: InputDecoration(
                      labelText: AppLang.t('Bulan Pembayaran', 'Payment Month', zh: '缴费月份', nan: '納費月份'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(AppLang.t('Bukan bulanan', 'Not monthly', zh: '非月费', nan: '毋是月費')),
                      ),
                      for (var m = 1; m <= 12; m++)
                        DropdownMenuItem<int?>(
                          value: m,
                          child: Text(_monthName(m)),
                        ),
                    ],
                    onChanged: (value) => setState(() => _month = value),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _year,
                    decoration: InputDecoration(
                      labelText: AppLang.t('Tahun', 'Year', zh: '年份', nan: '年'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      for (var y = DateTime.now().year - 1;
                          y <= DateTime.now().year + 1;
                          y++)
                        DropdownMenuItem<int>(value: y, child: Text('$y')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _year = value);
                    },
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (_type == TransactionType.repayment)
            TextField(
              controller: _amountController,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: AppLang.t('Nominal Pelunasan', 'Repayment Amount', zh: '还款金额', nan: '還數金額'),
                prefixText: 'Rp ',
                border: const OutlineInputBorder(),
              ),
            )
          else ...[
            Row(
              children: [
                IconButton.outlined(
                  onPressed: () => _bumpQuantity(-_quantityStep),
                  tooltip: AppLang.t('Kurangi jumlah', 'Decrease quantity', zh: '减少数量', nan: '減數量'),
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
                      labelText: AppLang.t('Jumlah', 'Quantity', zh: '数量', nan: '數量'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  onPressed: () => _bumpQuantity(_quantityStep),
                  tooltip: AppLang.t('Tambah jumlah', 'Increase quantity', zh: '增加数量', nan: '加數量'),
                  icon: const Icon(Icons.add),
                ),
                if (isLineItem) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 112,
                    child: DropdownButtonFormField<String>(
                      initialValue: _unit,
                      decoration: InputDecoration(
                        labelText: AppLang.t('Satuan', 'Unit', zh: '单位', nan: '單位'),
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
            const SizedBox(height: 10),
            TextField(
              controller: _priceController,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: AppLang.t('Harga Satuan', 'Unit Price', zh: '单价', nan: '單價'),
                prefixText: 'Rp ',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          if (_type == TransactionType.sale ||
              _type == TransactionType.repayment) ...[
            const SizedBox(height: 10),
            SegmentedButton<PaymentMethod>(
              segments: [
                for (final method in PaymentMethod.values)
                  ButtonSegment<PaymentMethod>(
                    value: method,
                    label: Text(method == PaymentMethod.cash ? AppLang.t('Tunai', 'Cash', zh: '现金', nan: '現金') : method == PaymentMethod.qris ? 'QRIS' : 'Transfer'),
                  ),
              ],
              selected: {_paymentMethod},
              onSelectionChanged: (values) =>
                  setState(() => _paymentMethod = values.first),
            ),
          ],
          if (isLineItem) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _saving ? null : _addToCart,
              icon: const Icon(Icons.add_shopping_cart),
              label: Text(AppLang.t('Tambah ke Keranjang', 'Add to Cart', zh: '加入购物车', nan: '加入購物籃')),
            ),
            if (_cart.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('${AppLang.t('Keranjang', 'Cart', zh: '购物车', nan: '購物籃')} (${_cart.length})',
                  style: Theme.of(context).textTheme.titleSmall),
              for (var i = 0; i < _cart.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: PresetThumb(path: _cart[i].imagePath),
                  title: Text(presetName(_cart[i].name)),
                  subtitle: Text(
                      '${formatQuantity(_cart[i].quantity)} x ${formatRupiah(_cart[i].unitPrice)} = ${formatRupiah(_lineTotal(_cart[i]))}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: AppLang.t('Hapus', 'Delete', zh: '删除', nan: '刣掉'),
                    onPressed: _saving
                        ? null
                        : () => setState(() => _cart.removeAt(i)),
                  ),
                ),
            ],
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
                  ? AppLang.t('Atur jatuh tempo (opsional)', 'Set return time (optional)', zh: '设置归还时间(可选)', nan: '設還的時間(會使毋填)')
                  : '${AppLang.t('Jatuh tempo', 'Due', zh: '到期', nan: '期限')}: ${_due.toString().substring(0, 16)}'),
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
                      ? AppLang.t('Kelas', 'Class', zh: '班级', nan: '班級')
                      : AppLang.t('Alamat pembeli', 'Buyer address', zh: '买家地址', nan: '買家地址')),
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
                  AppLang.t('Makan di Tempat', 'Dine-in', zh: '堂食', nan: '踮遮食'),
                  AppLang.t('Bungkus', 'Takeaway', zh: '打包', nan: '包轉去'),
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
                    labelText: AppLang.t('Kurir / No. Resi', 'Courier / Tracking No.', zh: '快递 / 运单号', nan: '送貨 / 單號')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _partPriceController,
                onChanged: (_) => setState(() {}),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                    labelText: AppLang.t('Ongkos kirim', 'Shipping fee', zh: '运费', nan: '運費'),
                    prefixText: 'Rp '),
              ),
            ],
          ],
          if (isLineItem && widget.mode == BusinessMode.servis) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              decoration: InputDecoration(
                  labelText: AppLang.t('Kendala / plat nomor / tipe unit', 'Issue / plate / unit type', zh: '故障 / 车牌 / 型号', nan: '毛病 / 車牌 / 型號')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _partNameController,
              decoration: InputDecoration(
                  labelText: AppLang.t('Nama sparepart (opsional)', 'Part name (optional)', zh: '配件名称(可选)', nan: '零件名(會使毋填)')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _partPriceController,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                  labelText: AppLang.t('Harga sparepart', 'Part price', zh: '配件价格', nan: '零件價'),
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
                  labelText: AppLang.t('DP dibayar tunai (opsional)', 'Cash down payment (optional)', zh: '现金订金(可选)', nan: '現金定金(會使毋填)'),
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
                labelText: AppLang.t('Biaya sewa per unit', 'Rental fee per unit', zh: '每件租金', nan: '每項租金'),
                prefixText: 'Rp ',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                _choice(AppLang.t('Sewa lunas', 'Fee paid', zh: '租金已付', nan: '租金付矣'), !_feeUnpaid,
                    () => setState(() => _feeUnpaid = false)),
                _choice(AppLang.t('Sewa kasbon', 'Fee on credit', zh: '租金赊账', nan: '租金賒數'), _feeUnpaid,
                    () => setState(() => _feeUnpaid = true)),
                if (!_feeUnpaid)
                  for (final m in PaymentMethod.values)
                    _choice(m.label, _paymentMethod == m,
                        () => setState(() => _paymentMethod = m)),
              ],
            ),
          ],
          if (_takesCash) ...[
            const SizedBox(height: 10),
            CashInput(
              controller: _cashController,
              total: isLineItem ? total : _quantity.round() * _fee,
              onChanged: () => setState(() {}),
            ),
          ],
        ],
      ),
      ),
      ),
      ),
      ),
    );
  }
}
