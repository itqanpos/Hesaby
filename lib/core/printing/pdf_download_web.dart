// lib/core/printing/pdf_download_web.dart
//
// Only compiled for web.

import 'dart:html' as html;
import 'dart:typed_data';

/// Downloads [bytes] as [filename]. A plain blob download: no tab, no print
/// dialog, nothing for the browser to block.
void downloadPdfBytes(Uint8List bytes, String filename) {
  final html.Blob blob =
      html.Blob(<Object>[bytes], 'application/pdf');
  final String url = html.Url.createObjectUrlFromBlob(blob);
  final html.AnchorElement link = html.AnchorElement(href: url)
    ..download = filename
    ..style.display = 'none';
  html.document.body?.children.add(link);
  link.click();
  link.remove();
  html.Url.revokeObjectUrl(url);
}
