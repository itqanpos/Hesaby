// lib/core/app_config/app_config_provider.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/supabase_client_provider.dart';
import '../utils/logger.dart';

import 'admin_app_config.dart';
import 'admin_app_config_repository.dart';

// The model is re-exported so a screen that imports the provider keeps
// seeing it.
export 'admin_app_config.dart';

final Provider<AdminAppConfigRepository?> appConfigRepositoryProvider =
    Provider<AdminAppConfigRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : AdminAppConfigRepository(client);
});

class AppConfigNotifier extends AsyncNotifier<AdminAppConfig> {
  @override
  Future<AdminAppConfig> build() async {
    final AdminAppConfigRepository? repository =
        ref.watch(appConfigRepositoryProvider);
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

}

final AsyncNotifierProvider<AppConfigNotifier, AdminAppConfig>
    appConfigProvider =
    AsyncNotifierProvider<AppConfigNotifier, AdminAppConfig>(
  AppConfigNotifier.new,
);
