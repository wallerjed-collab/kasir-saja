// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_lang.dart';
import 'currency_formatter.dart';

/// "Cash received" field with quick amounts and the change due.
class CashInput extends StatelessWidget {
  const CashInput({
    super.key,
    required this.controller,
    required this.total,
    required this.onChanged,
  });

  final TextEditingController controller;
  final int total;
  final VoidCallback onChanged;

  void _set(int amount) {
    controller.text = '$amount';
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final received = int.tryParse(controller.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          onChanged: (_) => onChanged(),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: AppLang.t('Uang Diterima', 'Cash Received', zh: '实收现金', nan: '收的錢'),
            prefixText: 'Rp ',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              label: Text(AppLang.t('Uang Pas', 'Exact', zh: '刚好', nan: '拄拄好')),
              onPressed: total > 0 ? () => _set(total) : null,
            ),
            for (final amount in const [10000, 20000, 50000, 100000])
              ActionChip(
                label: Text('Rp ${amount ~/ 1000}.000'),
                onPressed: () => _set(amount),
              ),
          ],
        ),
        if (received != null && total > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              received >= total
                  ? '${AppLang.t('Kembalian', 'Change', zh: '找零', nan: '找錢')}: ${formatRupiah(received - total)}'
                  : '${AppLang.t('Uang kurang', 'Short by', zh: '还差', nan: '猶欠')}: ${formatRupiah(total - received)}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: received >= total ? null : Colors.red.shade700,
                  ),
            ),
          ),
      ],
    );
  }
}
