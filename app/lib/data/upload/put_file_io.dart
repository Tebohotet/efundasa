import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Windows, Android, iOS, macOS, Linux: stream the file from disk when it has a path,
/// so large videos are not loaded into memory.
Future<UploadTask> putPicked(Reference ref, PlatformFile file, SettableMetadata meta) async {
  final path = file.path;
  if (path != null) return ref.putFile(File(path), meta);
  return ref.putData(await file.readAsBytes(), meta);
}
