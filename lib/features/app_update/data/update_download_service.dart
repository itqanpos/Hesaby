// lib/features/app_update/data/update_download_service.dart
//
// تنزيل ملف الـAPK جوه التطبيق (مش فتح المتصفح).
//
// على الويب مفيش ملفات ولا تسطيب، فالتنفيذ الحقيقي في `_io` والنسخة التانية
// بتفشل بهدوء. الاختيار وقت البناء بـ`dart.library.io` عشان الويب مايشوفش
// `dart:io` خالص.

export 'update_download_service_stub.dart'
    if (dart.library.io) 'update_download_service_io.dart';
