import 'detail_sheets.dart';
import '../utils/app_lang.dart';
import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/transaction.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_helper.dart';
import 'due_list_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.mode,
    required this.onSwitchMode,
  });

  final BusinessMode mode;
  final VoidCallback onSwitchMode;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _reloadToken = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openAddTransaction() async {
    final result = await Navigator.pushNamed(
      context,
      '/add-transaction',
      arguments: widget.mode,
    );
    if (!mounted) return;
    if (result == true) {
      setState(() => _reloadToken += 1);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transaksi tersimpan')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Kasir saja • ${widget.mode.label}'),
        actions: [
          TextButton.icon(
            onPressed: widget.onSwitchMode,
            icon: const Icon(Icons.swap_horiz),
            label: const Text('Ganti Mode'),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard_outlined), text: 'Ringkasan'),
            Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Riwayat'),
            Tab(icon: Icon(Icons.people_outline), text: 'Pelanggan'),
            Tab(icon: Icon(Icons.savings_outlined), text: 'Piutang'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddTransaction,
        icon: const Icon(Icons.add),
        label: const Text('Transaksi'),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _SummaryTab(mode: widget.mode, token: _reloadToken),
          _HistoryTab(mode: widget.mode, token: _reloadToken),
          _CustomersTab(mode: widget.mode, token: _reloadToken, onChanged: () => setState(() => _reloadToken += 1)),
          KeyedSubtree(
            key: ValueKey('due_${widget.mode.name}_$_reloadToken'),
            child: DueListScreen(mode: widget.mode, onDataChanged: () => setState(() => _reloadToken += 1)),
          ),
        ],
      ),
    );
  }
}

class _SummaryTab extends StatefulWidget {
  const _SummaryTab({required this.mode, required this.token});

  final BusinessMode mode;
  final int token;

  @override
  State<_SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<_SummaryTab> {
  late Future<DailySummary> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(_SummaryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _future = _load();
    }
  }

  Future<DailySummary> _load() =>
      DatabaseHelper.instance.getDailySummary(widget.mode, DateTime.now());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DailySummary>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text('Gagal memuat ringkasan: ${snapshot.error}'),
          );
        }
        final summary = snapshot.data;
        if (summary == null) {
          return const Center(child: Text('Tidak ada data.'));
        }
        return _SummaryContent(mode: widget.mode, summary: summary);
      },
    );
  }
}

class _SummaryContent extends StatelessWidget {
  const _SummaryContent({required this.mode, required this.summary});

  final BusinessMode mode;
  final DailySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cards = <Widget>[
      _StatCard(
        icon: Icons.point_of_sale_outlined,
        label: 'Penjualan hari ini',
        value: formatRupiah(summary.salesTotal),
        caption: '${summary.salesCount} transaksi',
        color: theme.colorScheme.primary,
      ),
      _StatCard(
        icon: Icons.payments_outlined,
        label: 'Cicilan masuk hari ini',
        value: formatRupiah(summary.collected),
        caption: AppLang.t('pelunasan utang', 'debt payments'),
        color: Colors.green,
      ),
      _StatCard(
        icon: Icons.savings_outlined,
        label: 'Total piutang',
        value: formatRupiah(summary.debtOutstanding),
        caption: 'baru hari ini ${formatRupiah(summary.debtAdded)}',
        color: Colors.deepOrange,
      ),
      if (mode == BusinessMode.galon)
        _StatCard(
          icon: Icons.inventory_2_outlined,
          label: 'Galon/tabung dipinjam',
          value: '${summary.containersLent} unit',
          caption: AppLang.t('belum dikembalikan', 'not yet returned'),
          color: theme.colorScheme.tertiary,
        ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        Text(
          'Hari ini • ${formatDate(DateTime.now())}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.8,
          children: cards,
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.caption,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final String caption;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: Riwayat transaksi
// ---------------------------------------------------------------------------

class _HistoryTab extends StatefulWidget {
  const _HistoryTab({required this.mode, required this.token});

  final BusinessMode mode;
  final int token;

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  late Future<List<Transaction>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(_HistoryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _future = _load();
    }
  }

  Future<List<Transaction>> _load() =>
      DatabaseHelper.instance.getTransactions(mode: widget.mode, limit: 50);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Transaction>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text('Gagal memuat riwayat: ${snapshot.error}'),
          );
        }
        final items = snapshot.data ?? const <Transaction>[];
        if (items.isEmpty) {
          return const _EmptyState(
            message:
                'Belum ada transaksi.\nTekan tombol "Transaksi" untuk menambah.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 88),
          itemCount: items.length,
          separatorBuilder: (context, index) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final tx = items[index];
            final date = parseStoredDateTime(tx.createdAt);
            final datePart = date == null ? '' : ' • ${formatDateTime(date)}';
            return ListTile(
              onTap: () async { final custs = await DatabaseHelper.instance.getCustomers(mode: widget.mode); final matched = custs.where((c) => c.id == tx.customerId).firstOrNull; if (context.mounted) { showTransactionDetailSheet(context, tx: tx, customer: matched); } },
              leading: CircleAvatar(
                child: Icon(_iconFor(tx.type), size: 20),
              ),
              title: Text(tx.itemName),
              subtitle: Text(
                '${tx.type.label} • ${formatQuantity(tx.quantity)} '
                '${tx.unit}$datePart',
              ),
              trailing: Text(
                tx.totalPrice > 0 ? formatRupiah(tx.totalPrice) : '—',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            );
          },
        );
      },
    );
  }
}

