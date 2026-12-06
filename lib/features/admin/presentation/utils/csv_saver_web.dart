// lib/features/admin/presentation/utils/csv_saver_web.dart

// This file is only compiled for web (see csv_saver.dart), where dart:html is
// still the shortest path to a Blob download.
// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:convert';
import 'dart:html' as html;

/// Downloads the CSV as a file. The UTF-8 BOM is what makes Excel open the
/// Arabic columns correctly instead of showing mojibake.
Future<bool> saveCsvFile(String filename, String content) async {
  final List<int> bytes = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(content)];
  final html.Blob blob = html.Blob(<Object>[bytes], 'text/csv;charset=utf-8');
  final String url = html.Url.createObjectUrlFromBlob(blob);
  final html.AnchorElement anchor = html.AnchorElement(href: url)
    ..download = filename
    ..style.display = 'none';
  html.document.body?.children.add(anchor);
  anchor.click();
  anchor.remove();
  html.Url.revokeObjectUrl(url);
  return true;
}
