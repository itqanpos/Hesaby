// lib/features/pos/presentation/state/pos_catalog_view.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/preferences/app_preferences.dart';
import '../../../../core/storage/preferences_storage.dart';

/// How the cashier wants the POS catalogue drawn on desktop: cards or a dense
/// table. Both views read the same products, search, categories and add flow;
/// only the presentation differs. The choice is remembered per device.
enum PosCatalogView { grid, table }

abstract final class PosCatalogViewStorage {
  static const String _grid = 'grid';
  static const String _table = 'table';

  static PosCatalogView parse(String? raw) =>
      raw == _table ? PosCatalogView.table : PosCatalogView.grid;

  static String name(PosCatalogView view) =>
      view == PosCatalogView.table ? _table : _grid;
}

class PosCatalogViewNotifier extends AsyncNotifier<PosCatalogView> {
  bool _isDisposed = false;

  @override
  Future<PosCatalogView> build() async {
    ref.onDispose(() => _isDisposed = true);
    final PreferencesStorage storage = await ref.watch(preferencesStorageProvider.future);
    final String? raw = await storage.readString(key: AppPreferences.posCatalogViewKey);
    return PosCatalogViewStorage.parse(raw);
  }

  Future<void> set(PosCatalogView view) async {
    if (!_isDisposed) state = AsyncData<PosCatalogView>(view);
    final PreferencesStorage storage = await ref.read(preferencesStorageProvider.future);
    await storage.writeString(key: AppPreferences.posCatalogViewKey, value: PosCatalogViewStorage.name(view));
  }
}

final AsyncNotifierProvider<PosCatalogViewNotifier, PosCatalogView> posCatalogViewProvider =
    AsyncNotifierProvider<PosCatalogViewNotifier, PosCatalogView>(PosCatalogViewNotifier.new);
