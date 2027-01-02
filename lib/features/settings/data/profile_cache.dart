// lib/features/settings/data/profile_cache.dart
//
// بروفايل المستخدم على الجهاز.
//
// الراوتر بيمنع شاشات التطبيق لحد ما البروفايل يتحمّل، فأوفلاين كان التطبيق
// بيفضل على شاشة التحميل خمس محاولات وبعدها «تعذّر التحميل» — يعني ما بيفتحش
// خالص والجلسة محفوظة على الجهاز. البروفايل نفسه ما بيتغيّر كل يوم، فآخر نسخة
// محفوظة كفاية تفتح التطبيق.
//
// **مفتاح الكاش هنا هو `userId` مش `companyId`**: البروفايل بتاع المستخدم،
// مش بتاع الشركة. [JsonLocalCache] بياخد معامل اسمه companyId، وبنمرّر فيه
// معرّف المستخدم عشان الكاش بتاع مستخدم ما يظهرش لمستخدم تاني على نفس الجهاز.

import '../../../core/cache/json_local_cache.dart';
import '../domain/entities/user_profile.dart';

/// بادئة كاش البروفايل في [JsonLocalCache].
const String profileCachePrefix = 'profile';

Map<String, Object?> encodeUserProfile(UserProfile profile) =>
    <String, Object?>{
      'user_id': profile.userId,
      'full_name': profile.fullName,
      'phone': profile.phone,
      'created_at': profile.createdAt.toIso8601String(),
      'updated_at': profile.updatedAt.toIso8601String(),
      'is_platform_admin': profile.isPlatformAdmin,
    };

UserProfile decodeUserProfile(Map<String, dynamic> row) => UserProfile(
      userId: (row['user_id'] as String?) ?? '',
      fullName: row['full_name'] as String?,
      phone: row['phone'] as String?,
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
      isPlatformAdmin: row['is_platform_admin'] == true,
    );

/// آخر بروفايل محفوظ للمستخدم، أو `null` لو مفيش نسخة.
UserProfile? loadCachedProfile(JsonLocalCache cache, {required String userId}) {
  final List<Map<String, dynamic>>? rows = cache.loadList(
    prefix: profileCachePrefix,
    companyId: userId,
  );
  if (rows == null || rows.isEmpty) return null;
  final UserProfile profile = decodeUserProfile(rows.first);
  // صف تالف ما يبقاش «بروفايل»: من غيره الراوتر بيدخل التطبيق بلا هوية.
  if (profile.userId.isEmpty) return null;
  return profile;
}

Future<void> saveCachedProfile(
  JsonLocalCache cache,
  UserProfile profile,
) =>
    cache.saveList(
      prefix: profileCachePrefix,
      companyId: profile.userId,
      items: <Map<String, Object?>>[encodeUserProfile(profile)],
    );

DateTime _date(Object? value) =>
    DateTime.tryParse((value as String?) ?? '') ??
    DateTime.fromMillisecondsSinceEpoch(0);
