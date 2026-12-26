import 'dart:io';

import 'package:path/path.dart' as p;
// sqflite also exports a `Transaction` class that collides with the model of
// the same name. It is hidden here; the `db.transaction` callback parameter
// type is inferred, so nothing is lost.
import 'package:sqflite/sqflite.dart' hide Transaction;

import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/preset.dart';
import '../models/transaction.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';

/// Thrown when a repayment or container return exceeds the current balance.
class BalanceException implements Exception {
  @override
  String toString() => AppLang.t(
        'Jumlah melebihi saldo pelanggan saat ini.',
        'Amount exceeds the current customer balance.',
      );
}

/// A change would leave a balance negative; the difference must be handed back.
class RefundRequired implements Exception {
  RefundRequired(this.money, this.containers);
  final int money;
  final int containers;
}

/// Units of one rental item still held by a customer.
class RentalLot {
  RentalLot(this.item, this.count, this.due);
  final String item;
  int count;
  String? due;

  bool get isOverdue =>
      due != null && (DateTime.tryParse(due!)?.isBefore(DateTime.now()) ?? false);

  String get label => due == null
      ? '$item x$count'
      : '$item x$count (${AppLang.t('kembali', 'due')} ${due!.substring(0, 16)})';
}

/// One printed receipt.
class Receipt {
  Receipt(this.rows, this.customer, this.downPayment);
  final List<Transaction> rows;
  final Customer? customer;
  final int downPayment;

  String get number => rows.first.invoiceNo ?? '-';
  String get date => rows.first.createdAt;
  int get total => rows.fold(0, (sum, t) => sum + t.totalPrice);
  PaymentMethod? get paymentMethod => rows.first.paymentMethod;
  bool get isCredit => rows.first.unpaidAmount > 0;

  /// Cash handed over, only when it covers a cash receipt.
  int? get cashReceived {
    final cash = rows.first.cashReceived;
    if (cash == null || isCredit || paymentMethod != PaymentMethod.cash) {
      return null;
    }
    return cash < total ? null : cash;
  }

  int? get change => cashReceived == null ? null : cashReceived! - total;
  String get method => isCredit
      ? AppLang.t('Kasbon', 'Credit')
      : switch (paymentMethod) {
          PaymentMethod.qris => 'QRIS',
          PaymentMethod.transfer => 'Transfer',
          _ => AppLang.t('Tunai', 'Cash'),
        };
}

/// Aggregated figures for one day in one mode (home screen summary).
///
/// Money fields are whole IDR; [salesCount] counts rows of type
/// `penjualan` and `piutang` only.
/// Sales, cost of goods and petty cash spent in one day or month.
typedef ProfitRow = ({String label, int sales, int cost, int expense});

class DailySummary {
  const DailySummary({
    required this.salesCount,
    required this.salesTotal,
    required this.collected,
    required this.debtAdded,
    required this.debtOutstanding,
    required this.containersLent,
    this.serviceCount = 0,
    this.netProfit = 0,
  });

  /// Sales minus cost of goods and petty cash spent today.
  final int netProfit;

  /// Number of sales rows today (penjualan + piutang).
  final int salesCount;

  /// Total value of goods sold today.
  final int salesTotal;

  /// Debt repayments collected today.
  final int collected;

  /// New debt created today (piutang).
  final int debtAdded;

  /// Outstanding debt across all customers (all-time).
  final int debtOutstanding;

  /// Containers (galon/tabung) currently lent out (all-time).
  final int containersLent;

  /// Heads (pangkas) or vehicles (steam) served today.
  final int serviceCount;
}

/// SQLite data layer for Kasir Saja (SPEC.md §3).
///
/// Responsibilities:
/// - open/migrate the database and enable foreign keys;
/// - seed default price presets on first creation (SPEC.md §3.6);
/// - CRUD for `customers`, `transactions`, and `presets`;
/// - galon/tabung lending and debt bookkeeping: inserting a `piutang`,
///   `pelunasan`, `setor_tabung`, or `retur_tabung` transaction updates the
///   matching customer inside the same SQLite transaction, so balances can
///   never drift from the transaction log.
class DatabaseHelper {
  DatabaseHelper._internal();

  /// Singleton access point: `DatabaseHelper.instance`.
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const String _databaseName = 'kasir_mikro.db';

  /// Bump this (and write an [DatabaseHelper._onUpgrade] branch) on every
  /// schema change (AGENTS.md §2.3).
  static const int _databaseVersion = 11;

  Database? _database;

