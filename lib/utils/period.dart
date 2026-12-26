import 'app_lang.dart';
import 'date_helper.dart';

enum PeriodKind {
  today,
  yesterday,
  thisWeek,
  lastWeek,
  thisMonth,
  lastMonth,
  date;

  String get label => switch (this) {
        today => AppLang.t('Hari Ini', 'Today', zh: '今天', nan: '今仔日'),
        yesterday => AppLang.t('Kemarin', 'Yesterday', zh: '昨天', nan: '昨昏'),
        thisWeek => AppLang.t('Minggu Ini', 'This Week', zh: '本周', nan: '這禮拜'),
        lastWeek => AppLang.t('Minggu Lalu', 'Last Week', zh: '上周', nan: '頂禮拜'),
        thisMonth => AppLang.t('Bulan Ini', 'This Month', zh: '本月', nan: '這個月'),
        lastMonth => AppLang.t('Bulan Lalu', 'Last Month', zh: '上月', nan: '頂個月'),
        date => AppLang.t('Pilih Tanggal', 'Pick a Date', zh: '指定日期', nan: '指定日期'),
      };
}

/// A summary period: `from <= t < to`. Weeks start on Monday.
class Period {
  Period._(this.kind, this.from, this.to);

  factory Period.of(PeriodKind kind, {DateTime? day}) {
    final now = day ?? DateTime.now();
    DateTime at(int y, int m, int d) => DateTime(y, m, d);
    final y = now.year, m = now.month, d = now.day;
    final monday = d - (now.weekday - DateTime.monday);
    return switch (kind) {
      PeriodKind.today ||
      PeriodKind.date =>
        Period._(kind, at(y, m, d), at(y, m, d + 1)),
      PeriodKind.yesterday => Period._(kind, at(y, m, d - 1), at(y, m, d)),
      PeriodKind.thisWeek =>
        Period._(kind, at(y, m, monday), at(y, m, monday + 7)),
      PeriodKind.lastWeek =>
        Period._(kind, at(y, m, monday - 7), at(y, m, monday)),
      PeriodKind.thisMonth => Period._(kind, at(y, m, 1), at(y, m + 1, 1)),
      PeriodKind.lastMonth => Period._(kind, at(y, m - 1, 1), at(y, m, 1)),
    };
  }

  final PeriodKind kind;
  final DateTime from;
  final DateTime to;

  DateTime get last => DateTime(to.year, to.month, to.day - 1);

  /// Same kind, recalculated for today (the app may run past midnight).
  Period refreshed() =>
      kind == PeriodKind.date ? this : Period.of(kind);

  /// Short name used in card titles.
  String get name => kind == PeriodKind.date ? formatDate(from) : kind.label;

  String get dates => from == last
      ? formatDate(from)
      : '${formatDate(from)} - ${formatDate(last)}';
}
