// lib/core/storage/web_idb_factory_stub.dart

import 'package:idb_shim/idb.dart';

/// على الموبايل والديسكتوب مفيش IndexedDB — النداء ده برمجة غلط.
IdbFactory webIdbFactory() {
  throw UnsupportedError('IndexedDB is only available in a browser.');
}
