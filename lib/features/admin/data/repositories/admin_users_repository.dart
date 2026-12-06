// lib/features/admin/data/repositories/admin_users_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../../domain/entities/admin_user.dart';

/// Reads the platform user lists used by the admin screens.
///
/// The two admin tabs used to query Supabase straight from their widgets:
/// no typed errors, no logging, and no single place to change a query.
/// Every failure now leaves a log line and surfaces as a
/// [NetworkException] the UI can show.
class AdminUsersRepository {
  const AdminUsersRepository(this._client);

  final SupabaseClient _client;

  /// Users visible to the current admin (`get_admin_users`).
  Future<List<AdminUser>> fetchAdminUsers() =>
      _fetchUsers(rpc: 'get_admin_users');

  /// Platform team members (`get_platform_team`).
  Future<List<AdminUser>> fetchPlatformTeam() =>
      _fetchUsers(rpc: 'get_platform_team');

  Future<List<AdminUser>> _fetchUsers({required String rpc}) async {
    final List<dynamic> rows;
    try {
      final Object? response = await _client.rpc(rpc);
      rows = response is List ? response : const <dynamic>[];
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل قائمة المستخدمين ($rpc)', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل قائمة المستخدمين.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    final Map<String, List<AdminUserCompany>> memberships =
        await _fetchMemberships();

    final List<AdminUser> users = <AdminUser>[];
    for (final dynamic row in rows) {
      if (row is! Map<String, dynamic>) continue;
      final String? userId = row['user_id'] as String?;
      if (userId == null) continue;
      users.add(
        AdminUser(
          id: userId,
          fullName: row['full_name'] as String? ?? 'بدون اسم',
          email: row['email'] as String? ?? 'غير متوفر',
          isAdmin: row['is_platform_admin'] as bool? ?? false,
          isStaff: row['is_platform_staff'] as bool? ?? false,
          isBanned: _isBanned(row['banned_until']),
          createdAt: _parseDate(row['created_at']),
          companies: memberships[userId] ?? const <AdminUserCompany>[],
        ),
      );
    }
    return users;
  }

  /// The companies each user belongs to, keyed by user id.
  Future<Map<String, List<AdminUserCompany>>> _fetchMemberships() async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('company_members')
          .select('user_id, role, companies(name)');
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل شركات المستخدمين', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل شركات المستخدمين المرتبطة بالحسابات.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    final Map<String, List<AdminUserCompany>> memberships =
        <String, List<AdminUserCompany>>{};
    for (final dynamic row in rows) {
      if (row is! Map<String, dynamic>) continue;
      final String? userId = row['user_id'] as String?;
      final Map<String, dynamic>? company =
          row['companies'] as Map<String, dynamic>?;
      if (userId == null || company == null) continue;
      memberships.putIfAbsent(userId, () => <AdminUserCompany>[]).add(
            AdminUserCompany(
              companyName: company['name'] as String? ?? 'شركة محذوفة',
              role: row['role'] as String? ?? 'عضو',
            ),
          );
    }
    return memberships;
  }

  static bool _isBanned(Object? value) {
    if (value == null) return false;
    final DateTime? until = DateTime.tryParse(value.toString());
    return until != null && until.isAfter(DateTime.now());
  }

  static DateTime _parseDate(Object? value) {
    if (value is DateTime) return value;
    if (value is String) {
      DateTime? parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
      String normalized = value.trim().replaceFirst(' ', 'T');
      if (normalized.endsWith('+00')) {
        normalized = normalized.replaceAll('+00', 'Z');
      }
      parsed = DateTime.tryParse(normalized);
      if (parsed != null) return parsed;
    }
    return DateTime.now();
  }
}
