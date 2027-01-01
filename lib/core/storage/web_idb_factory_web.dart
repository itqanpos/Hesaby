// lib/core/storage/web_idb_factory_web.dart

import 'package:idb_shim/idb_browser.dart';

/// IndexedDB بتاع المتصفح.
IdbFactory webIdbFactory() => idbFactoryBrowser;
