import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';

/// Builds a CSV file that opens in Excel and saves it: a download in the browser,
/// a "Save as" dialog on Windows, macOS, Linux, Android and iOS.
class CsvExport {
  const CsvExport._();

  static String _cell(Object? v) {
    final s = v == null ? '' : '$v';
    // Quote cells with separators, quotes or line breaks. A leading = + - @ is prefixed with ' so
    // Excel never runs a learner's name as a formula (CSV injection).
    final safe = RegExp(r'^[=+\-@]').hasMatch(s) ? "'$s" : s;
    return RegExp(r'[",\r\n]').hasMatch(safe) ? '"${safe.replaceAll('"', '""')}"' : safe;
  }

  static String build(List<String> header, List<List<Object?>> rows) =>
      [header, ...rows].map((r) => r.map(_cell).join(',')).join('\r\n');

  /// Returns where the file went (or null if the person cancelled the dialog).
  static Future<String?> save(String fileName, List<String> header, List<List<Object?>> rows) async {
    // The byte-order mark tells Excel the file is UTF-8 (names with accents stay correct).
    final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(build(header, rows))]);
    if (kIsWeb) {
      return FileSaver.instance.saveFile(
        name: fileName,
        bytes: bytes,
        fileExtension: 'csv',
        mimeType: MimeType.custom,
        customMimeType: 'text/csv',
      );
    }
    return FileSaver.instance.saveAs(
      name: fileName,
      bytes: bytes,
      fileExtension: 'csv',
      mimeType: MimeType.custom,
      customMimeType: 'text/csv',
    );
  }

  /// "2026-12-13", for file names and the date column.
  static String isoDate(DateTime? d) =>
      d == null ? '' : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
