import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Windows, Android, iOS, macOS, Linux: lesson files saved in the app's own folder, e.g.
/// `<app support>/lessons/<orgId>/<courseId>/<file name from Storage>`.
/// The Storage file name contains an upload time, so a replaced file is downloaded again.
class OfflineFiles {
  static const bool supported = true;

  Future<File> _file(String orgId, String courseId, String storagePath) async {
    final base = await getApplicationSupportDirectory();
    final name = storagePath.split('/').last;
    return File('${base.path}${Platform.pathSeparator}lessons${Platform.pathSeparator}$orgId'
        '${Platform.pathSeparator}$courseId${Platform.pathSeparator}$name');
  }

  /// Path of the saved copy, or null if it is not on this device.
  Future<String?> localPath(String orgId, String courseId, String storagePath) async {
    final f = await _file(orgId, courseId, storagePath);
    return await f.exists() ? f.path : null;
  }

  /// Downloads to a temporary file first, so a cut connection never leaves half a file.
  Future<String> download(
    String url,
    String orgId,
    String courseId,
    String storagePath, {
    void Function(double progress)? onProgress,
  }) async {
    final target = await _file(orgId, courseId, storagePath);
    await target.parent.create(recursive: true);
    final temp = File('${target.path}.part');
    final client = http.Client();
    try {
      final response = await client.send(http.Request('GET', Uri.parse(url)));
      if (response.statusCode != 200) throw HttpException('Download failed (${response.statusCode})');
      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = temp.openWrite();
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress?.call(received / total);
        }
      } finally {
        await sink.close();
      }
      if (await target.exists()) await target.delete(); // Windows cannot rename over a file
      await temp.rename(target.path);
      return target.path;
    } catch (_) {
      if (await temp.exists()) await temp.delete();
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<void> remove(String orgId, String courseId, String storagePath) async {
    final f = await _file(orgId, courseId, storagePath);
    if (await f.exists()) await f.delete();
  }
}
