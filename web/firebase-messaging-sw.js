// web/firebase-messaging-sw.js
//
// في البريفيو: ده الملف اللي `push_service.dart` بيسجّله، وبيعمل البوش بس
// (مفيش offline shell — البريفيو مقصود إنه من غير service worker دائم، عشان
// المراجع مايشوفش كود قديم من الكاش).
//
// في الإنتاج: الوركفلو بيستبدل الملف ده بـservice worker الـshell اللي
// بيتولّد من `tool/web_sw/service_worker_template.js` في خطوة «Build the offline service
// worker»، واللي بيحمّل `push-worker.js` جواه. السبب إن المتصفح بيسمح
// بتسجيل واحد لكل نطاق: لو الـshell اتسجّل باسم تاني، هو والبوش بيشيلوا
// بعض وواحد منهم بس بيفضل شغال.
//
// الكود نفسه في `push-worker.js` عشان يبقى مصدر واحد للحالتين.

importScripts('push-worker.js');
