// lib/core/printing/pdf_print_web.dart
//
// Only compiled for web.
//
// يطبع ملف PDF من نفس ضغطة المستخدم، من غير ما يفتح تاب جديد.
//
// ليه ده موجود: زر «طباعة» كان بيستخدم Printing.layoutPdf، والمكتبة بتقرر من
// الـUser-Agent: على سطح المكتب بتحقن iframe مخفي وتنادي print()، وعلى أي
// متصفح بيقول عن نفسه موبايل/تابلت بتسلّم الملف للمتصفح كتنقّل — يعني تاب
// جديد، ولو البيئة مش عارفة تعرض PDF (متصفح سحابي/بلا عارض) التاب بيفضل
// about:blank. هنا إحنا اللي بنعمل الـiframe وننادي print() عليه، فمفيش تاب
// في أي حالة، ولو الطباعة فشلت بنرجّع false عشان الشاشة تقول للمستخدم ينزّل
// الملف بدل ما يفضل مستني.

import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

/// Prints [bytes] from an in-page iframe. Never opens a tab.
///
/// Returns false when the browser refused to print (no PDF viewer, print
/// blocked, or the frame never loaded). The caller then points the user at the
/// download button, which always works.
Future<bool> printPdfInPage(Uint8List bytes, {String? filename}) async {
  if (bytes.isEmpty) return false;

  final html.Blob blob = html.Blob(<Object>[bytes], 'application/pdf');
  final String url = html.Url.createObjectUrlFromBlob(blob);
  final html.IFrameElement frame = html.IFrameElement()
    ..src = url
    ..style.border = 'none'
    ..style.height = '0'
    ..style.width = '0'
    ..style.position = 'fixed'
    ..style.left = '0'
    ..style.top = '0'
    ..style.opacity = '0';

  final Completer<bool> done = Completer<bool>();

  void cleanUp() {
    frame.remove();
    html.Url.revokeObjectUrl(url);
  }

  frame.onLoad.first.then((_) {
    if (done.isCompleted) return;
    try {
      // contentWindow is typed WindowBase; print() lives on Window.
      final html.Window? view = frame.contentWindow as html.Window?;
      view?.print();
      done.complete(true);
    } on Object {
      done.complete(false);
    }
  }).catchError((Object _) {
    if (!done.isCompleted) done.complete(false);
  });

  html.document.body?.children.add(frame);

  // A print dialog blocks the page on most browsers, so the timeout is a guard
  // for the case where nothing happens at all (no viewer in this browser).
  return done.future
      .timeout(const Duration(seconds: 8), onTimeout: () => false)
      .whenComplete(cleanUp);
}
