// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'detail_sheets.dart';
import '../utils/app_lang.dart';
import '../utils/shop_profile.dart';
import 'profile_screen.dart';
import 'info_tab.dart';
import 'cash_screen.dart';
import 'receipt_screen.dart';
import '../utils/exit_dialog.dart';
import '../utils/report_pdf.dart';
import '../utils/search_field.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../models/transaction.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_helper.dart';
import 'due_list_screen.dart';
import 'profit_screen.dart';
import 'summary_detail_screen.dart';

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
    _tabController = TabController(length: 5, vsync: this);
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
        SnackBar(content: Text(AppLang.t('Transaksi tersimpan', 'Transaction saved'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) confirmExit(context);
      },
      child: Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ShopProfile.name, overflow: TextOverflow.ellipsis),
            Text(widget.mode.label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: AppLang.t('Pengaturan Toko', 'Shop Settings'),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (ctx) => BusinessProfileScreen(onDone: () => Navigator.pop(ctx)),
                ),
              );
              if (mounted) setState(() {});
            },
          ),
          IconButton(
            onPressed: widget.onSwitchMode,
            icon: const Icon(Icons.swap_horiz),
            tooltip: AppLang.t('Ganti Mode', 'Switch Mode'),
          ),
          TextButton(
            onPressed: AppLang.toggle,
            child: Text(AppLang.isEn ? 'ID' : 'EN'),
          ),
        ],
        bottom: TabBar(
          isScrollable: MediaQuery.sizeOf(context).width < 600,
          controller: _tabController,
          tabs: [
            Tab(icon: const Icon(Icons.dashboard_outlined), text: AppLang.t('Ringkasan', 'Summary')),
            Tab(icon: const Icon(Icons.receipt_long_outlined), text: AppLang.t('Riwayat', 'History')),
            Tab(icon: const Icon(Icons.people_outline), text: AppLang.t('Pelanggan', 'Customers')),
            Tab(icon: const Icon(Icons.savings_outlined), text: AppLang.t('Piutang', 'Receivables')),
            const Tab(icon: Icon(Icons.info_outline), text: 'Info & Support'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddTransaction,
        icon: const Icon(Icons.add),
        label: Text(AppLang.t('Transaksi', 'Transaction')),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _SummaryTab(mode: widget.mode, token: _reloadToken),
          _HistoryTab(mode: widget.mode, token: _reloadToken, onChanged: () => setState(() => _reloadToken += 1)),
          _CustomersTab(mode: widget.mode, token: _reloadToken, onChanged: () => setState(() => _reloadToken += 1)),
          DueListScreen(
            mode: widget.mode,
            token: _reloadToken,
            onDataChanged: () => setState(() => _reloadToken += 1),
          ),
          const InfoTab(),
        ],
      ),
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
            child: Text(AppLang.t('Gagal memuat ringkasan: ${snapshot.error}', 'Failed to load summary: ${snapshot.error}')),
          );
        }
        final summary = snapshot.data;
        if (summary == null) {
          return Center(child: Text(AppLang.t('Tidak ada data.', 'No data.')));
        }
        return _SummaryContent(
          mode: widget.mode,
          summary: summary,
          onRefresh: () {
            if (mounted) setState(() => _future = _load());
          },
        );
      },
    );
  }
}

class _SummaryContent extends StatelessWidget {
  const _SummaryContent(
      {required this.mode, required this.summary, required this.onRefresh});

  final VoidCallback onRefresh;

