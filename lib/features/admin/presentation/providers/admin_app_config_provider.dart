// lib/features/admin/presentation/providers/admin_app_config_provider.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';

import '../../data/models/admin_app_config.dart';
import '../../data/repositories/admin_app_config_repository.dart';

// The model used to live in this file; re-exported so the screens that
// import the provider keep seeing it.
export '../../data/models/admin_app_config.dart';

final Provider<AdminAppConfigRepository?> adminAppConfigRepositoryProvider =
    Provider<AdminAppConfigRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : AdminAppConfigRepository(client);
});

class AppConfigNotifier extends AsyncNotifier<AdminAppConfig> {
  @override
  Future<AdminAppConfig> build() async {
    final AdminAppConfigRepository? repository =
        ref.watch(adminAppConfigRepositoryProvider);
    if (repository == null) {
      AppLogger.warning(
        'app_config unavailable: Supabase is not configured. Using defaults.',
      );
      return AdminAppConfig.defaults();
    }

    // fetch() answers null both when the row is missing and when the read
    // failed, and logs the failure. Defaults keep the app usable either way.
    return await repository.fetch() ?? AdminAppConfig.defaults();
  }

  Future<void> save(AdminAppConfig config) async {
    final AdminAppConfigRepository? repository =
        ref.read(adminAppConfigRepositoryProvider);
    if (repository == null) {
      throw StateError('Supabase client is not initialised.');
    }

    await repository.save(config);

    // تحديث الحالة فوراً بعد الحفظ
    state = AsyncData<AdminAppConfig>(config);
  }
}

final AsyncNotifierProvider<AppConfigNotifier, AdminAppConfig>
    adminAppConfigProvider =
    AsyncNotifierProvider<AppConfigNotifier, AdminAppConfig>(
  AppConfigNotifier.new,
);
