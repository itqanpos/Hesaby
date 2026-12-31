// lib/features/purchases/data/services/scan_image_pick.dart
//
// واجهة واحدة لاختيار صورة الفاتورة: الويب بيستخدم عنصر ملف جديد كل مرة،
// والموبايل بيستخدم الكاميرا/المعرض.

export 'scan_image_pick_stub.dart'
    if (dart.library.html) 'scan_image_pick_web.dart';
