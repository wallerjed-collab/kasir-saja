// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

const double _wide = 600;

/// Dialog whose title, fields and buttons all scroll together, so a landscape
/// keyboard cannot squeeze the fields out of sight.
class FormDialog extends StatelessWidget {
  const FormDialog(
      {super.key,
      required this.title,
      required this.content,
      required this.actions});

  final Widget title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DefaultTextStyle(
                    style: Theme.of(context).textTheme.titleLarge!,
                    child: title),
                const SizedBox(height: 12),
                content,
                const SizedBox(height: 8),
                OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: 8,
                    children: actions),
              ],
            ),
          ),
        ),
      );
}

class SafeCenter extends StatelessWidget {
  const SafeCenter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SafeArea(top: false, child: Center(child: child));
}

class SafeColumn extends StatelessWidget {
  const SafeColumn({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      SafeArea(top: false, child: Column(children: children));
}

/// Lazy list with two columns when wide; rows keep their natural height.
class PairedList extends StatelessWidget {
  const PairedList(
      {super.key,
      required this.padding,
      required this.itemCount,
      required this.itemBuilder,
      this.divider = false});

  final EdgeInsets padding;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool divider;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= _wide ? 2 : 1;
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: padding,
            itemCount: (itemCount + columns - 1) ~/ columns,
            itemBuilder: (context, row) {
              Widget cell(int i) => i < itemCount
                  ? itemBuilder(context, i)
                  : const SizedBox.shrink();
              final line = columns == 1
                  ? cell(row)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: cell(row * 2)),
                        const SizedBox(width: 12),
                        Expanded(child: cell(row * 2 + 1)),
                      ],
                    );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [line, if (divider) const Divider(height: 1)],
              );
            },
          );
        },
      );
}

/// Non-lazy two-column grid for use inside a scrolling list.
class CardGrid extends StatelessWidget {
  const CardGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth >= _wide
              ? (box.maxWidth - 12) / 2
              : box.maxWidth;
          return Wrap(
            spacing: 12,
            children: [
              for (final child in children)
                SizedBox(width: width, child: child),
            ],
          );
        },
      );
}

/// First and last child share one row when wide; otherwise all are stacked.
class ResponsiveHeader extends StatelessWidget {
  const ResponsiveHeader({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => box.maxWidth >= _wide
            ? Row(
                children: [
                  Expanded(flex: 2, child: children.first),
                  const SizedBox(width: 12),
                  Expanded(flex: 3, child: children.last),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children),
      );
}