  final BusinessMode mode;
  final DailySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void open(SummaryDetail kind) => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => SummaryDetailScreen(mode: mode, kind: kind),
          ),
        );
    final cards = <Widget>[
      _StatCard(
        icon: Icons.point_of_sale_outlined,
        label: mode == BusinessMode.sekolah
            ? AppLang.t('Administrasi Hari Ini', 'Fees Today')
            : AppLang.t('Penjualan hari ini', 'Sales today'),
        onTap: () => open(SummaryDetail.sales),
        value: formatRupiah(summary.salesTotal),
        caption: AppLang.t('${summary.salesCount} transaksi', '${summary.salesCount} transaction(s)'),
        color: theme.colorScheme.primary,
      ),
      _StatCard(
        icon: Icons.payments_outlined,
        label: AppLang.t('Utang dibayar hari ini', 'Debt paid today'),
        onTap: () => open(SummaryDetail.paid),
        value: formatRupiah(summary.collected),
        caption: AppLang.t('pelunasan utang', 'debt payments'),
        color: Colors.green,
      ),
      _StatCard(
        icon: Icons.savings_outlined,
        label: AppLang.t('Total piutang', 'Total receivables'),
        onTap: () => open(SummaryDetail.receivable),
        value: formatRupiah(summary.debtOutstanding),
        caption: AppLang.t('ketuk untuk daftar berutang', 'tap to see who owes'),
        color: Colors.deepOrange,
      ),
      _StatCard(
        icon: Icons.trending_up,
        label: AppLang.t('Estimasi Laba Bersih', 'Estimated Net Profit'),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => ProfitScreen(mode: mode)),
          );
          onRefresh();
        },
        value: formatRupiah(summary.netProfit),
        caption: AppLang.t('hari ini, ketuk untuk rincian', 'today, tap for details'),
        color: Colors.teal,
      ),
      if (mode == BusinessMode.pangkas || mode == BusinessMode.steam)
        _StatCard(
          icon: Icons.groups_outlined,
          label: mode == BusinessMode.steam
              ? AppLang.t('Kendaraan hari ini', 'Vehicles today')
              : AppLang.t('Pelanggan hari ini', 'Customers today'),
          value: '${summary.serviceCount}',
          caption: mode == BusinessMode.steam
              ? AppLang.t('unit dicuci', 'washed')
              : AppLang.t('kepala dilayani', 'heads served'),
          color: theme.colorScheme.tertiary,
        ),
      if (mode.tracksLoans)
        _StatCard(
          icon: Icons.inventory_2_outlined,
          label: mode == BusinessMode.rental
              ? AppLang.t('Unit disewa', 'Units out')
              : AppLang.t('Galon/tabung dipinjam', 'Containers lent'),
          value: '${summary.containersLent} unit',
          caption: AppLang.t('belum dikembalikan', 'not yet returned'),
          color: theme.colorScheme.tertiary,
        ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        Text(
          '${AppLang.t('Hari ini', 'Today')} • ${formatDate(DateTime.now())}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        GridView(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: MediaQuery.sizeOf(context).width >= 900
                ? 4
                : MediaQuery.sizeOf(context).width >= 600
                    ? 3
                    : 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: MediaQuery.textScalerOf(context).scale(108),
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: cards,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.account_balance_wallet_outlined),
          label: Text(AppLang.t('Kas Kecil (Masuk & Keluar)', 'Petty Cash (In & Out)')),
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => CashScreen(mode: mode)),
            );
            onRefresh();
          },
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
    this.onTap,
  });

  final VoidCallback? onTap;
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
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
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
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: Riwayat transaksi
// ---------------------------------------------------------------------------

typedef _History = ({
  List<Transaction> items,
  Map<TransactionType, int> totals,
});

class _HistoryTab extends StatefulWidget {
  const _HistoryTab({required this.mode, required this.token, required this.onChanged});

  final BusinessMode mode;
  final int token;
  final VoidCallback onChanged;

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab>
    with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 100;

