// lib/core/cache/local_cache_provider.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/local_blob_store.dart';
import '../storage/local_blob_store_provider.dart';
import 'json_local_cache.dart';

/// Provides a ready-to-use [JsonLocalCache] with its mirror already loaded.
final FutureProvider<JsonLocalCache> jsonLocalCacheProvider =
    FutureProvider<JsonLocalCache>((Ref ref) async {
  final LocalBlobStore store = await ref.watch(localBlobStoreProvider.future);
  final JsonLocalCache cache = JsonLocalCache(store);
  await cache.load();
  return cache;
});
