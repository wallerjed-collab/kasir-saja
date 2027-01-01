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
import '../utils/language_button.dart';
import '../utils/period.dart';
import 'customers_screen.dart';
import 'preset_screen.dart';
import 'profit_screen.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/transaction.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_helper.dart';
import 'due_list_screen.dart';
import 'summary_detail_screen.dart';

const double _railWidth = 80;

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
    _tabController = TabController(length: 3, vsync: this);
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
    // Presets and stock can change even when no sale is saved.
    setState(() => _reloadToken += 1);
    if (result == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLang.t('Transaksi tersimpan', 'Transaction saved', zh: '交易已保存', nan: '交易儉好矣'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final tabs = <(IconData, String)>[
      (
        Icons.dashboard_outlined,
        AppLang.t('Ringkasan', 'Summary', zh: '汇总', nan: '總覽')
      ),
      (
        Icons.receipt_long_outlined,
        AppLang.t('Riwayat', 'History', zh: '记录', nan: '記錄')
      ),
      (
        Icons.info_outline,
        AppLang.t('Info & Support', 'Info & Support',
            zh: '信息与支持', nan: '資訊佮支援')
      ),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) confirmExit(context);
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: landscape ? 48 : null,
          title: landscape
              ? Row(
                  children: [
                    Flexible(
                        child: Text(ShopProfile.name,
                            overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text('\u2022 ${widget.mode.label}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w500)),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ShopProfile.name, overflow: TextOverflow.ellipsis),
                    Text(widget.mode.label,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w500)),
                  ],
                ),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: AppLang.t('Pengaturan Toko', 'Shop Settings',
                  zh: '店铺设置', nan: '店的設定'),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (ctx) => BusinessProfileScreen(
                        onDone: () => Navigator.pop(ctx)),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
            IconButton(
              onPressed: widget.onSwitchMode,
              icon: const Icon(Icons.swap_horiz),
              tooltip: AppLang.t('Ganti Mode', 'Switch Mode',
                  zh: '切换模式', nan: '換模式'),
            ),
            LanguageButton(key: ValueKey(AppLang.current.value)),
          ],
        ),
        floatingActionButton: landscape
            ? FloatingActionButton.extended(
                onPressed: _openAddTransaction,
                icon: const Icon(Icons.add),
                label: Text(widget.mode.actionLabel),
              )
            // Hidden while typing so it does not ride above the keyboard.
            : MediaQuery.viewInsetsOf(context).bottom > 0
                ? null
                : FloatingActionButton(
                    onPressed: _openAddTransaction,
                    tooltip: widget.mode.actionLabel,
                    child: const Icon(Icons.shopping_basket_outlined, size: 28),
                  ),
        floatingActionButtonLocation:
            landscape ? null : FloatingActionButtonLocation.centerDocked,
        bottomNavigationBar: landscape ? null : _bottomBar(tabs),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (landscape) ...[
                SizedBox(width: _railWidth, child: _rail(tabs)),
                const VerticalDivider(width: 1),
              ],
              // Kunci menjaga isi tab saat layar diputar.
              Expanded(
                key: const ValueKey('tab-content'),
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _SummaryTab(
                        mode: widget.mode,
                        token: _reloadToken,
                        onChanged: () => setState(() => _reloadToken += 1)),
                    _HistoryTab(
                        mode: widget.mode,
                        token: _reloadToken,
                        onChanged: () => setState(() => _reloadToken += 1)),
                    // The key makes the texts follow a language change.
                    InfoTab(key: ValueKey(AppLang.current.value)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Portrait navigation: two items on each side of the sale button.
  Widget _bottomBar(List<(IconData, String)> tabs) => BottomAppBar(
        color: Colors.white,
        height: 68,
        padding: EdgeInsets.zero,
        child: AnimatedBuilder(
          animation: _tabController,
          builder: (context, _) {
            Widget tab(int i) => _navItem(tabs[i].$1, tabs[i].$2,
                _tabController.index == i, () => _tabController.animateTo(i));
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tab(0),
                tab(1),
                const SizedBox(width: 72),
                _navItem(
                    Icons.account_balance_wallet_outlined,
                    AppLang.t('Tagihan', 'Bills', zh: '账单', nan: '數單'),
                    false,
                    _openDueList),
                tab(2),
              ],
            );
          },
        ),
      );

  Widget _navItem(
      IconData icon, String label, bool selected, VoidCallback onTap) {
    final color = selected
        ? Theme.of(context).colorScheme.primary
        : Colors.grey.shade700;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: color),
                  const SizedBox(height: 2),
                  Text(label,
                      style: TextStyle(
                          fontSize: 11,
                          color: color,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openDueList() async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => DueListScreen(mode: widget.mode)));
    if (mounted) setState(() => _reloadToken += 1);
  }

  /// Bisa digulir agar tidak overflow saat keyboard muncul.
  Widget _rail(List<(IconData, String)> tabs) => LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: IntrinsicHeight(
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) => NavigationRail(
                  minWidth: _railWidth,
                  backgroundColor: Colors.white,
                  labelType: NavigationRailLabelType.all,
                  selectedIndex: _tabController.index,
                  onDestinationSelected: _tabController.animateTo,
                  destinations: [
                    for (final (icon, label) in tabs)
                      NavigationRailDestination(
                        icon: Icon(icon),
                        label: SizedBox(
                          width: 72,
                          child: Text(label,
                              textAlign: TextAlign.center),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
class _SummaryTab extends StatefulWidget {
  const _SummaryTab(
      {required this.mode, required this.token, required this.onChanged});

  final BusinessMode mode;
  final int token;
  final VoidCallback onChanged;

  @override
  State<_SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<_SummaryTab>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  Period _period = Period.of(PeriodKind.today);
  late Future<PeriodSummary> _future;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// "Today" must move on when the app comes back after midnight.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {
        _period = _period.refreshed();
        _future = _load();
      });
    }
  }

  @override
  void didUpdateWidget(_SummaryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _period = _period.refreshed();
      _future = _load();
    }
  }

  Future<PeriodSummary> _load() => DatabaseHelper.instance
      .getSummary(widget.mode, _period.from, _period.to);

  Future<void> _pickPeriod() async {
    final kind = await showModalBottomSheet<PeriodKind>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final k in PeriodKind.values)
              ListTile(
                leading: Icon(k == PeriodKind.date
                    ? Icons.calendar_month
                    : Icons.date_range),
                title: Text(k.label),
                selected: k == _period.kind,
                onTap: () => Navigator.pop(ctx, k),
              ),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) return;
    DateTime? day;
    if (kind == PeriodKind.date) {
      final now = DateTime.now();
      day = await showDatePicker(
        context: context,
        initialDate: _period.kind == PeriodKind.date ? _period.from : now,
        firstDate: DateTime(2020),
        lastDate: now,
      );
      if (day == null || !mounted) return;
    }
    setState(() {
      _period = Period.of(kind, day: day);
      _future = _load();
    });
  }

  /// Opens [screen], then refreshes every tab because it may change data.
  Future<void> _open(Widget screen) async {
    await Navigator.push(
        context, MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<PeriodSummary>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(AppLang.t('Gagal memuat ringkasan: ${snapshot.error}',
                'Failed to load summary: ${snapshot.error}', zh: '汇总加载失败:${snapshot.error}', nan: '總覽載袂起來:${snapshot.error}')),
          );
        }
        final summary = snapshot.data;
        if (summary == null ||
            snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        return _content(context, summary);
      },
    );
  }

  SliverGridDelegate _gridDelegate(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    if (MediaQuery.orientationOf(context) == Orientation.landscape) {
      // Lebar kartu: layar - tepi aman - rail - padding - jarak antarkolom.
      final card = (size.width -
              MediaQuery.paddingOf(context).horizontal -
              _railWidth -
              1 -
              32 -
              24) /
          3;
      // 2.2 sesuai permintaan; diturunkan hanya bila isi kartu tidak muat.
      final fit = card / scaler.scale(84);
      return SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: fit < 2.2 ? fit : 2.2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      );
    }
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: size.width >= 600 ? 3 : 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      mainAxisExtent: scaler.scale(132),
    );
  }

  Widget _content(BuildContext context, PeriodSummary summary) {
    final theme = Theme.of(context);
    final mode = widget.mode;
    final period = _period.name;
    void detail(SummaryDetail kind) => _open(
        SummaryDetailScreen(mode: mode, kind: kind, period: _period));
    // Service, rental and school modes show cash flow instead of profit.
    final moneyIn =
        summary.salesTotal - summary.debtAdded + summary.collected;
    final cards = <Widget>[
      _StatCard(
        icon: Icons.point_of_sale_outlined,
        label: mode.summaryLabel(period),
        onTap: () => detail(SummaryDetail.sales),
        value: formatRupiah(summary.salesTotal),
        caption: AppLang.t('${summary.salesCount} transaksi',
            '${summary.salesCount} transaction(s)', zh: '${summary.salesCount} 笔交易', nan: '${summary.salesCount} 筆交易'),
        color: theme.colorScheme.primary,
      ),
      if (!mode.supportsStock)
        _StatCard(
          icon: Icons.swap_vert,
          label: AppLang.t('Uang Masuk − Kas Keluar', 'Money In − Cash Out', zh: '收款 − 现金支出', nan: '收的錢 − 現金支出'),
          value: formatRupiah(moneyIn - summary.cashOut),
          caption: AppLang.t('lunas + cicilan − kas keluar', 'paid + payments − cash out', zh: '已付 + 分期 − 支出', nan: '付清 + 分期 − 支出'),
          color: Colors.teal,
        )
      else
        _StatCard(
        icon: Icons.trending_up,
        label: AppLang.t('Estimasi Laba Bersih', 'Estimated Net Profit', zh: '预估净利润', nan: '估計淨利'),
        onTap: () => _open(ProfitScreen(mode: mode, period: _period)),
        value: formatRupiah(summary.netProfit),
        caption: summary.uncostedCount > 0
            ? AppLang.t('${summary.uncostedCount} item tanpa modal',
                '${summary.uncostedCount} item(s) without cost', zh: '${summary.uncostedCount} 项未填成本', nan: '${summary.uncostedCount} 項無填本錢')
            : AppLang.t(
                'omzet - modal - kas keluar', 'sales - cost - cash out', zh: '营业额 - 成本 - 支出', nan: '收入 - 本錢 - 支出'),
        color: Colors.teal,
      ),
      _StatCard(
        icon: Icons.payments_outlined,
        label: AppLang.t('Cicilan Masuk', 'Payments Received', zh: '已收分期', nan: '收著的錢'),
        onTap: () => detail(SummaryDetail.paid),
        value: formatRupiah(summary.collected),
        caption: period,
        color: Colors.green,
      ),
      _StatCard(
        icon: Icons.account_balance_wallet_outlined,
        label: AppLang.t('Kas Kecil', 'Petty Cash', zh: '小额现金', nan: '零星現金'),
        onTap: () => _open(CashScreen(mode: mode)),
        value: formatRupiah(summary.cashNet),
        caption: AppLang.t('keluar ${formatRupiah(summary.cashOut)}',
            'out ${formatRupiah(summary.cashOut)}', zh: '支出 ${formatRupiah(summary.cashOut)}', nan: '出 ${formatRupiah(summary.cashOut)}'),
        color: Colors.indigo,
      ),
      _StatCard(
        icon: Icons.savings_outlined,
        label: AppLang.t('Total Piutang', 'Total Receivables', zh: '应收总额', nan: '總欠數'),
        onTap: () => _open(DueListScreen(mode: mode)),
        value: formatRupiah(summary.debtOutstanding),
        caption: AppLang.t('baru ${formatRupiah(summary.debtAdded)}', 'new ${formatRupiah(summary.debtAdded)}', zh: '新增 ${formatRupiah(summary.debtAdded)}', nan: '新 ${formatRupiah(summary.debtAdded)}'),
        color: Colors.deepOrange,
      ),
      if (mode == BusinessMode.pangkas || mode == BusinessMode.steam)
        _StatCard(
          icon: Icons.groups_outlined,
          label: mode == BusinessMode.steam
              ? AppLang.t('Kendaraan $period', 'Vehicles $period', zh: '$period车辆', nan: '$period車輛')
              : AppLang.t('Pelanggan $period', 'Customers $period', zh: '$period顾客', nan: '$period人客'),
          value: '${summary.serviceCount}',
          caption: mode == BusinessMode.steam
              ? AppLang.t('unit dicuci', 'washed', zh: '台已清洗', nan: '台洗矣')
              : AppLang.t('kepala dilayani', 'heads served', zh: '位已服务', nan: '位服務矣'),
          color: theme.colorScheme.tertiary,
        ),
      if (mode.tracksLoans)
        _StatCard(
          icon: Icons.inventory_2_outlined,
          label: mode == BusinessMode.rental
              ? AppLang.t('Unit disewa', 'Units out', zh: '租出数量', nan: '租出的數量')
              : AppLang.t('Galon/tabung dipinjam', 'Containers lent', zh: '借出的桶/瓶', nan: '借出的桶矸'),
          onTap: () => _open(DueListScreen(mode: mode)),
          value: BusinessMode.amount(summary.containersLent, 'unit'),
          caption: AppLang.t('belum dikembalikan', 'not yet returned', zh: '尚未归还', nan: '猶未還'),
          color: theme.colorScheme.tertiary,
        ),
      if (summary.lowStockCount > 0)
        _StatCard(
          icon: Icons.warning_amber_outlined,
          label: AppLang.t('Stok Menipis', 'Low Stock', zh: '库存偏低', nan: '存貨欲無矣'),
          onTap: () => _open(PresetScreen(mode: mode)),
          value: '${summary.lowStockCount}',
          caption: AppLang.t('ketuk untuk restock', 'tap to restock', zh: '点此补货', nan: '揤遮補貨'),
          color: Colors.red,
        ),
    ];

    return ListView(
      padding: MediaQuery.orientationOf(context) == Orientation.landscape
          ? const EdgeInsets.fromLTRB(16, 8, 16, 80)
          : const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            avatar: const Icon(Icons.calendar_today, size: 18),
            label: Text(
              '${_period.name} • ${_period.dates}  ▾',
              style: theme.textTheme.titleSmall,
            ),
            tooltip: AppLang.t('Pilih periode', 'Choose period', zh: '选择期间', nan: '揀期間'),
            onPressed: _pickPeriod,
          ),
        ),
        const SizedBox(height: 12),
        GridView(
          gridDelegate: _gridDelegate(context),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: cards,
        ),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.people_outline),
          label: Text(AppLang.t(
              'Daftar Pelanggan (${summary.customerCount})',
              'Customer List (${summary.customerCount})', zh: '顾客列表(${summary.customerCount})', nan: '人客清單(${summary.customerCount})')),
          onPressed: () => _open(CustomersScreen(mode: mode)),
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
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
        padding: EdgeInsets.all(landscape ? 8 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(landscape ? 3 : 8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 20, color: color),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: landscape ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                  ),
                ),
              ],
            ),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            Text(
              caption,
              maxLines: landscape ? 1 : 2,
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
    super.didUpdateWidget(oldWidget);
    // Other rebuilds (such as the keyboard opening) keep the selection.
    if (oldWidget.token != widget.token) {
      _selected = null;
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
        helpText: AppLang.t('Pilih tanggal', 'Select dates', zh: '选择日期', nan: '揀日期'),
        saveText: AppLang.t('Pilih', 'Select', zh: '选择', nan: '揀'),
      );
      if (range == null || !mounted) return;
    }
    setState(() {
      _filter = filter;
      _range = range;
      _selected = null;
      _limit = _pageSize;
      _future = _load();
    });
    await _remember();
  }

  Widget _filterBar() {
    final range = _range;
    final options = {
      'all': AppLang.t('Semua', 'All', zh: '全部', nan: '全部'),
      'today': AppLang.t('Hari ini', 'Today', zh: '今天', nan: '今仔日'),
      'week': AppLang.t('7 hari', '7 days', zh: '7 天', nan: '7 工'),
      'month': AppLang.t('Bulan ini', 'This month', zh: '本月', nan: '這個月'),
      'custom': _filter == 'custom' && range != null
          ? '${formatDate(range.start)} - ${formatDate(range.end)}'
          : AppLang.t('Pilih tanggal', 'Pick dates', zh: '选日期', nan: '揀日期'),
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
              label: Text(AppLang.t('Belum selesai', 'In progress', zh: '处理中', nan: '當咧做')),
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
        '${AppLang.t('Penjualan', 'Sales', zh: '销售', nan: '賣')}: ${formatRupiah(sales)}\n'
        '${AppLang.t('Kasbon', 'Credit', zh: '赊账', nan: '賒數')}: ${formatRupiah(credit)}  •  '
        '${AppLang.t('Utang dibayar', 'Debt paid', zh: '已还欠款', nan: '還的數')}: ${formatRupiah(paid)}',
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return LayoutBuilder(builder: (context, area) => Column(
      children: [
        // Hidden when the keyboard leaves little height. Visibility keeps the
        // slot, so the search field below does not lose focus.
        Visibility(visible: area.maxHeight >= 240, child: _filterBar()),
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
              tooltip: AppLang.t('Riwayat Ubah & Batal', 'Edit & Void History', zh: '修改与作废记录', nan: '改佮取消的記錄'),
              onPressed: () => showChangeLogSheet(context, widget.mode),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.download),
              tooltip: AppLang.t('Download Laporan', 'Download Report', zh: '下载报表', nan: '下載報表'),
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
                  for (final (period, name) in [
                    ('today', AppLang.t('Hari Ini', 'Today', zh: '今天', nan: '今仔日')),
                    ('week', AppLang.t('7 Hari Terakhir', 'Last 7 Days', zh: '最近 7 天', nan: '最近 7 工')),
                    ('month', AppLang.t('Bulan Ini', 'This Month', zh: '本月', nan: '這個月')),
                    ('all', AppLang.t('Semua Riwayat', 'All History', zh: '全部记录', nan: '全部記錄')),
                  ])
                    PopupMenuItem(
                      value: '$format:$period',
                      child: Text('$label • $name'),
                    ),
              ],
            ),
          ],
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // The detail pane needs height for its button and receipt.
              final wide = box.maxWidth >= 840 && box.maxHeight >= 120;
              if (!wide) return _list(false);
              final selected = _selected;
              return Row(
                children: [
                  SizedBox(width: 420, child: _list(true)),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: selected == null
                        ? Center(
                            child: Text(AppLang.t('Pilih transaksi di kiri.',
                                'Pick a transaction on the left.', zh: '请在左侧选择交易。', nan: '請佇倒爿揀交易。')))
                        : Column(
                            children: [
                              TextButton.icon(
                                icon: const Icon(Icons.edit_outlined),
                                label: Text(AppLang.t(
                                    'Aksi Transaksi', 'Transaction Actions', zh: '交易操作', nan: '交易動作')),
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
    ));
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

  Widget _list(bool wide) {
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
            child: Text(AppLang.t('Gagal memuat riwayat: ${snapshot.error}', 'Failed to load history: ${snapshot.error}', zh: '记录加载失败:${snapshot.error}', nan: '記錄載袂起來:${snapshot.error}')),
          );
        }
        final all = snapshot.data?.items ?? const <Transaction>[];
        final hasMore = all.length > _limit;
        final items = hasMore ? all.sublist(0, _limit) : all;
        if (items.isEmpty) {
          return EmptyState(
            message: _search.trim().isNotEmpty || _inProgressOnly
                ? AppLang.t('Tidak ada yang cocok.', 'No matches.', zh: '没有匹配项。', nan: '揣無。')
                : _filter == 'all'
                ? AppLang.t(
                    'Belum ada transaksi.\nTekan tombol "${widget.mode.actionLabel}" untuk menambah.',
                    'No transactions yet.\nTap "${widget.mode.actionLabel}" to add one.', zh: '暂无交易。\n点“${widget.mode.actionLabel}”添加。', nan: '猶無交易。\n揤「${widget.mode.actionLabel}」來加。',
                  )
                : AppLang.t('Tidak ada transaksi pada periode ini.',
                    'No transactions in this period.', zh: '此期间没有交易。', nan: '這段期間無交易。'),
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
                child: Text(AppLang.t('Muat lebih banyak', 'Load more', zh: '加载更多', nan: '載閣較濟')),
              );
            }
            final tx = items[index - 1];
            final date = parseStoredDateTime(tx.createdAt);
            final datePart = date == null ? '' : ' • ${formatDateTime(date)}';
            return ListTile(
              onTap: () {
                if (wide) {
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
                          'Proses • Tandai Selesai', 'In progress • Mark done', zh: '处理中 • 标记完成', nan: '當咧做 • 記做好')),
                      onPressed: () =>
                          markOrderDone(context, tx, widget.onChanged),
                    ),
                  if (tx.workStatus == Transaction.statusDone)
                    Text(
                      AppLang.t('✓ Selesai / Siap Ambil', '✓ Done / Ready', zh: '✓ 已完成 / 可取', nan: '✓ 好矣 / 會當提'),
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
