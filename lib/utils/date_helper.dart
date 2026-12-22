import 'package:intl/intl.dart';

/// UI date/time formatting helpers (SPEC.md §2: locale `id_ID`).

/// `22/12/2026`.
String formatDate(DateTime value) =>
    DateFormat('dd/MM/yyyy', 'id_ID').format(value);

/// `22/12/2026 14.30`.
String formatDateTime(DateTime value) =>
    DateFormat('dd/MM/yyyy HH.mm', 'id_ID').format(value);

/// Parses the SQLite storage format `yyyy-MM-dd HH:mm:ss` (local time).
DateTime? parseStoredDateTime(String value) =>
    DateTime.tryParse(value.replaceFirst(' ', 'T'));