  late Future<_History> _future;
  String _filter = 'all';
  DateTimeRange? _range;
  int _limit = _pageSize;
  Transaction? _selected;
  String _search = '';
  bool _inProgressOnly = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _future = _restore();
  }

  /// Reads the last used filter; falls back to "all" if it cannot be read.
  Future<_History> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final start = DateTime.tryParse(prefs.getString('history_start') ?? '');
      final end = DateTime.tryParse(prefs.getString('history_end') ?? '');
      if (start != null && end != null) {
        _range = DateTimeRange(start: start, end: end);
      }
      final saved = prefs.getString('history_filter') ?? 'all';
      _filter = saved == 'custom' && _range == null ? 'all' : saved;
      if (mounted) setState(() {});
    } catch (_) {}
    return _load();
  }

  Future<void> _remember() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('history_filter', _filter);
      final range = _range;
      if (range != null) {
        await prefs.setString('history_start', range.start.toIso8601String());
        await prefs.setString('history_end', range.end.toIso8601String());
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(_HistoryTab oldWidget) {
    _selected = null;
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _future = _load();
    }
  }

  Future<_History> _load() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? from;
    DateTime? last;
    if (_filter == 'today') {
      from = today;
      last = today;
    } else if (_filter == 'week') {
      from = DateTime(now.year, now.month, now.day - 6);
      last = today;
    } else if (_filter == 'month') {
      from = DateTime(now.year, now.month);
      last = today;
    } else if (_filter == 'custom') {
      from = _range?.start;
      last = _range?.end;
    }
    final to = last == null
        ? null
        : DateTime(last.year, last.month, last.day, 23, 59, 59);
    final db = DatabaseHelper.instance;
    // One extra row tells us whether there is more to load.
    final items = await db.getTransactions(
        mode: widget.mode,
        from: from,
        to: to,
        search: _search,
        inProgressOnly: _inProgressOnly,
        limit: _limit + 1);
    final totals = await db.getPeriodTotals(widget.mode, from: from, to: to);
    return (items: items, totals: totals);
  }

  Future<void> _select(String filter) async {
    var range = _range;
    if (filter == 'custom') {
      range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
        initialDateRange: _range,
        helpText: AppLang.t('Pilih tanggal', 'Select dates'),
        saveText: AppLang.t('Pilih', 'Select'),
      );
      if (range == null || !mounted) return;
    }
    setState(() {
      _filter = filter;
      _range = range;
      _limit = _pageSize;
      _future = _load();
    });
    await _remember();
  }

  Widget _filterBar() {
    final range = _range;
    final options = {
      'all': AppLang.t('Semua', 'All'),
      'today': AppLang.t('Hari ini', 'Today'),
      'week': AppLang.t('7 hari', '7 days'),
      'month': AppLang.t('Bulan ini', 'This month'),
      'custom': _filter == 'custom' && range != null
          ? '${formatDate(range.start)} - ${formatDate(range.end)}'
          : AppLang.t('Pilih tanggal', 'Pick dates'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Wrap(
        spacing: 8,
        children: [
          for (final o in options.entries)
            ChoiceChip(
              avatar: o.key == 'custom'
                  ? const Icon(Icons.calendar_month, size: 18)
                  : null,
              label: Text(o.value),
              selected: _filter == o.key,
              onSelected: (_) => _select(o.key),
            ),
          if (widget.mode.tracksWorkStatus)
            FilterChip(
              label: Text(AppLang.t('Belum selesai', 'In progress')),
              selected: _inProgressOnly,
              onSelected: (on) => setState(() {
                _inProgressOnly = on;
                _selected = null;
                _limit = _pageSize;
                _future = _load();
              }),
            ),
        ],
      ),
    );
  }

  Widget _totals(Map<TransactionType, int> totals) {
    final credit = totals[TransactionType.credit] ?? 0;
    final sales = (totals[TransactionType.sale] ?? 0) + credit;
    final paid = totals[TransactionType.repayment] ?? 0;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        '${AppLang.t('Penjualan', 'Sales')}: ${formatRupiah(sales)}\n'
        '${AppLang.t('Kasbon', 'Credit')}: ${formatRupiah(credit)}  •  '
        '${AppLang.t('Utang dibayar', 'Debt paid')}: ${formatRupiah(paid)}',
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        _filterBar(),
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 0, 6),
                child: SearchField(
                  initial: _search,
                  onChanged: (value) => setState(() {
                    _search = value;
                    _selected = null;
                    _limit = _pageSize;
                    _future = _load();
                  }),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.manage_history),
              tooltip: AppLang.t('Riwayat Ubah & Batal', 'Edit & Void History'),
              onPressed: () => showChangeLogSheet(context, widget.mode),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.download),
              tooltip: AppLang.t('Download Laporan', 'Download Report'),
              onSelected: (value) async {
                final messenger = ScaffoldMessenger.of(context);
                final [format, period] = value.split(':');
                try {
                  if (format == 'pdf') {
                    await printReport(widget.mode, period);
                  } else {
                    await shareExcel(widget.mode, period);
                  }
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text('$e')));
                }
              },
              itemBuilder: (_) => [
                for (final (format, label) in const [('pdf', 'PDF'), ('xlsx', 'Excel .xlsx')])
                  for (final (period, id, en) in const [
                    ('today', 'Hari Ini', 'Today'),
                    ('week', '7 Hari Terakhir', 'Last 7 Days'),
                    ('month', 'Bulan Ini', 'This Month'),
                    ('all', 'Semua Riwayat', 'All History'),
                  ])
                    PopupMenuItem(
                      value: '$format:$period',
                      child: Text('Download $label - ${AppLang.t(id, en)}'),
                    ),
              ],
            ),
          ],
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              if (box.maxWidth < 840) return _list();
              final selected = _selected;
              return Row(
                children: [
                  SizedBox(width: 420, child: _list()),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: selected == null
                        ? Center(
                            child: Text(AppLang.t('Pilih transaksi di kiri.',
                                'Pick a transaction on the left.')))
                        : Column(
                            children: [
                              TextButton.icon(
                                icon: const Icon(Icons.edit_outlined),
                                label: Text(AppLang.t(
                                    'Aksi Transaksi', 'Transaction Actions')),
                                onPressed: () => _open(context, selected),
                              ),
                              Expanded(
                                child: ReceiptView(
                                  key: ValueKey(selected.id),
                                  txId: selected.id!,
                                  showClose: false,
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _open(BuildContext context, Transaction tx) async {
    final customers =
        await DatabaseHelper.instance.getCustomers(mode: widget.mode);
    final matched =
        customers.where((c) => c.id == tx.customerId).firstOrNull;
    if (!context.mounted) return;
    await showTransactionDetailSheet(context,
        tx: tx, customer: matched, onChanged: widget.onChanged);
  }

  Widget _list() {
    return FutureBuilder<_History>(
      future: _future,
      builder: (context, snapshot) {
        // Old rows stay on screen while more load, keeping the scroll position.
        if (snapshot.connectionState != ConnectionState.done &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(AppLang.t('Gagal memuat riwayat: ${snapshot.error}', 'Failed to load history: ${snapshot.error}')),
          );
        }
        final all = snapshot.data?.items ?? const <Transaction>[];
        final hasMore = all.length > _limit;
        final items = hasMore ? all.sublist(0, _limit) : all;
        if (items.isEmpty) {
          return _EmptyState(
            message: _search.trim().isNotEmpty || _inProgressOnly
                ? AppLang.t('Tidak ada yang cocok.', 'No matches.')
                : _filter == 'all'
                ? AppLang.t(
                    'Belum ada transaksi.\nTekan tombol "Transaksi" untuk menambah.',
                    'No transactions yet.\nTap "Transaction" to add one.',
                  )
                : AppLang.t('Tidak ada transaksi pada periode ini.',
                    'No transactions in this period.'),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: items.length + (hasMore ? 2 : 1),
          separatorBuilder: (context, index) => const Divider(height: 1),
          itemBuilder: (context, index) {
            if (index == 0) {
              // Period totals would mislead next to a narrowed list.
              return _search.trim().isNotEmpty || _inProgressOnly
                  ? const SizedBox.shrink()
                  : _totals(snapshot.data!.totals);
            }
            if (index > items.length) {
              return TextButton(
                onPressed: () => setState(() {
                  _limit += _pageSize;
                  _future = _load();
                }),
                child: Text(AppLang.t('Muat lebih banyak', 'Load more')),
              );
            }
            final tx = items[index - 1];
            final date = parseStoredDateTime(tx.createdAt);
            final datePart = date == null ? '' : ' • ${formatDateTime(date)}';
            return ListTile(
              onTap: () {
                if (MediaQuery.sizeOf(context).width >= 840) {
                  setState(() => _selected = tx);
                } else {
                  _open(context, tx);
                }
              },
              leading: CircleAvatar(
                child: Icon(_iconFor(tx.type), size: 20),
              ),
              title: Text(tx.itemName),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${tx.type.label} • ${formatQuantity(tx.quantity)} '
                    '${BusinessMode.unitLabel(tx.unit)}$datePart',
                  ),
                  if (tx.workStatus == Transaction.statusInProgress)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.hourglass_top, size: 16),
                      label: Text(AppLang.t(
                          'Proses • Tandai Selesai', 'In progress • Mark done')),
                      onPressed: () =>
                          markOrderDone(context, tx, widget.onChanged),
                    ),
                  if (tx.workStatus == Transaction.statusDone)
                    Text(
                      AppLang.t('✓ Selesai / Siap Ambil', '✓ Done / Ready'),
                      style: TextStyle(color: Colors.teal.shade700),
                    ),
                ],
              ),
              trailing: Text(
                tx.totalPrice != 0 ? formatRupiah(tx.totalPrice) : '—',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: tx.unpaidAmount > 0
                          ? Colors.red.shade700
                          : null,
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
  String _search = '';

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

  Future<List<Customer>> _load() async {
    final db = DatabaseHelper.instance;
    final term = _search.trim();
    final all = await db.getCustomers(mode: widget.mode);
    if (term.isEmpty) return all;
    final ids = await db.searchCustomerIds(widget.mode, term);
    return all.where((c) => ids.contains(c.id)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SearchField(
            onChanged: (value) => setState(() {
              _search = value;
              _future = _load();
            }),
          ),
        ),
        Expanded(child: _list()),
      ],
    );
  }

  Widget _list() {
    return FutureBuilder<List<Customer>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(AppLang.t('Gagal memuat pelanggan: ${snapshot.error}', 'Failed to load customers: ${snapshot.error}')),
          );
        }
        final customers = snapshot.data ?? const <Customer>[];
        if (customers.isEmpty) {
          return _EmptyState(
            message: _search.trim().isNotEmpty
                ? AppLang.t('Tidak ada yang cocok.', 'No matches.')
                : AppLang.t('Belum ada pelanggan untuk mode ini.', 'No customers for this mode yet.'),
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
          text: '${AppLang.t('Utang', 'Debt')} ${formatRupiah(customer.debt)}',
          color: theme.colorScheme.errorContainer,
          textColor: theme.colorScheme.onErrorContainer,
        ),
      );
    }
    if (customer.gallonBalance > 0) {
      badges.add(
        _Badge(
          text: '${customer.gallonBalance} galon',
          color: theme.colorScheme.tertiaryContainer,
          textColor: theme.colorScheme.onTertiaryContainer,
        ),
      );
    }
    if (customer.containerBalance > 0) {
      badges.add(
        _Badge(
          text: customer.mode == BusinessMode.rental
              ? '${customer.containerBalance} unit'
              : AppLang.t('${customer.containerBalance} tabung', '${customer.containerBalance} cylinder(s)'),
          color: theme.colorScheme.tertiaryContainer,
          textColor: theme.colorScheme.onTertiaryContainer,
        ),
      );
    }
    if (badges.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < badges.length; i++) ...[
          if (i > 0) const SizedBox(height: 4),
          badges[i],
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
    // Scrolls when the keyboard leaves little room.
    return Center(
      child: SingleChildScrollView(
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