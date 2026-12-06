// lib/features/admin/presentation/utils/csv_saver_stub.dart

import 'package:flutter/services.dart';

/// Not a browser: put the CSV on the clipboard and report that no file was
/// written.
Future<bool> saveCsvFile(String filename, String content) async {
  await Clipboard.setData(ClipboardData(text: content));
  return false;
}
