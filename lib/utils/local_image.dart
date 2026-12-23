import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Picks a gallery image, shrinks it to [side] px and keeps a private copy.
Future<String?> pickLocalImage(String prefix, double side) async {
  final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: side,
      maxHeight: side,
      imageQuality: 85);
  if (file == null) return null;
  final dir = await getApplicationDocumentsDirectory();
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final path =
      p.join(dir.path, '${prefix}_$stamp${p.extension(file.path)}');
  await File(file.path).copy(path);
  return path;
}
