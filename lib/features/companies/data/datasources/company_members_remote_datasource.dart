// lib/features/companies/data/datasources/company_members_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../domain/repositories/company_members_repository.dart';
import '../models/company_member_model.dart';

/// Thin wrapper over the Supabase queries for `company_members`.
///
/// Profile data is fetched in a second query and merged in memory, because
/// `company_members.user_id` and `profiles.user_id` both point at
/// `auth.users.id` — PostgREST cannot infer a join between them.
class CompanyMembersRemoteDataSource {
  // مش `const`: الكاش المحلي للبروفايلات حالة بتتغيّر مع الوقت.
  CompanyMembersRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  /// Lists every member of [companyId], including inactive ones.
  Future<List<CompanyMemberModel>> listMembers(String companyId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('company_members')
        .select()
        .eq('company_id', companyId)
        .order('role', ascending: true)
        .order('created_at', ascending: true);

    return _attachProfiles(client, rows);
  }

  /// Returns the row of [userId] in [companyId], or `null`.
  Future<CompanyMemberModel?> getMemberByUser({
    required String companyId,
    required String userId,
  }) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic>? row = await client
        .from('company_members')
        .select()
        .eq('company_id', companyId)
        .eq('user_id', userId)
        .maybeSingle();

    if (row == null) {
      return null;
    }

    final List<CompanyMemberModel> enriched =
        await _attachProfiles(client, <Map<String, dynamic>>[row]);
    return enriched.isEmpty ? null : enriched.first;
  }

  /// Updates a member row and returns the fresh model.
  /// Sets a new password for the member's login account.
  ///
  /// The RPC checks that the caller is an owner or admin of the member's
  /// company (and that an admin never touches an owner's password).
  Future<void> setMemberPassword({
    required String memberId,
    required String password,
  }) async {
    final SupabaseClient client = _requireClient();
    await client.rpc(
      'set_member_password',
      params: <String, dynamic>{
        'p_member_id': memberId,
        'p_password': password,
      },
    );
  }

  Future<CompanyMemberModel> updateMember({
    required String memberId,
    String? role,
    bool? isActive,
    List<String>? deniedPermissions,
    int? restWeekday,
    bool clearRestWeekday = false,
  }) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> payload = <String, dynamic>{
      if (role != null) 'role': role,
      if (isActive != null) 'is_active': isActive,
      if (deniedPermissions != null) 'denied_permissions': deniedPermissions,
      if (restWeekday != null) 'rest_weekday': restWeekday,
      if (clearRestWeekday) 'rest_weekday': null,
    };

    if (payload.isEmpty) {
      throw const MemberException(
        type: MemberFailureType.invalidResponse,
        cause: 'No fields to update.',
      );
    }

    final Map<String, dynamic> row = await client
        .from('company_members')
        .update(payload)
        .eq('id', memberId)
        .select()
        .single();

    final List<CompanyMemberModel> enriched =
        await _attachProfiles(client, <Map<String, dynamic>>[row]);
    if (enriched.isEmpty) {
      throw const MemberException(
        type: MemberFailureType.invalidResponse,
        cause: 'Update succeeded but the returned row is empty.',
      );
    }
    return enriched.first;
  }

  // ---------------------------------------------------------------------------
  // Profile attachment
  // ---------------------------------------------------------------------------

  /// أسماء وموبايلات الأعضاء اللي اتقروا في الجلسة، بالـuser_id.
  ///
  /// القياس على النسخة اللايف ورّى تلات نداءات `profiles` عند فتح التطبيق:
  /// واحد للملف الشخصي، وواحد مع كل نداء `company_members` (العضو الحالي +
  /// قايمة الأعضاء). كل نداء رحلة شبكة كاملة على موبايل. الكاش ده بيخلي
  /// نفس المستخدم ما يتقريش مرتين، وبيتنضّف عند تعديل العضو.
  final Map<String, Map<String, dynamic>> _profileCache =
      <String, Map<String, dynamic>>{};

  /// وقت دخول كل بروفايل الكاش. الصلاحية قصيرة عن قصد: لو حد غيّر اسمه،
  /// القوايم ما تفضلش بالاسم القديم لآخر الجلسة.
  final Map<String, DateTime> _profileCachedAt = <String, DateTime>{};

  static const Duration _profileCacheTtl = Duration(minutes: 5);

  bool _isFresh(String userId) {
    final DateTime? at = _profileCachedAt[userId];
    return at != null &&
        DateTime.now().difference(at) < _profileCacheTtl;
  }

  /// ينضّف كاش البروفايل لعضو واحد (بعد تعديل بياناته).
  void forgetProfile(String userId) {
    _profileCache.remove(userId);
    _profileCachedAt.remove(userId);
  }

  /// Enriches the given `company_members` rows with their `profiles` row.
  ///
  /// Missing profiles are silently ignored: the entity falls back to
  /// `null` for name and phone in that case.
  Future<List<CompanyMemberModel>> _attachProfiles(
    SupabaseClient client,
    List<Map<String, dynamic>> memberRows,
  ) async {
    if (memberRows.isEmpty) {
      return const <CompanyMemberModel>[];
    }

    final List<String> userIds = memberRows
        .map((Map<String, dynamic> r) => r['user_id'])
        .whereType<String>()
        .toList(growable: false);

    Map<String, Map<String, dynamic>> profilesByUser =
        <String, Map<String, dynamic>>{};

    final List<String> missing = userIds
        .where((String id) => !_isFresh(id))
        .toList(growable: false);

    if (missing.isNotEmpty) {
      try {
        final List<Map<String, dynamic>> profileRows = await client
            .from('profiles')
            .select('user_id, full_name, phone')
            .inFilter('user_id', missing);

        for (final Map<String, dynamic> r in profileRows) {
          final Object? id = r['user_id'];
          if (id is String) {
            _profileCache[id] = r;
            _profileCachedAt[id] = DateTime.now();
          }
        }
      } on Object {
        // Non-fatal: if the profiles query fails (e.g. older RLS), we
        // still return the member rows with `null` names.
      }
    }

    for (final String id in userIds) {
      final Map<String, dynamic>? cached = _profileCache[id];
      if (cached != null && _isFresh(id)) profilesByUser[id] = cached;
    }

    return memberRows.map((Map<String, dynamic> r) {
      final String userId =
          r['user_id'] is String ? r['user_id'] as String : '';
      return CompanyMemberModel.fromMap(
        r,
        profile: profilesByUser[userId],
      );
    }).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Client
  // ---------------------------------------------------------------------------

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const MemberException(
        type: MemberFailureType.unknown,
        cause: 'Supabase client is not initialised.',
      );
    }
    return client;
  }
}
