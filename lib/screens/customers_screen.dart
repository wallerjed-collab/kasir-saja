// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import '../models/customer.dart';
import '../utils/app_lang.dart';
import '../utils/currency_formatter.dart';
import '../utils/search_field.dart';
import 'detail_sheets.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, required this.mode});

  final BusinessMode mode;

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  late Future<List<Customer>> _future;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  void _reload() {
    if (mounted) setState(() => _future = _load());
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
    return Scaffold(
      appBar: AppBar(
          title: Text(AppLang.t('Daftar Pelanggan', 'Customer List', zh: '顾客列表', nan: '人客清單'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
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
          ),
        ),
      ),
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
            child: Text(AppLang.t('Gagal memuat pelanggan: ${snapshot.error}', 'Failed to load customers: ${snapshot.error}', zh: '顾客加载失败:${snapshot.error}', nan: '人客載袂起來:${snapshot.error}')),
          );
        }
        final customers = snapshot.data ?? const <Customer>[];
        if (customers.isEmpty) {
          return EmptyState(
            message: _search.trim().isNotEmpty
                ? AppLang.t('Tidak ada yang cocok.', 'No matches.', zh: '没有匹配项。', nan: '揣無。')
                : AppLang.t('Belum ada pelanggan untuk mode ini.', 'No customers for this mode yet.', zh: '此模式暂无顾客。', nan: '這个模式猶無人客。'),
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
              onTap: () => showCustomerDetailSheet(context, customer: customer, mode: widget.mode, onUpdated: _reload),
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
          text: '${AppLang.t('Utang', 'Debt', zh: '欠款', nan: '欠數')} ${formatRupiah(customer.debt)}',
          color: theme.colorScheme.errorContainer,
          textColor: theme.colorScheme.onErrorContainer,
        ),
      );
    }
    if (customer.gallonBalance > 0) {
      badges.add(
        _Badge(
          text: BusinessMode.amount(customer.gallonBalance, 'galon'),
          color: theme.colorScheme.tertiaryContainer,
          textColor: theme.colorScheme.onTertiaryContainer,
        ),
      );
    }
    if (customer.containerBalance > 0) {
      badges.add(
        _Badge(
          text: BusinessMode.amount(customer.containerBalance,
              customer.mode == BusinessMode.rental ? 'unit' : 'tabung'),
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

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message});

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