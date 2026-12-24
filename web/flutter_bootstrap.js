// محمّل Flutter — نسخة المشروع عشان نحدّد مسار canvaskit بأنفسنا.
//
// السبب: `--dart-define=FLUTTER_WEB_CANVASKIT_URL` بيتكتب في main.dart.js بس،
// ومحرك Flutter مش بيقراه — المسار الفعلي بيجي من إعداد الـbootstrap
// (`canvasKitBaseUrl`). قياس على preview أثبت إن المتصفح فضل يطلب
// `/canvaskit/chromium/canvaskit.wasm` رغم الـdefine.
//
// `__CK_VER__` بتتبدّل وقت البناء برقم إصدار المحرك (شوف وركفلو النشر)،
// فالملفات بتتحط تحت `/ck/<version>/` وتتكاش immutable سنة كاملة.
{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "ck/__CK_VER__/"
  }
});
