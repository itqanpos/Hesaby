// lib/core/storage/web_idb_factory.dart
//
// بيفتح مصنع IndexedDB بتاع المتصفح على الويب، وبيرمي على أي منصة تانية.
// الشرط بيتحدد وقت البناء (`dart.library.js_interop`)، فنسخة الموبايل
// مابتحمّلش أي كود متصفح.

export 'web_idb_factory_stub.dart'
    if (dart.library.js_interop) 'web_idb_factory_web.dart';
