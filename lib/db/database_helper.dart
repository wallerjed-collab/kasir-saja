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

/// Aggregated figures for one day in one mode (home screen summary).
///
/// Money fields are whole IDR; [salesCount] counts rows of type
/// `penjualan` and `piutang` only.
class DailySummary {
  const DailySummary({
    required this.salesCount,
    required this.salesTotal,
    required this.collected,
    required this.debtAdded,
    required this.debtOutstanding,
    required this.containersLent,
  });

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
}

/// SQLite data layer for Kasir saja (SPEC.md §3).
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
  static const int _databaseVersion = 3;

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
    return openDatabase(
      path,
      version: _databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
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
        mode              TEXT    NOT NULL CHECK (mode IN ('galon', 'laundry', 'katering')),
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
        mode           TEXT    NOT NULL CHECK (mode IN ('galon', 'laundry', 'katering')),
        type           TEXT    NOT NULL CHECK (type IN ('penjualan', 'piutang', 'pelunasan', 'setor_tabung', 'retur_tabung')),
        item_name      TEXT    NOT NULL,
        quantity       REAL    NOT NULL DEFAULT 1,
        unit           TEXT    NOT NULL,
        unit_price     INTEGER NOT NULL,
        total_price    INTEGER NOT NULL,
        payment_method TEXT    CHECK (payment_method IN ('tunai', 'qris', 'transfer')),
        note           TEXT,
        created_at     TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
      )
    ''');

    batch.execute('''
      CREATE TABLE presets (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        mode        TEXT    NOT NULL CHECK (mode IN ('galon', 'laundry', 'katering')),
        name        TEXT    NOT NULL,
        item_name   TEXT    NOT NULL,
        unit        TEXT    NOT NULL,
        unit_price  INTEGER NOT NULL,
        default_qty REAL    NOT NULL DEFAULT 1,
        is_active   INTEGER NOT NULL DEFAULT 1,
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

    // Default price presets (SPEC.md §3.6), inserted once on first install.
    batch.execute('''
      INSERT INTO presets (mode, name, item_name, unit, unit_price, default_qty, sort_order) VALUES
        ('galon',    'Galon 19L Isi Ulang', 'Air Galon 19L',        'galon',  6000,  1,  1),
        ('galon',    'Gas 3 kg',            'Gas 3kg',              'tabung', 20000, 1,  2),
        ('laundry',  'Laundry Reguler',     'Jasa Laundry Reguler', 'kg',     8000,  1,  1),
        ('laundry',  'Laundry Ekspres',     'Jasa Laundry Ekspres', 'kg',     12000, 1, 2),
        ('katering', 'Paket Nasi + Lauk',   'Paket Nasi+Lauk',      'porsi', 15000,  1,  1),
        ('katering', 'Nasi Box Harian',     'Nasi Box',             'porsi', 12000, 10, 2)
    ''');

    batch.execute(_changeLogTable);

    await batch.commit(noResult: true);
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
  Future<int> insertTransaction(Transaction tx, {Customer? newCustomer}) async {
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

      final id = await txn.insert(
          'transactions', tx.toMap()..['customer_id'] = customerId);
      if (customerId == null) return id;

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
                  itemName: AppLang.t('Koreksi pinjaman', 'Loan correction'),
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
          '${t.type.label}: ${t.itemName}, ${t.quantity} ${t.unit}, Rp ${t.totalPrice}';
      await txn.insert('change_log', {
        'mode': old.mode.name,
        'action': updated == null ? 'void' : 'edit',
        'detail': updated == null
            ? '${describe(old)} (${old.createdAt})'
            : '${describe(old)} -> ${describe(updated)}',
      });
      if (updated == null) {
        await txn.delete('transactions', where: 'id = ?', whereArgs: [old.id]);
      } else {
        await txn.update('transactions', updated.toMap(),
            where: 'id = ?', whereArgs: [old.id]);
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
        unit_price = ?, default_qty = ?, is_active = ?, sort_order = ?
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
      columns: ['type', 'total_price', 'payment_method'],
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
    for (final row in rows) {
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

    return DailySummary(
      salesCount: salesCount,
      salesTotal: salesTotal,
      collected: collected,
      debtAdded: debtAdded,
      debtOutstanding: await getTotalDebt(mode),
      containersLent: await getLentContainerCount(mode),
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