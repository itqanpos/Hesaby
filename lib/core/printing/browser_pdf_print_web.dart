// lib/core/printing/browser_pdf_print_web.dart
//
// طباعة PDF من المتصفح — الطريقة اللي المتصفح فعلاً بيعرفها.
//
// الفكرة: الورقة اللي بتتطبع هي مستند الـPDF نفسه، مش صفحة التطبيق. يعني
// مقاس الورق هو مقاس صفحة الـPDF (٨٠ مم)، والهوامش صفر، ومفيش هيدر ولا فوتر
// من المتصفح (الرابط والتاريخ اللي بيظهروا فوق وتحت أي صفحة HTML).
//
// ليه مش `window.print()` على صفحة التطبيق: التطبيق مرسوم على canvas،
// فالطباعة بتطلع ورقة A4 فيها صورة الشاشة (أو فاضية) + هيدر وفوتر المتصفح.
// ده بالظبط اللي محمد شافه.
//
// على أندرويد كروم وiOS سفاري مفيش عارض PDF مدمج: الإطار بيفضل فاضي والطباعة
// بتطلع ورقة بيضاء. في الحالتين الملف بيتنزّل ويطبع من تطبيق الطابعة، وده
// اللي `canPrintPdfInBrowser` بيقول عليه قبل ما نعرض زرار «طباعة».

import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

/// معرّف الإطار المخفي اللي بيتطبع منه المستند.
const String _frameId = 'hesaby-pdf-print-frame';

/// هل المتصفح ده بيعرض PDF جوه الصفحة ويطبع منه؟
///
/// موبايل لأ (أندرويد/آيفون/آيباد): مفيش عارض مدمج، والطباعة من إطار فاضي
/// بتطلع ورقة بيضاء. ديسكتوب آه (كروم/إيدج/فايرفوكس بيعرضوا الـPDF inline).
bool canPrintPdfInBrowser() {
  final String ua = html.window.navigator.userAgent.toLowerCase();
  const List<String> mobileTokens = <String>[
    'android',
    'iphone',
    'ipad',
    'ipod',
    'mobile',
  ];
  for (final String token in mobileTokens) {
    if (ua.contains(token)) return false;
  }
  return true;
}

/// يطبع [bytes] من إطار مخفي. بيرجّع false لو الإطار ماحمّلش المستند، عشان
/// اللي بينادي يعرض التنزيل بدله بدل ما يسيب المستخدم بلا حاجة.
Future<bool> printPdfInBrowser(Uint8List bytes) async {
  final html.BodyElement? body = html.document.body;
  if (body == null) return false;

  final html.Blob blob = html.Blob(<Object>[bytes], 'application/pdf');
  final String url = html.Url.createObjectUrlFromBlob(blob);
  final html.IFrameElement frame = html.IFrameElement()
    ..id = _frameId
    ..src = url
    ..style.position = 'fixed'
    ..style.top = '0'
    ..style.left = '0'
    ..style.width = '0'
    ..style.height = '0'
    ..style.border = '0';
  final Completer<bool> printed = Completer<bool>();

  frame.onLoad.first.then((_) {
    if (printed.isCompleted) return;
    // dart:html مابتعرّفش `print` على نافذة الإطار، فبنحقن سكربت صغير
    // بينده على `contentWindow.print()` — الطباعة بتحصل من مستند الـPDF
    // نفسه، فمقاس الورق هو مقاس الصفحة (٨٠ مم) ومفيش هيدر ولا فوتر.
    try {
      final html.ScriptElement script = html.ScriptElement()
        ..text = 'var f=document.getElementById("$_frameId");'
            'if(f&&f.contentWindow){f.contentWindow.focus();'
            'f.contentWindow.print();}';
      body.children.add(script);
      script.remove();
      printed.complete(true);
    } on Object {
      printed.complete(false);
    }
    Timer(const Duration(minutes: 2), () {
      frame.remove();
      html.Url.revokeObjectUrl(url);
    });
  });

  body.children.add(frame);

  return printed.future.timeout(
    const Duration(seconds: 20),
    onTimeout: () => false,
  );
}