  /// Returns the open database handle, opening it on first use.
  Future<Database> get database async {
    final opened = _database;
    if (opened != null) {
      return opened;
    }
    final handle = await _open();
    _database = handle;
    return handle;
  }

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), _databaseName);
    await _backupBeforeUpgrade(path);
    return openDatabase(
      path,
      version: _databaseVersion,
      // Foreign keys stay off during migration (table rebuilds would
      // otherwise null out customer links) and are enabled after it.
      onOpen: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// SQLite cannot alter a CHECK constraint, so rebuild the three tables from
  /// their own definition minus the old `mode` check, keeping every row.
  Future<void> _dropModeChecks(Database db) async {
    for (final table in ['customers', 'transactions', 'presets']) {
      final schema = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?",
          [table]);
      final indexes = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'index' "
          'AND tbl_name = ? AND sql IS NOT NULL',
          [table]);
      final create = (schema.first['sql'] as String)
          .replaceFirst(RegExp(r'CHECK\s*\(mode IN \([^)]*\)\)'), '')
          .replaceFirst(table, '${table}_new');
      await db.execute(create);
      await db.execute('INSERT INTO ${table}_new SELECT * FROM $table');
      await db.execute('DROP TABLE $table');
      await db.execute('ALTER TABLE ${table}_new RENAME TO $table');
      for (final index in indexes) {
        await db.execute(index['sql'] as String);
      }
    }
  }

  /// Default presets at price 0. A mode where the owner has priced anything
  /// is left untouched; unpriced defaults are replaced.
  Future<void> _seedPresets(Database db) async {
    const seeds = <String, List<(String, String, double)>>{
      'katering': [
        ('Paket Nasi + Lauk', 'porsi', 1),
        ('Nasi Box Acara', 'box', 1),
        ('Paket Katering Mingguan', 'hari', 7),
        ('DP Pesanan Katering', 'paket', 1),
        ('Minuman / Es Teh', 'porsi', 1),
      ],
      'coffee_shop': [
        ('Kopi Susu Gula Aren', 'cup', 1),
        ('Americano / Espresso', 'cup', 1),
        ('Non-Coffee / Matcha / Coklat', 'cup', 1),
        ('Snack / Kentang / Roti Bakar', 'porsi', 1),
        ('Kopi Botolan 1 Liter', 'botol', 1),
      ],
      'galon': [
        ('Isi Ulang Galon RO/Mineral', 'galon', 1),
        ('Galon Bermerek / Aqua', 'galon', 1),
        ('Gas LPG 3 kg', 'tabung', 1),
        ('Gas LPG 12 kg', 'tabung', 1),
      ],
      'warung': [
        ('Beras 1 kg', 'kg', 1),
        ('Telur Ayam 1 kg', 'kg', 1),
        ('Minyak Goreng 1 Liter', 'liter', 1),
        ('Kopi / Mie Instan', 'renceng', 1),
        ('Pulsa / Token Listrik', 'pcs', 1),
      ],
      'online_shop': [
        ('Produk Satuan', 'pcs', 1),
        ('Paket Bundling Hemat', 'paket', 1),
        ('Pre-Order / DP Barang', 'pcs', 1),
        ('Ongkos Kirim / Ekspedisi', 'paket', 1),
        ('Paket COD Kurir', 'paket', 1),
      ],
      'laundry': [
        ('Cuci Komplit Reguler', 'kg', 1),
        ('Cuci Kilat / Ekspres', 'kg', 1),
        ('Setrika Saja', 'kg', 1),
        ('Cuci Bedcover / Selimut', 'pcs', 1),
        ('Cuci Sepatu / Helm', 'pasang', 1),
      ],
      'rental': [
        ('Sewa Kos Bulanan', 'bulan', 1),
        ('Sewa Kontrakan Bulanan', 'bulan', 1),
        ('Iuran Listrik / Air / WiFi Kos', 'bulan', 1),
        ('Sewa Motor / Mobil Harian', 'hari', 1),
        ('Rental PS / Alat Per Jam', 'jam', 1),
      ],
      'servis': [
        ('Servis Ringan & Ganti Oli', 'servis', 1),
        ('Cuci & Servis AC', 'unit', 1),
        ('Ganti Sparepart / Komponen', 'pcs', 1),
        ('Jasa Pengecekan / Diagnosa', 'servis', 1),
      ],
      'pangkas': [
        ('Potong Rambut Dewasa', 'kepala', 1),
        ('Potong Rambut Anak', 'kepala', 1),
        ('Cukur Jenggot & Kumis', 'kepala', 1),
        ('Creambath / Vitamin Rambut', 'paket', 1),
      ],
      'steam': [
        ('Cuci Motor Kecil', 'unit', 1),
        ('Cuci Motor Besar / Sport', 'unit', 1),
        ('Cuci Mobil Kecil / City Car', 'unit', 1),
        ('Cuci Mobil SUV + Vakum', 'unit', 1),
        ('Cuci Salju', 'paket', 1),
        ('Semir Ban', 'paket', 1),
      ],
      'sekolah': [
        ('SPP / Syahriah Bulanan', 'bulan', 1),
        ('Uang Buku Paket / LKS', 'paket', 1),
        ('Seragam Sekolah & Atribut', 'stel', 1),
        ('Uang Daftar Ulang / PPDB', 'paket', 1),
        ('Uang Ujian / Kegiatan Siswa', 'kali', 1),
      ],
    };
    for (final entry in seeds.entries) {
      final priced = await db.query('presets',
          where: 'mode = ? AND unit_price > 0',
          whereArgs: [entry.key],
          limit: 1);
      if (priced.isNotEmpty) continue;
      await db.delete('presets', where: 'mode = ?', whereArgs: [entry.key]);
      var order = 1;
      for (final (name, unit, qty) in entry.value) {
        await db.insert('presets', {
          'mode': entry.key,
          'name': name,
          'item_name': name,
          'unit': unit,
          'unit_price': 0,
          'default_qty': qty,
          'sort_order': order++,
        });
      }
    }
  }

  /// Petty cash; `amount` is positive for money in, negative for money out.
  static const String _cashTable = '''
    CREATE TABLE cash_entries (
      id         INTEGER PRIMARY KEY AUTOINCREMENT,
      mode       TEXT    NOT NULL,
      amount     INTEGER NOT NULL,
      note       TEXT    NOT NULL,
      created_at TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
    )
  ''';

  Future<List<Map<String, Object?>>> getCash(BusinessMode mode) async {
    final db = await database;
    return db.query('cash_entries',
        where: 'mode = ?', whereArgs: [mode.name], orderBy: 'id DESC');
  }

  Future<int> _cashBalance(DatabaseExecutor txn, BusinessMode mode) async {
    final rows = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) AS total FROM cash_entries '
        'WHERE mode = ?',
        [mode.name]);
    return rows.first['total'] as int;
  }

  /// Returns false when the entry would make the balance negative.
  Future<bool> addCash(BusinessMode mode, int amount, String note) async {
    final db = await database;
    return db.transaction((txn) async {
      if (await _cashBalance(txn, mode) + amount < 0) return false;
      await txn.insert(
          'cash_entries', {'mode': mode.name, 'amount': amount, 'note': note});
      return true;
    });
  }

  /// Deletes an entry and records it in the change history.
  Future<bool> deleteCash(BusinessMode mode, int id) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows =
          await txn.query('cash_entries', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return false;
      final amount = rows.first['amount'] as int;
      if (await _cashBalance(txn, mode) - amount < 0) return false;
      await txn.delete('cash_entries', where: 'id = ?', whereArgs: [id]);
      await txn.insert('change_log', {
        'mode': mode.name,
        'action': 'void',
        'detail':
            '${AppLang.t('Kas Kecil', 'Petty Cash')}: ${rows.first['note']}, ${formatRupiah(amount)}',
      });
      return true;
    });
  }

  static const String _invoiceTable =
      'CREATE TABLE invoice_seq (day TEXT PRIMARY KEY, seq INTEGER NOT NULL)';

  /// Next receipt number of the day; numbers are never reused.
  Future<String> _nextInvoice(DatabaseExecutor txn) async {
    final day = _formatDateTime(DateTime.now())
        .substring(0, 10)
        .replaceAll('-', '');
    await txn.rawInsert(
        'INSERT OR IGNORE INTO invoice_seq (day, seq) VALUES (?, 0)', [day]);
    await txn.rawUpdate(
        'UPDATE invoice_seq SET seq = seq + 1 WHERE day = ?', [day]);
    final rows = await txn
        .query('invoice_seq', where: 'day = ?', whereArgs: [day]);
    return 'INV-$day-${'${rows.first['seq']}'.padLeft(3, '0')}';
  }

  /// Every row saved together with transaction [id].
  Future<Receipt> getReceipt(int id) async {
    final db = await database;
    final first = Transaction.fromMap(
        (await db.query('transactions', where: 'id = ?', whereArgs: [id]))
            .first);
    final all = first.invoiceNo == null
        ? [first]
        : (await db.query('transactions',
                where: 'invoice_no = ?',
                whereArgs: [first.invoiceNo],
                orderBy: 'id'))
            .map(Transaction.fromMap)
            .toList();
    final customers = first.customerId == null
        ? const <Map<String, Object?>>[]
        : await db.query('customers',
            where: 'id = ?', whereArgs: [first.customerId]);
    return Receipt(
      all.where((t) => t.type != TransactionType.repayment).toList(),
      customers.isEmpty ? null : Customer.fromMap(customers.first),
      all
          .where((t) => t.type == TransactionType.repayment)
          .fold(0, (sum, t) => sum + t.totalPrice),
    );
  }

  /// Keeps a copy of the old database file before it is migrated.
  Future<void> _backupBeforeUpgrade(String path) async {
    try {
      if (!await databaseExists(path)) return;
      final old = await openReadOnlyDatabase(path);
      final version = await old.getVersion();
      await old.close();
      if (version < _databaseVersion) {
        await File(path).copy('$path.v$version.bak');
      }
    } catch (_) {
      // The migration itself is transactional, so a failed copy is not fatal.
    }
  }

  /// Unreturned rental units per customer and item. Returns consume the
  /// oldest loan first; returns with an unknown name apply to any item.
  Future<Map<int, List<RentalLot>>> getRentalLots() async {
    final db = await database;
    final rows = await db.query('transactions',
        where: 'mode = ? AND customer_id IS NOT NULL AND type IN (?, ?)',
        whereArgs: [
          BusinessMode.rental.name,
          TransactionType.containerIn.value,
          TransactionType.containerOut.value,
        ],
        orderBy: 'created_at, id');
    final byCustomer = <int, List<Transaction>>{};
    for (final row in rows) {
      final t = Transaction.fromMap(row);
      byCustomer.putIfAbsent(t.customerId!, () => []).add(t);
    }
    String key(String s) => s.trim().toLowerCase();
    return byCustomer.map((id, list) {
      final loans = list
          .where((t) => t.type == TransactionType.containerIn)
          .map((t) => RentalLot(t.itemName, t.quantity.round(), t.dueAt))
          .toList();
      final returned = <String, int>{};
      for (final t in list.where((t) => t.type == TransactionType.containerOut)) {
        returned.update(key(t.itemName), (v) => v + t.quantity.round(),
            ifAbsent: () => t.quantity.round());
      }
      int consume(RentalLot lot, int amount) {
        final used = amount < lot.count ? amount : lot.count;
        lot.count -= used;
        return amount - used;
      }

      var unmatched = 0;
      returned.forEach((name, amount) {
        var left = amount;
        for (final lot in loans.where((l) => key(l.item) == name)) {
          if (left > 0) left = consume(lot, left);
        }
        unmatched += left;
      });
      for (final lot in loans) {
        if (unmatched > 0) unmatched = consume(lot, unmatched);
      }

      // Merge lots of the same item, keeping the earliest deadline.
      final merged = <String, RentalLot>{};
      for (final lot in loans.where((l) => l.count > 0)) {
        final m = merged[key(lot.item)];
        if (m == null) {
          merged[key(lot.item)] = lot;
        } else {
          m.count += lot.count;
          final due = lot.due;
          if (due != null && (m.due == null || due.compareTo(m.due!) < 0)) {
            m.due = due;
          }
        }
      }
      return MapEntry(id, merged.values.toList());
    });
  }

  static const String _changeLogTable = '''
    CREATE TABLE change_log (
      id         INTEGER PRIMARY KEY AUTOINCREMENT,
      mode       TEXT NOT NULL,
      action     TEXT NOT NULL,
      detail     TEXT NOT NULL,
      created_at TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
    )
  ''';

  /// Edit and void history, newest first.
  Future<List<Map<String, Object?>>> getChangeLog(BusinessMode mode) async {
    final db = await database;
    return db.query('change_log',
        where: 'mode = ?', whereArgs: [mode.name], orderBy: 'id DESC');
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE customers (
        id                INTEGER PRIMARY KEY AUTOINCREMENT,
        name              TEXT    NOT NULL,
        phone             TEXT,
        address           TEXT,
        mode              TEXT    NOT NULL,
        container_balance INTEGER NOT NULL DEFAULT 0,
        gallon_balance    INTEGER NOT NULL DEFAULT 0,
        debt              INTEGER NOT NULL DEFAULT 0,
        note              TEXT,
        created_at        TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
        updated_at        TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
      )
    ''');

    batch.execute('''
      CREATE TABLE transactions (
        id             INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id    INTEGER REFERENCES customers(id) ON DELETE SET NULL,
        mode           TEXT    NOT NULL,
        type           TEXT    NOT NULL CHECK (type IN ('penjualan', 'piutang', 'pelunasan', 'setor_tabung', 'retur_tabung')),
        item_name      TEXT    NOT NULL,
        quantity       REAL    NOT NULL DEFAULT 1,
        unit           TEXT    NOT NULL,
        unit_price     INTEGER NOT NULL,
        total_price    INTEGER NOT NULL,
        payment_method TEXT    CHECK (payment_method IN ('tunai', 'qris', 'transfer')),
        note           TEXT,
        due_at         TEXT,
        invoice_no     TEXT,
        cash_received  INTEGER,
        work_status    TEXT,
        preset_id      INTEGER,
        cost           INTEGER,
        stock_qty      REAL,
        created_at     TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
      )
    ''');

    batch.execute('''
      CREATE TABLE presets (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        mode        TEXT    NOT NULL,
        name        TEXT    NOT NULL,
        item_name   TEXT    NOT NULL,
        unit        TEXT    NOT NULL,
        unit_price  INTEGER NOT NULL,
        default_qty REAL    NOT NULL DEFAULT 1,
        is_active   INTEGER NOT NULL DEFAULT 1,
        image_path TEXT,
        cost_price  INTEGER NOT NULL DEFAULT 0,
        stock       REAL,
        sort_order  INTEGER NOT NULL DEFAULT 0,
        created_at  TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
      )
    ''');

    batch.execute(
        'CREATE INDEX idx_customers_mode ON customers (mode)');
    batch.execute(
        'CREATE INDEX idx_tx_mode_created ON transactions (mode, created_at)');
    batch.execute(
        'CREATE INDEX idx_tx_customer ON transactions (customer_id)');
    batch.execute(
        'CREATE INDEX idx_presets_mode ON presets (mode, sort_order)');

    batch.execute(_changeLogTable);
    batch.execute(_invoiceTable);
    batch.execute(_cashTable);

    await batch.commit(noResult: true);
    await _seedPresets(db);
  }

  /// Additive migrations only (AGENTS.md §2.3). Version 1 has nothing to
  /// migrate yet; future branches look like:
  ///
  ///     if (oldVersion < 2) {
  ///       await db.execute('ALTER TABLE customers ADD COLUMN email TEXT');
  ///     }
  Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) await db.execute(_changeLogTable);
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE customers '
          'ADD COLUMN gallon_balance INTEGER NOT NULL DEFAULT 0');
    }
    if (oldVersion < 4) {
      await _dropModeChecks(db);
    }
    if (oldVersion < 5) {
      await db.execute('ALTER TABLE transactions ADD COLUMN due_at TEXT');
    }
    if (oldVersion < 7) await _seedPresets(db);
    if (oldVersion < 9) await db.execute(_cashTable);
    if (oldVersion < 8) {
      await db.execute('ALTER TABLE transactions ADD COLUMN invoice_no TEXT');
      await db.execute('ALTER TABLE presets ADD COLUMN image_path TEXT');
      await db.execute(_invoiceTable);
    }
    if (oldVersion < 10) {
      // Old rows stay NULL: past orders are not marked as unfinished.
      await db
          .execute('ALTER TABLE transactions ADD COLUMN cash_received INTEGER');
      await db.execute('ALTER TABLE transactions ADD COLUMN work_status TEXT');
    }
    if (oldVersion < 11) {
      await db.execute(
          'ALTER TABLE presets ADD COLUMN cost_price INTEGER NOT NULL DEFAULT 0');
      await db.execute('ALTER TABLE presets ADD COLUMN stock REAL');
      await db.execute('ALTER TABLE transactions ADD COLUMN preset_id INTEGER');
      await db.execute('ALTER TABLE transactions ADD COLUMN cost INTEGER');
      await db.execute('ALTER TABLE transactions ADD COLUMN stock_qty REAL');
    }
  }

  /// Closes the handle (mainly for tests).
  Future<void> close() async {
    final opened = _database;
    _database = null;
    await opened?.close();
  }

  // ---------------------------------------------------------------------------
  // Customers
  // ---------------------------------------------------------------------------

  /// Inserts a customer; returns the new row id.
  Future<int> insertCustomer(Customer customer) async {
    final db = await database;
    return db.insert('customers', customer.toMap());
  }

  /// Returns one customer by id, or `null` when not found.
  Future<Customer?> getCustomer(int id) async {
    final db = await database;
    final rows = await db.query(
      'customers',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Customer.fromMap(rows.first);
  }

  /// Lists customers, optionally filtered by [mode] and free-text [search]
  /// (name or phone). Sorted by name.
  Future<List<Customer>> getCustomers({
    BusinessMode? mode,
    String? search,
  }) async {
    final db = await database;
    final where = <String>[];
    final args = <Object?>[];

    if (mode != null) {
      where.add('mode = ?');
      args.add(mode.name);
    }
    final term = search?.trim() ?? '';
    if (term.isNotEmpty) {
      where.add('(name LIKE ? OR phone LIKE ?)');
      args
        ..add('%$term%')
        ..add('%$term%');
    }

    final rows = await db.query(
      'customers',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(Customer.fromMap).toList();
  }

  /// Updates editable fields of an existing customer; returns affected rows.
  Future<int> updateCustomer(Customer customer) async {
    final id = customer.id;
    if (id == null) {
      throw ArgumentError('Customer must have an id to be updated');
    }
    final db = await database;
    return db.rawUpdate(
      '''
      UPDATE customers SET
        name = ?, phone = ?, address = ?, mode = ?,
        container_balance = ?, debt = ?, note = ?,
        updated_at = datetime('now', 'localtime')
      WHERE id = ?
      ''',
      [
        customer.name,
        customer.phone,
        customer.address,
        customer.mode.name,
        customer.containerBalance,
        customer.debt,
        customer.note,
        id,
      ],
    );
  }

  /// Updates contact fields only, so balances are never overwritten by a
  /// stale in-memory object.
  Future<void> updateCustomerContact(
    int id, {
    required String name,
    String? phone,
    String? address,
  }) async {
    final db = await database;
    await db.rawUpdate(
      "UPDATE customers SET name = ?, phone = ?, address = ?, "
      "updated_at = datetime('now', 'localtime') WHERE id = ?",
      [name, phone, address, id],
    );
  }

  /// Deletes a customer. Past transactions survive (`ON DELETE SET NULL`) so
  /// sales totals stay correct; the customer name is kept in the note.
  Future<void> deleteCustomer(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.rawUpdate(
        "UPDATE transactions SET note = "
        "CASE WHEN note IS NULL OR note = '' THEN '' ELSE note || ' | ' END "
        "|| (SELECT name FROM customers WHERE id = ?) WHERE customer_id = ?",
        [id, id],
      );
      await txn.delete('customers', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---------------------------------------------------------------------------
  // Transactions
  // ---------------------------------------------------------------------------

  /// Inserts a transaction and applies its side effects in the same SQLite
  /// transaction (SPEC.md §3.3):
  /// - `piutang`      -> customer `debt` += total_price
  /// - `pelunasan`    -> customer `debt` -= total_price (floor 0)
  /// - `setor_tabung` -> customer `container_balance` += quantity
  /// - `retur_tabung` -> customer `container_balance` -= quantity (floor 0)
  ///
  /// Non-sale types require [Transaction.customerId]; otherwise an
  /// [ArgumentError] is thrown and nothing is written.
  Future<int> insertTransaction(
    Transaction tx, {
    Customer? newCustomer,
    List<Transaction> extras = const [],
    int downPayment = 0,
  }) async {
    final db = await database;
    return db.transaction((txn) async {
      // A new customer is created in the same SQLite transaction, so a failed
      // save never leaves an orphan customer behind.
      final customerId = newCustomer != null
          ? await txn.insert('customers', newCustomer.toMap())
          : tx.customerId;

      if (customerId == null && tx.type != TransactionType.sale) {
        throw ArgumentError(
          'Transaction type "${tx.type.value}" requires a customer',
        );
      }

      if (tx.type == TransactionType.repayment ||
          tx.type == TransactionType.containerOut) {
        final rows = await txn.query('customers',
            columns: ['debt', tx.balanceColumn],
            where: 'id = ?',
            whereArgs: [customerId]);
        if (rows.isEmpty) throw BalanceException();
        final exceeds = tx.type == TransactionType.repayment
            ? tx.totalPrice > (rows.first['debt'] as int)
            : tx.quantity.round() > (rows.first[tx.balanceColumn] as int);
        if (exceeds) throw BalanceException();
      }

      // Rows saved together share one timestamp so a receipt can group them.
      final now = _formatDateTime(DateTime.now());
      final invoice = tx.type == TransactionType.sale ||
              tx.type == TransactionType.credit ||
              tx.type == TransactionType.containerIn
          ? await _nextInvoice(txn)
          : null;
      Future<int> add(Transaction row) async => txn.insert(
          'transactions',
          row.toMap()
            ..addAll(await _takeFromPreset(txn, row))
            ..['customer_id'] = customerId
            ..['created_at'] = now
            ..['invoice_no'] = invoice
            ..['work_status'] = row.mode.tracksWorkStatus &&
                    (row.type == TransactionType.sale ||
                        row.type == TransactionType.credit)
                ? Transaction.statusInProgress
                : null);

      final id = await add(tx);
      var extraDebt = 0;
      for (final row in extras) {
        await add(row);
        extraDebt += row.unpaidAmount;
      }
      if (customerId == null) return id;

      if (downPayment > 0 && tx.type == TransactionType.credit) {
        await add(Transaction(
          mode: tx.mode,
          type: TransactionType.repayment,
          itemName: AppLang.t('DP ${tx.itemName}', 'Down payment ${tx.itemName}'),
          quantity: 1,
          unit: 'kali',
          unitPrice: downPayment,
          totalPrice: downPayment,
          paymentMethod: PaymentMethod.cash,
        ));
        extraDebt -= downPayment;
      }
      if (extraDebt != 0) {
        await txn.rawUpdate('UPDATE customers SET debt = debt + ? WHERE id = ?',
            [extraDebt, customerId]);
      }

      switch (tx.type) {
        case TransactionType.credit:
          await txn.rawUpdate(
            "UPDATE customers SET debt = debt + ?, "
            "updated_at = datetime('now', 'localtime') WHERE id = ?",
            [tx.totalPrice, customerId],
          );
        case TransactionType.repayment:
          await txn.rawUpdate(
            "UPDATE customers SET debt = MAX(0, debt - ?), "
            "updated_at = datetime('now', 'localtime') WHERE id = ?",
            [tx.totalPrice, customerId],
          );
        case TransactionType.containerIn:
          final column = tx.balanceColumn;
          await txn.rawUpdate(
            "UPDATE customers SET $column = $column + ?, debt = debt + ?, "
            "updated_at = datetime('now', 'localtime') WHERE id = ?",
            [tx.quantity.round(), tx.unpaidAmount, customerId],
          );
        case TransactionType.containerOut:
          final column = tx.balanceColumn;
          await txn.rawUpdate(
            "UPDATE customers SET $column = MAX(0, $column - ?), "
            "updated_at = datetime('now', 'localtime') WHERE id = ?",
            [tx.quantity.round(), customerId],
          );
        case TransactionType.sale:
          break;
      }

      return id;
    });
  }

  /// Snapshots the cost of a sold line and takes it out of stock.
  Future<Map<String, Object?>> _takeFromPreset(
      DatabaseExecutor txn, Transaction row) async {
    if (row.presetId == null ||
        (row.type != TransactionType.sale &&
            row.type != TransactionType.credit)) {
      return const {};
    }
    final found = await txn.query('presets',
        columns: ['cost_price', 'stock'],
        where: 'id = ?',
        whereArgs: [row.presetId]);
    if (found.isEmpty) return const {};
    final costPrice = found.first['cost_price'] as int;
    final tracked = found.first['stock'] != null;
    if (tracked) await _moveStock(txn, row.presetId!, -row.quantity);
    return {
      if (costPrice > 0) 'cost': (costPrice * row.quantity).round(),
      if (tracked) 'stock_qty': row.quantity,
    };
  }

  /// Stock may go below zero: a sale is never blocked by an outdated count.
  Future<void> _moveStock(DatabaseExecutor txn, int presetId, double delta) =>
      txn.rawUpdate(
          'UPDATE presets SET stock = stock + ? '
          'WHERE id = ? AND stock IS NOT NULL',
          [delta, presetId]);

  /// Adds incoming goods; starts tracking a preset that had no count yet.
  Future<void> addStock(int presetId, double amount) async {
    final db = await database;
    await db.rawUpdate(
        'UPDATE presets SET stock = COALESCE(stock, 0) + ? WHERE id = ?',
        [amount, presetId]);
  }

  /// Per-day figures from [from] (all history when null), grouped by month
  /// when there are more than 31 days. [uncosted] counts sold lines with no
  /// cost price, which makes the profit look higher than it is.
  Future<({List<ProfitRow> rows, int uncosted})> getProfit(BusinessMode mode,
      {DateTime? from}) async {
    final db = await database;
    final since = from == null ? '' : _formatDateTime(from);
    final sold = await db.rawQuery(
        'SELECT substr(created_at, 1, 10) AS day, SUM(total_price) AS sales, '
        'SUM(COALESCE(cost, 0)) AS cost, SUM(cost IS NULL) AS uncosted '
        'FROM transactions WHERE mode = ? AND created_at >= ? AND '
        "(type IN ('penjualan', 'piutang') OR "
        "(type = 'setor_tabung' AND total_price > 0)) GROUP BY day",
        [mode.name, since]);
    final spent = await db.rawQuery(
        'SELECT substr(created_at, 1, 10) AS day, -SUM(amount) AS expense '
        'FROM cash_entries WHERE mode = ? AND amount < 0 AND created_at >= ? '
        'GROUP BY day',
        [mode.name, since]);
    final days = {for (final r in [...sold, ...spent]) r['day'] as String};
    final width = days.length > 31 ? 7 : 10;
    final keys = {for (final d in days) d.substring(0, width)}.toList()..sort();
    int sum(List<Map<String, Object?>> source, String key, String column) =>
        source
            .where((r) => (r['day'] as String).startsWith(key))
            .fold(0, (total, r) => total + (r[column] as int));
    return (
      rows: [
        for (final key in keys)
          (
            label: key,
            sales: sum(sold, key, 'sales'),
            cost: sum(sold, key, 'cost'),
            expense: sum(spent, key, 'expense'),
          ),
      ],
      uncosted: sold.fold(0, (total, r) => total + (r['uncosted'] as int)),
    );
  }

  /// Returns one transaction by id, or `null`.
  Future<Transaction?> getTransaction(int id) async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Transaction.fromMap(rows.first);
  }

  /// Lists transactions with optional filters, newest first.
  Future<List<Transaction>> getTransactions({
    BusinessMode? mode,
    TransactionType? type,
    int? customerId,
    DateTime? from,
    DateTime? to,
    String search = '',
    bool inProgressOnly = false,
    int limit = 200,
  }) async {
    final db = await database;
    final where = <String>[];
    final args = <Object?>[];

    if (mode != null) {
      where.add('mode = ?');
      args.add(mode.name);
    }
    if (type != null) {
      where.add('type = ?');
      args.add(type.value);
    }
    if (customerId != null) {
      where.add('customer_id = ?');
      args.add(customerId);
    }
    if (from != null) {
      where.add('created_at >= ?');
      args.add(_formatDateTime(from));
    }
    if (to != null) {
      where.add('created_at <= ?');
      args.add(_formatDateTime(to));
    }
    if (search.trim().isNotEmpty) {
      final like = _like(search);
      where.add(r"""(item_name LIKE ? ESCAPE '\' OR invoice_no LIKE ? ESCAPE '\'
          OR note LIKE ? ESCAPE '\' OR customer_id IN
          (SELECT id FROM customers WHERE name LIKE ? ESCAPE '\'))""");
      args.addAll([like, like, like, like]);
    }
    if (inProgressOnly) {
      where.add('work_status = ?');
      args.add(Transaction.statusInProgress);
    }

    final rows = await db.query(
      'transactions',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(Transaction.fromMap).toList();
  }

  /// Replaces an existing transaction row. Financial records are normally
  /// immutable; use this only to correct data-entry mistakes, and remember
  /// it does NOT recompute debt/container side effects.
  Future<int> updateTransaction(Transaction tx) async {
    final id = tx.id;
    if (id == null) {
      throw ArgumentError('Transaction must have an id to be updated');
    }
    final db = await database;
    return db.rawUpdate(
      '''
      UPDATE transactions SET
        customer_id = ?, mode = ?, type = ?, item_name = ?,
        quantity = ?, unit = ?, unit_price = ?, total_price = ?,
        payment_method = ?, note = ?
      WHERE id = ?
      ''',
      [
        tx.customerId,
        tx.mode.name,
        tx.type.value,
        tx.itemName,
        tx.quantity,
        tx.unit,
        tx.unitPrice,
        tx.totalPrice,
        tx.paymentMethod?.value,
        tx.note,
        id,
      ],
    );
  }

  /// Sum of total_price per type, computed by SQLite so it stays correct
  /// while the history list is only partly loaded.
  Future<Map<TransactionType, int>> getPeriodTotals(
    BusinessMode mode, {
    DateTime? from,
    DateTime? to,
  }) async {
    final db = await database;
    final where = ['mode = ?'];
    final args = <Object?>[mode.name];
    if (from != null) {
      where.add('created_at >= ?');
      args.add(_formatDateTime(from));
    }
    if (to != null) {
      where.add('created_at <= ?');
      args.add(_formatDateTime(to));
    }
    final rows = await db.rawQuery(
      'SELECT type, payment_method IS NULL AS unpaid, SUM(total_price) AS total '
      'FROM transactions WHERE ${where.join(' AND ')} GROUP BY type, unpaid',
      args,
    );
    final totals = <TransactionType, int>{};
    for (final r in rows) {
      var type = TransactionType.fromValue(r['type'] as String);
      // Rental fees count as sales: unpaid ones as credit.
      if (type == TransactionType.containerIn) {
        type = r['unpaid'] == 1 ? TransactionType.credit : TransactionType.sale;
      }
      totals[type] = (totals[type] ?? 0) + (r['total'] as int);
    }
    return totals;
  }

  /// Edits ([updated] given) or cancels ([updated] null) a transaction and
  /// corrects the customer's balances. The type must stay the same.
  Future<void> reviseTransaction(Transaction old,
      {Transaction? updated, bool allowRefund = false}) async {
    int debt(Transaction? t) => t == null
        ? 0
        : t.type == TransactionType.repayment
            ? -t.totalPrice
            : t.unpaidAmount;
    int tubes(Transaction? t) => t == null
        ? 0
        : t.type == TransactionType.containerIn
            ? t.quantity.round()
            : t.type == TransactionType.containerOut
                ? -t.quantity.round()
                : 0;

    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('customers',
          columns: ['debt', old.balanceColumn],
          where: 'id = ?',
          whereArgs: [old.customerId]);
      if (rows.isNotEmpty) {
        var newDebt = (rows.first['debt'] as int) - debt(old) + debt(updated);
        var newTubes = (rows.first[old.balanceColumn] as int) -
            tubes(old) +
            tubes(updated);
        final money = newDebt < 0 ? -newDebt : 0;
        final count = newTubes < 0 ? -newTubes : 0;
        if (money > 0 || count > 0) {
          // Only undoing a credit sale or a container loan can be settled
          // by handing something back.
          if ((money > 0 &&
                  old.type != TransactionType.credit &&
                  old.type != TransactionType.containerIn) ||
              (count > 0 && old.type != TransactionType.containerIn)) {
            throw BalanceException();
          }
          if (!allowRefund) throw RefundRequired(money, count);
          if (money > 0 && count > 0) {
            await txn.insert(
                'transactions',
                Transaction(
                  customerId: old.customerId,
                  mode: old.mode,
                  type: TransactionType.containerOut,
                  itemName: old.mode == BusinessMode.rental
                      ? old.itemName
                      : AppLang.t('Koreksi pinjaman', 'Loan correction'),
                  quantity: -count.toDouble(),
                  unit: old.unit,
                  unitPrice: 0,
                  totalPrice: 0,
                ).toMap());
          }
          await txn.insert(
              'transactions',
              Transaction(
                customerId: old.customerId,
                mode: old.mode,
                type: money > 0
                    ? TransactionType.repayment
                    : TransactionType.containerOut,
                itemName: money > 0
                    ? AppLang.t('Pengembalian uang', 'Refund')
                    : old.mode == BusinessMode.rental
                        ? old.itemName
                        : AppLang.t('Koreksi pinjaman', 'Loan correction'),
                quantity: money > 0 ? 1 : -count.toDouble(),
                unit: money > 0 ? 'kali' : old.unit,
                unitPrice: -money,
                totalPrice: -money,
                paymentMethod: money > 0 ? PaymentMethod.cash : null,
              ).toMap());
          newDebt += money;
          newTubes += count;
        }
        await txn.update(
            'customers', {'debt': newDebt, old.balanceColumn: newTubes},
            where: 'id = ?', whereArgs: [old.customerId]);
      }
      String describe(Transaction t) =>
          '${t.type.label}: ${t.itemName}, ${t.quantity} ${t.unit}, ${formatRupiah(t.totalPrice)}'
          '${t.dueAt == null ? '' : ', ${AppLang.t('tempo', 'due')} ${t.dueAt}'}';
      await txn.insert('change_log', {
        'mode': old.mode.name,
        'action': updated == null ? 'void' : 'edit',
        'detail': updated == null
            ? '${describe(old)} (${old.createdAt})'
            : '${describe(old)} -> ${describe(updated)}',
      });
      // Give back (or take) the difference in stock and rescale the cost.
      final stored = await txn.query('transactions',
          columns: ['preset_id', 'quantity', 'cost', 'stock_qty'],
          where: 'id = ?',
          whereArgs: [old.id]);
      final adjusted = <String, Object?>{};
      if (stored.isNotEmpty) {
        final presetId = stored.first['preset_id'] as int?;
        final before = (stored.first['quantity'] as num).toDouble();
        final after = updated?.quantity ?? 0;
        final taken = (stored.first['stock_qty'] as num?)?.toDouble();
        final cost = stored.first['cost'] as int?;
        if (presetId != null && taken != null) {
          await _moveStock(txn, presetId, taken - after);
          adjusted['stock_qty'] = after;
        }
        if (cost != null && before > 0) {
          adjusted['cost'] = (cost * after / before).round();
        }
      }
      if (updated == null) {
        await txn.delete('transactions', where: 'id = ?', whereArgs: [old.id]);
      } else {
        await txn.update('transactions', updated.toMap()..addAll(adjusted),
            where: 'id = ?', whereArgs: [old.id]);
      }
      // The total changed, so the recorded cash and change no longer apply.
      if (old.invoiceNo != null) {
        await txn.update('transactions', {'cash_received': null},
            where: 'invoice_no = ?', whereArgs: [old.invoiceNo]);
      }
    });
  }

  /// Marks every order line saved on one receipt as in progress or done.
  Future<void> setWorkStatus(Transaction tx, String status) async {
    final db = await database;
    await db.update(
      'transactions',
      {'work_status': status},
      where: tx.invoiceNo == null
          ? 'id = ?'
          : 'invoice_no = ? AND work_status IS NOT NULL',
      whereArgs: [tx.invoiceNo ?? tx.id],
    );
  }

  /// Escapes LIKE wildcards so the typed text is matched literally.
  static String _like(String term) =>
      '%${term.trim().replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}')}%';

  /// Customers in [mode] whose name, phone, address, item or receipt number
  /// contains [term].
  Future<Set<int>> searchCustomerIds(BusinessMode mode, String term) async {
    final db = await database;
    final like = _like(term);
    final rows = await db.rawQuery(r"""
      SELECT id FROM customers WHERE mode = ? AND (name LIKE ? ESCAPE '\'
        OR phone LIKE ? ESCAPE '\' OR address LIKE ? ESCAPE '\')
      UNION
      SELECT customer_id FROM transactions
      WHERE mode = ? AND customer_id IS NOT NULL
        AND (item_name LIKE ? ESCAPE '\' OR invoice_no LIKE ? ESCAPE '\')
    """, [mode.name, like, like, like, mode.name, like, like]);
    return {for (final r in rows) r.values.first as int};
  }

  // ---------------------------------------------------------------------------
  // Backup and restore
  // ---------------------------------------------------------------------------

  int get schemaVersion => _databaseVersion;

  /// Parents before children, so foreign keys hold while restoring.
  static const List<String> backupTables = [
    'customers',
    'transactions',
    'presets',
    'change_log',
    'invoice_seq',
    'cash_entries',
  ];

  /// A consistent snapshot of every table.
  Future<Map<String, List<Map<String, Object?>>>> exportTables() async {
    final db = await database;
    return db.transaction((txn) async => {
          for (final table in backupTables) table: await txn.query(table),
        });
  }

  /// Replaces all data with [tables] in one transaction: any bad row rolls
  /// everything back and the current data stays as it was.
  Future<void> importTables(Map<String, List<Map<String, Object?>>> tables) async {
    final db = await database;
    await db.transaction((txn) async {
      // Receipt numbers issued after the backup must never be reused.
      final issued = await txn.query('invoice_seq');
      for (final table in backupTables.reversed) {
        await txn.delete(table);
      }
      for (final table in backupTables) {
        for (final row in tables[table]!) {
          await txn.insert(table, row);
        }
      }
      for (final row in issued) {
        await txn.rawInsert(
            'INSERT OR IGNORE INTO invoice_seq (day, seq) VALUES (?, 0)',
            [row['day']]);
        await txn.rawUpdate(
            'UPDATE invoice_seq SET seq = MAX(seq, ?) WHERE day = ?',
            [row['seq'], row['day']]);
      }
    });
  }

  /// Deletes a transaction row. This does NOT reverse debt or container
  /// side effects; use only to remove rows that never touched a customer
  /// balance (e.g. a plain `penjualan` entered by mistake).
  Future<int> deleteTransaction(int id) async {
    final db = await database;
    return db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------------------------------------------------------------------
  // Presets
  // ---------------------------------------------------------------------------

  /// Inserts a preset; returns the new row id.
  Future<int> insertPreset(Preset preset) async {
    final db = await database;
    return db.insert('presets', preset.toMap());
  }

  /// Returns one preset by id, or `null`.
  Future<Preset?> getPreset(int id) async {
    final db = await database;
    final rows = await db.query(
      'presets',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Preset.fromMap(rows.first);
  }

  /// Lists presets, optionally filtered by [mode], ordered by [Preset.sortOrder].
  /// By default only active presets are returned.
  Future<List<Preset>> getPresets({
    BusinessMode? mode,
    bool activeOnly = true,
  }) async {
    final db = await database;
    final where = <String>[];
    final args = <Object?>[];

    if (mode != null) {
      where.add('mode = ?');
      args.add(mode.name);
    }
    if (activeOnly) {
      where.add('is_active = 1');
    }

    final rows = await db.query(
      'presets',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(Preset.fromMap).toList();
  }

  /// Updates an existing preset; returns affected rows.
  Future<int> updatePreset(Preset preset) async {
    final id = preset.id;
    if (id == null) {
      throw ArgumentError('Preset must have an id to be updated');
    }
    final db = await database;
    return db.rawUpdate(
      '''
      UPDATE presets SET
        mode = ?, name = ?, item_name = ?, unit = ?,
        unit_price = ?, default_qty = ?, is_active = ?, sort_order = ?,
        image_path = ?, cost_price = ?, stock = ?
      WHERE id = ?
      ''',
      [
        preset.mode.name,
        preset.name,
        preset.itemName,
        preset.unit,
        preset.unitPrice,
        preset.defaultQty,
        preset.isActive ? 1 : 0,
        preset.sortOrder,
        preset.imagePath,
        preset.costPrice,
        preset.stock,
        id,
      ],
    );
  }

  /// Soft delete (SPEC.md §3.4): hides the preset instead of removing it, so
  /// historical transactions that copied its item name stay meaningful.
  Future<int> deletePreset(int id) async {
    final db = await database;
    return db.update(
      'presets',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------------------------------------------------------------------
  // Debt & galon/tabung lending bookkeeping
  // ---------------------------------------------------------------------------

  /// Customers with outstanding debt in [mode], largest debt first.
  /// Feeds the collection list (`due_list_screen`).
  Future<List<Customer>> getDebtors(BusinessMode mode) async {
    final db = await database;
    final rows = await db.query(
      'customers',
      where: 'mode = ? AND debt > 0',
      whereArgs: [mode.name],
      orderBy: 'debt DESC',
    );
    return rows.map(Customer.fromMap).toList();
  }

  /// Total outstanding debt (whole IDR) across customers in [mode].
  Future<int> getTotalDebt(BusinessMode mode) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(debt), 0) AS total '
      'FROM customers WHERE mode = ? AND debt > 0',
      [mode.name],
    );
    return rows.first['total'] as int? ?? 0;
  }

  /// Customers who currently hold lent containers (galon/tabung) in [mode].
  Future<List<Customer>> getContainerLenders(BusinessMode mode) async {
    final db = await database;
    final rows = await db.query(
      'customers',
      where: 'mode = ? AND (container_balance > 0 OR gallon_balance > 0)',
      whereArgs: [mode.name],
      orderBy: 'container_balance DESC',
    );
    return rows.map(Customer.fromMap).toList();
  }

  /// Total containers (galon/tabung) currently lent out in [mode].
  Future<int> getLentContainerCount(BusinessMode mode) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(container_balance + gallon_balance), 0) AS total '
      'FROM customers WHERE mode = ?',
      [mode.name],
    );
    return rows.first['total'] as int? ?? 0;
  }

  /// Totals for [day] in [mode], used by the home screen (SPEC.md §4).
  Future<DailySummary> getDailySummary(BusinessMode mode, DateTime day) async {
    final db = await database;
    final startOfDay = DateTime(day.year, day.month, day.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));

    final rows = await db.query(
      'transactions',
      columns: ['type', 'total_price', 'payment_method', 'unit', 'quantity'],
      where: 'mode = ? AND created_at >= ? AND created_at < ?',
      whereArgs: [
        mode.name,
        _formatDateTime(startOfDay),
        _formatDateTime(endOfDay),
      ],
    );

    var salesCount = 0;
    var salesTotal = 0;
    var collected = 0;
    var debtAdded = 0;
    var serviceCount = 0;
    final countedUnit = mode == BusinessMode.pangkas
        ? 'kepala'
        : mode == BusinessMode.steam
            ? 'unit'
            : null;
    for (final row in rows) {
      if (row['unit'] == countedUnit) {
        serviceCount += (row['quantity'] as num).round();
      }
      final type = TransactionType.fromValue(row['type'] as String);
      final amount = row['total_price'] as int;
      switch (type) {
        case TransactionType.sale:
        case TransactionType.credit:
          salesCount += 1;
          salesTotal += amount;
          if (type == TransactionType.credit) {
            debtAdded += amount;
          }
        case TransactionType.repayment:
          collected += amount;
        case TransactionType.containerIn:
          if (amount > 0) {
            salesCount += 1;
            salesTotal += amount;
            if (row['payment_method'] == null) debtAdded += amount;
          }
        case TransactionType.containerOut:
          break;
      }
    }

    final profit = await getProfit(mode, from: startOfDay);

    return DailySummary(
      netProfit: profit.rows
          .fold(0, (sum, r) => sum + r.sales - r.cost - r.expense),
      salesCount: salesCount,
      salesTotal: salesTotal,
      collected: collected,
      debtAdded: debtAdded,
      debtOutstanding: await getTotalDebt(mode),
      containersLent: await getLentContainerCount(mode),
      serviceCount: serviceCount,
    );
  }

  /// Formats a [DateTime] into the storage format used by the SQLite
  /// defaults: `yyyy-MM-dd HH:mm:ss` in local time.
  String _formatDateTime(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year.toString().padLeft(4, '0')}-'
        '${two(value.month)}-${two(value.day)} '
        '${two(value.hour)}:${two(value.minute)}:${two(value.second)}';
  }
}