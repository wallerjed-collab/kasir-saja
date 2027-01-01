import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/database_helper.dart';
import '../models/business_mode.dart';
import 'app_lang.dart';

const String _format = 'kasir-saja-backup';
const String _filePrefix = 'kasir-saja-cadangan-';

const Set<String> _intColumns = {
  'id', 'customer_id', 'unit_price', 'total_price', 'cash_received', 'debt',
  'container_balance', 'gallon_balance', 'amount', 'seq', 'is_active',
  'sort_order', 'cost_price', 'preset_id', 'track_stock', 'is_stock',
};

bool _isBackupKey(String key) =>
    key.startsWith('shop_') ||
    key == 'used_modes' ||
    key == 'last_mode' ||
    key == 'lang';

bool _isLogoKey(String key) => key.startsWith('shop_') && key.endsWith('_logo');

/// A file the user chose that is not a usable backup.
class BackupException implements Exception {
  BackupException(this.message);
  final String message;

  @override
  String toString() => message;
}

BackupException _invalid() => BackupException(AppLang.t(
    'Berkas ini bukan cadangan Kasir Saja yang utuh.',
    'This file is not a complete Kasir Saja backup.', zh: '此文件不是完整的 Kasir Saja 备份。', nan: '這个檔案毋是完整的 Kasir Saja 備份。'));

/// Writes all data, settings and pictures to one JSON file and opens the
/// share sheet so the owner can keep it outside this phone.
Future<void> exportBackup() async {
  final db = DatabaseHelper.instance;
  final tables = await db.exportTables();
  final prefs = await SharedPreferences.getInstance();
  final settings = <String, Object?>{
    for (final key in prefs.getKeys().where(_isBackupKey)) key: prefs.get(key),
  };
  // Picture paths only exist on this phone, so the bytes travel along.
  final paths = <String>{
    for (final row in tables['presets']!)
      if (row['image_path'] is String) row['image_path'] as String,
    for (final entry in settings.entries)
      if (_isLogoKey(entry.key) && entry.value is String) entry.value as String,
  };
  final files = <String, String>{};
  for (final path in paths) {
    final file = File(path);
    if (path.isNotEmpty && await file.exists()) {
      files[path] = base64Encode(await file.readAsBytes());
    }
  }
  final stamp = DateTime.now()
      .toIso8601String()
      .substring(0, 19)
      .replaceAll(RegExp('[-:]'), '')
      .replaceAll('T', '-');
  final dir = await getTemporaryDirectory();
  // Earlier copies hold customer data; do not let them pile up.
  await for (final old in dir.list()) {
    if (old is File && p.basename(old.path).startsWith(_filePrefix)) {
      await old.delete();
    }
  }
  final out = File(p.join(dir.path, '$_filePrefix$stamp.json'));
  await out.writeAsString(jsonEncode({
    'format': _format,
    'schema': db.schemaVersion,
    'tables': tables,
    'settings': settings,
    'files': files,
  }));
  await Share.shareXFiles([XFile(out.path, mimeType: 'application/json')]);
}

/// A checked backup, ready to be restored.
class Backup {
  Backup(this.schema, this.tables, this.settings, this.files);

  /// Database version of the app that wrote the backup.
  final int schema;
  final Map<String, List<Map<String, Object?>>> tables;
  final Map<String, Object?> settings;
  final Map<String, List<int>> files;
}

/// Lets the user choose a file and validates it. Returns `null` if cancelled.
Future<Backup?> pickBackup() async {
  final picked = await openFile();
  if (picked == null) return null;
  try {
    return _parse(await picked.readAsString());
  } on BackupException {
    rethrow;
  } catch (_) {
    throw _invalid();
  }
}

Backup _parse(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  if (data['format'] != _format) throw _invalid();
  if ((data['schema'] as int) > DatabaseHelper.instance.schemaVersion) {
    throw BackupException(AppLang.t(
        'Cadangan berasal dari versi aplikasi yang lebih baru. Perbarui aplikasi dahulu.',
        'The backup is from a newer app version. Update the app first.', zh: '备份来自更新版本的应用,请先更新应用。', nan: '備份是較新版本的,請先更新 app。'));
  }
  final source = data['tables'] as Map<String, dynamic>;
  // Custom businesses travel with the backup; older files have none.
  final modes = {
    for (final m in BusinessMode.builtIn) m.name,
    for (final row in (source['custom_modes'] ?? const []) as List<dynamic>)
      (row as Map)['key'],
  };
  final tables = <String, List<Map<String, Object?>>>{};
  for (final table in DatabaseHelper.backupTables) {
    tables[table] = [
      for (final item in (table == 'custom_modes'
          ? source[table] ?? const []
          : source[table]) as List<dynamic>)
        Map<String, Object?>.from(item as Map),
    ];
    for (final row in tables[table]!) {
      if (row.containsKey('mode') && !modes.contains(row['mode'])) {
        throw _invalid();
      }
      for (final entry in row.entries) {
        final value = entry.value;
        if (value != null && value is! num && value is! String) {
          throw _invalid();
        }
        if (_intColumns.contains(entry.key) && value != null && value is! int) {
          throw _invalid();
        }
      }
    }
  }
  final settings = Map<String, Object?>.from(data['settings'] as Map);
  // Checked now: failing after the database is replaced would be too late.
  for (final value in settings.values) {
    if (value is! String &&
        !(value is List && value.every((item) => item is String))) {
      throw _invalid();
    }
  }
  return Backup(
    data['schema'] as int,
    tables,
    settings,
    {
      for (final entry in (data['files'] as Map<String, dynamic>).entries)
        entry.key: base64Decode(entry.value as String),
    },
  );
}

/// Replaces all current data and settings with [backup].
Future<void> restoreBackup(Backup backup) async {
  final dir = await getApplicationDocumentsDirectory();
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final moved = <String, String>{};
  var index = 0;
  for (final entry in backup.files.entries) {
    // Only the file name is kept, so a path can never leave the app folder.
    final path = p.join(
        dir.path, 'restored_${stamp}_${index++}${p.extension(entry.key)}');
    await File(path).writeAsBytes(entry.value);
    moved[entry.key] = path;
  }
  for (final row in backup.tables['presets']!) {
    row['image_path'] = moved[row['image_path']];
  }
  try {
    await DatabaseHelper.instance.importTables(backup.tables, schema: backup.schema);
  } catch (_) {
    for (final path in moved.values) {
      await File(path).delete();
    }
    rethrow;
  }

  final prefs = await SharedPreferences.getInstance();
  for (final key in prefs.getKeys().where(_isBackupKey).toList()) {
    await prefs.remove(key);
  }
  for (final entry in backup.settings.entries) {
    if (!_isBackupKey(entry.key)) continue;
    final value = entry.value;
    if (value is String) {
      await prefs.setString(
          entry.key, _isLogoKey(entry.key) ? moved[value] ?? '' : value);
    } else if (value is List) {
      await prefs.setStringList(entry.key, value.cast<String>().toList());
    }
  }
}
