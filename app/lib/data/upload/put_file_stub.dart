import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Web: the browser gives us the file contents, so they are read into memory and uploaded.
Future<UploadTask> putPicked(Reference ref, PlatformFile file, SettableMetadata meta) async {
  return ref.putData(await file.readAsBytes(), meta);
}
