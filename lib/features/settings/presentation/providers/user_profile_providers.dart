// lib/features/settings/presentation/providers/user_profile_providers.dart

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show SupabaseClient;

import '../../../../core/cache/json_local_cache.dart';
import '../../../../core/cache/local_cache_provider.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/profile_cache.dart';
import '../../data/repositories/user_profile_repository_impl.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/user_profile_repository.dart';

/// The application's user-profile repository.
final Provider<UserProfileRepository> userProfileRepositoryProvider =
    Provider<UserProfileRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return UserProfileRepositoryImpl(client);
});

/// Provides the current user's profile.
///
/// The notifier watches `authProvider`; when the user signs in or out, the
/// profile is automatically re-fetched (or reset to `null`).
///
/// When the user is not authenticated, `build()` returns `null` so the UI
/// can distinguish "no user" from "loading".
class UserProfileNotifier extends AsyncNotifier<UserProfile?> {
  bool _isDisposed = false;

  @override
  Future<UserProfile?> build() async {
    _isDisposed = false;
    ref.onDispose(() => _isDisposed = true);

    final AuthState auth = ref.watch(authProvider);
    if (!auth.isAuthenticated) {
      return null;
    }

    final String? userId = auth.session?.userId;

    try {
      final UserProfile profile =
          await ref.read(userProfileRepositoryProvider).getMyProfile();
      // الحفظ في الخلفية: فتح التطبيق ما بيستناش القرص.
      final JsonLocalCache? cache =
          ref.read(jsonLocalCacheProvider).valueOrNull;
      if (cache != null) {
        unawaited(saveCachedProfile(cache, profile));
      }
      return profile;
    } on Object {
      // أوفلاين: البروفايل المحفوظ بيفتح التطبيق. الراوتر بيمنع كل الشاشات
      // لحد ما البروفايل يتحمّل، فمن غيره التطبيق ما بيفتحش خالص والنت
      // مقطوع — وده بالظبط اللي محمد طلبه.
      final JsonLocalCache? cache =
          await _cacheForFallback(ref);
      final UserProfile? cached =
          cache == null || userId == null
              ? null
              : loadCachedProfile(cache, userId: userId);
      if (cached == null) rethrow;
      return cached;
    }
  }

  /// Updates the current user's profile and refreshes the state.
  ///
  /// Throws [UserProfileException] on failure. On success the fresh entity
  /// is published to `state` directly.
  Future<UserProfile> updateProfile({
    required String? fullName,
    required String? phone,
  }) async {
    final UserProfile? previous = state.valueOrNull;
    if (previous == null) {
      throw const UserProfileException(
        type: UserProfileFailureType.unauthorized,
        cause: 'No authenticated profile to update.',
      );
    }

    final UserProfile updated = await ref
        .read(userProfileRepositoryProvider)
        .updateMyProfile(fullName: fullName, phone: phone);

    if (!_isDisposed) {
      state = AsyncData<UserProfile>(updated);
    }
    return updated;
  }

  /// Re-fetches the profile from the server.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

/// Provides the current user's profile, or `null` when unauthenticated.
final AsyncNotifierProvider<UserProfileNotifier, UserProfile?>
    userProfileProvider =
    AsyncNotifierProvider<UserProfileNotifier, UserProfile?>(
  UserProfileNotifier.new,
);

/// الكاش في مسار الفشل.
///
/// أول ثانية في حياة التطبيق المزوّد ممكن يكون لسه بيحمّل، وساعتها
/// `valueOrNull` بيرجّع `null` — يعني كاش موجود ومش مقروء. في مسار الفشل
/// (ومفيش حاجة تانية نعرضها) بنستناه؛ الاستنى هنا مش بيسيب Timer لأنه من غير
/// سقف زمني.
Future<JsonLocalCache?> _cacheForFallback(Ref ref) async {
  final JsonLocalCache? loaded = ref.read(jsonLocalCacheProvider).valueOrNull;
  if (loaded != null) return loaded;
  try {
    return await ref.read(jsonLocalCacheProvider.future);
  } on Object {
    return null;
  }
}