IconData _iconFor(TransactionType type) {
  switch (type) {
    case TransactionType.sale:
      return Icons.point_of_sale_outlined;
    case TransactionType.credit:
      return Icons.receipt_long;
    case TransactionType.repayment:
      return Icons.payments_outlined;
    case TransactionType.containerIn:
      return Icons.inventory_2_outlined;
    case TransactionType.containerOut:
      return Icons.remove_shopping_cart_outlined;
  }
}

class _CustomersTab extends StatefulWidget {
  const _CustomersTab({required this.mode, required this.token, required this.onChanged});

  final BusinessMode mode;
  final int token;
  final VoidCallback onChanged;

  @override
  State<_CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends State<_CustomersTab> {
  late Future<List<Customer>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(_CustomersTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _future = _load();
    }
  }

  Future<List<Customer>> _load() =>
      DatabaseHelper.instance.getCustomers(mode: widget.mode);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Customer>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text('Gagal memuat pelanggan: ${snapshot.error}'),
          );
        }
        final customers = snapshot.data ?? const <Customer>[];
        if (customers.isEmpty) {
          return const _EmptyState(
            message: 'Belum ada pelanggan untuk mode ini.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 88),
          itemCount: customers.length,
          separatorBuilder: (context, index) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final customer = customers[index];
            final subtitleParts = [
              if (customer.phone != null && customer.phone!.isNotEmpty)
                customer.phone!,
              if (customer.address != null && customer.address!.isNotEmpty)
                customer.address!,
            ];
            return ListTile(
              leading: CircleAvatar(child: Text(_initials(customer.name))),
              title: Text(customer.name),
              subtitle: subtitleParts.isEmpty
                  ? null
                  : Text(subtitleParts.join(' • ')),
              onTap: () => showCustomerDetailSheet(context, customer: customer, mode: widget.mode, onUpdated: widget.onChanged),
              trailing: _CustomerBadges(customer: customer),
            );
          },
        );
      },
    );
  }
}

String _initials(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '?';
  final parts = trimmed.split(RegExp(r'\s+'));
  final first = parts.first.substring(0, 1);
  final last = parts.length > 1 ? parts.last.substring(0, 1) : '';
  return (first + last).toUpperCase();
}

class _CustomerBadges extends StatelessWidget {
  const _CustomerBadges({required this.customer});

  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badges = <Widget>[];
    if (customer.hasDebt) {
      badges.add(
        _Badge(
          text: 'Utang ${formatRupiah(customer.debt)}',
          color: theme.colorScheme.errorContainer,
          textColor: theme.colorScheme.onErrorContainer,
        ),
      );
    }
    if (customer.hasLentContainers) {
      badges.add(
        _Badge(
          text: '${customer.containerBalance} tabung',
          color: theme.colorScheme.tertiaryContainer,
          textColor: theme.colorScheme.onTertiaryContainer,
        ),
      );
    }
    if (badges.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final badge in badges) ...[
          badge,
          const SizedBox(height: 4),
        ],
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.color,
    required this.textColor,
  });

  final String text;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: textColor,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ),
    );
  }
}