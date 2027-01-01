// lib/features/notifications/data/repositories/notifications_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../../../app_update/domain/app_release.dart';
import '../app_scope.dart';
import '../models/company_notification.dart';

/// Reads the company notification inbox and writes the caller's read state.
///
/// Every call goes through a SECURITY DEFINER RPC: the client never inserts a
/// notification, so an alert can only come from the database (a stock
/// threshold crossing) or from `generate_company_alerts`.
class NotificationsRepository {
  const NotificationsRepository(this._client);

  final SupabaseClient? _client;

  SupabaseClient get _db {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const NetworkException(message: 'تعذّر الاتصال بالخادم.');
    }
    return client;
  }

  /// The newest notifications of [companyId] with the caller's read state.
  Future<List<CompanyNotification>> list({
    String? companyId,
    int limit = 50,
    bool onlyUnread = false,
  }) async {
    try {
      // صندوق التطبيق ده بس: `p_app` بيخلّي القاعدة تسيب إشعارات التطبيق
      // التاني برّا. قبل كده النداء كان من غير نطاق، فإشعار «تحديث جديد»
      // بتاع تطبيق المندوب كان بيظهر جوه حسابي بزرار تحميل بينزّل APK تاني.
      final ({dynamic data, bool legacy}) scoped = await _rpcAppScoped(
        appScoped: 'my_notifications_app',
        legacy: 'my_notifications',
        params: notificationListParams(
          companyId: companyId,
          limit: limit,
          onlyUnread: onlyUnread,
        ),
        legacyParams: legacyNotificationListParams(
          companyId: companyId,
          limit: limit,
          onlyUnread: onlyUnread,
        ),
      );
      final dynamic res = scoped.data;

      if (res is! List) {
        throw const UnexpectedException(message: 'رد غير متوقع من الخادم.');
      }

      List<CompanyNotification> rows = <CompanyNotification>[];
      for (final dynamic row in res) {
        if (row is Map) {
          rows.add(CompanyNotification.fromMap(Map<String, dynamic>.from(row)));
        }
      }
      if (scoped.legacy) {
        // القاعدة لسه على الدالة القديمة (بترجّع صفوف التطبيقين). بنشيل
        // إشعارات تحديث التطبيق التاني هنا، عشان محمد ما يشوفش «تحديث
        // جديد» بتاع المندوب جوه حسابي لحد ما الميجريشن تتنفذ.
        rows = await _withoutForeignUpdates(rows);
      }
      return rows;
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل الإشعارات', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل الإشعارات.',
        cause: error,
        stackTrace: stackTrace,
      );
    } on AppException {
      rethrow;
    }
  }

  /// How many notifications of [companyId] the caller has not read yet.
  Future<int> unreadCount({String? companyId}) async {
    try {
      // نفس نطاق القايمة، وإلا الجرس بيعدّ صفوف مش ظاهرة فيها.
      final dynamic res = (await _rpcAppScoped(
        appScoped: 'my_unread_notification_count_app',
        legacy: 'my_unread_notification_count',
        params: unreadCountParams(companyId: companyId),
        legacyParams: legacyUnreadCountParams(companyId: companyId),
      ))
          .data;
      if (res is num) return res.toInt();
      return 0;
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر قراءة عدد الإشعارات غير المقروءة', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر قراءة عدد الإشعارات.',
        cause: error,
        stackTrace: stackTrace,
      );
    } on AppException {
      rethrow;
    }
  }

  /// ينادي دالة الصندوق بنطاق التطبيق، ويرجع للدالة القديمة بس لو الجديدة
  /// لسه ما اتنفذتش على القاعدة. أي رفض تاني بيطلع زي ما هو.
  Future<({dynamic data, bool legacy})> _rpcAppScoped({
    required String appScoped,
    required String legacy,
    required Map<String, dynamic> params,
    required Map<String, dynamic> legacyParams,
  }) async {
    try {
      return (data: await _db.rpc(appScoped, params: params), legacy: false);
    } on PostgrestException catch (error) {
      if (!isMissingAppScopedFunction(error)) rethrow;
      AppLogger.info(
        '$appScoped لسه مش على القاعدة — بنقرا من $legacy مؤقتًا.',
      );
      return (data: await _db.rpc(legacy, params: legacyParams), legacy: true);
    }
  }

  /// يشيل إشعارات تحديث التطبيق التاني باستعلام واحد على `app_releases`.
  ///
  /// أي فشل بيرجّع القايمة زي ما هي: صندوق الإشعارات ما يقفش عشان فلتر.
  Future<List<CompanyNotification>> _withoutForeignUpdates(
    List<CompanyNotification> rows,
  ) async {
    final List<String> releaseIds = <String>[
      for (final CompanyNotification row in rows)
        if (row.type == 'app_update' && row.entityId != null) row.entityId!,
    ];
    if (releaseIds.isEmpty) return rows;
    try {
      final List<dynamic> res = await _db
          .from('app_releases')
          .select('id, app')
          .inFilter('id', releaseIds);
      final Map<String, String> appByReleaseId = <String, String>{
        for (final dynamic row in res)
          if (row is Map && row['id'] != null)
            '${row['id']}': '${row['app'] ?? ''}',
      };
      return dropForeignUpdateNotifications(rows, appByReleaseId);
    } on Object catch (error, stackTrace) {
      AppLogger.error('تعذّر فلترة إشعارات التحديث', error, stackTrace);
      return rows;
    }
  }

  /// الإصدار الكامل اللي إشعار `app_update` بيشاور عليه.
  ///
  /// الضغط على «تحميل» محتاج رقم البناء والحجم والرابط مع بعض، فبنقرا الصف
  /// مرة واحدة بدل ما نقرا الرابط بس.
  Future<AppRelease?> appReleaseById(String releaseId) async {
    try {
      final Map<String, dynamic>? row = await _db
          .from('app_releases')
          .select('id,app,version_name,build_number,release_notes,download_url,'
              'is_mandatory,is_published,is_latest,file_size_bytes')
          .eq('id', releaseId)
          .maybeSingle();
      if (row == null) return null;
      return AppRelease.fromMap(row);
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر قراءة الإصدار $releaseId', error, stackTrace);
      return null;
    }
  }

  /// Recomputes the standing alerts of [companyId] (low stock, unpaid
  /// invoices, subscription about to end) and returns how many are new.
  ///
  /// A failure here must not stop the inbox from loading, so it is logged and
  /// reported as zero new rows instead of being thrown.
  Future<int> generateAlerts(String companyId) async {
    try {
      final dynamic res = await _db.rpc(
        'generate_company_alerts',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      if (res is num) return res.toInt();
      return 0;
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر تحديث تنبيهات الشركة', error, stackTrace);
      return 0;
    }
  }

  /// Marks one notification read for the signed-in user.
  Future<void> markRead(String notificationId) async {
    try {
      await _db.rpc(
        'mark_notification_read',
        params: <String, dynamic>{'p_notification_id': notificationId},
      );
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر تعليم الإشعار $notificationId كمقروء', error, stackTrace);
      throw StorageException(
        message: 'تعذّر تعليم الإشعار كمقروء.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Hides one notification from the signed-in user's inbox.
  ///
  /// The row stays in the company's feed for everyone else; only this user
  /// stops seeing it.
  Future<void> dismiss(String notificationId) async {
    try {
      await _db.rpc(
        'dismiss_notification',
        params: <String, dynamic>{'p_notification_id': notificationId},
      );
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر مسح الإشعار $notificationId', error, stackTrace);
      throw StorageException(
        message: 'تعذّر مسح الإشعار.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Hides every notification of the caller's companies. Returns how many rows
  /// were hidden.
  Future<int> dismissAll() async {
    try {
      final dynamic res = await _db.rpc('dismiss_all_notifications');
      if (res is num) return res.toInt();
      return 0;
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر مسح كل الإشعارات', error, stackTrace);
      throw StorageException(
        message: 'تعذّر مسح الإشعارات.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Marks every notification of the caller's companies read. Returns how many
  /// rows became read.
  Future<int> markAllRead() async {
    try {
      final dynamic res = await _db.rpc('mark_all_notifications_read');
      if (res is num) return res.toInt();
      return 0;
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر تعليم كل الإشعارات كمقروءة', error, stackTrace);
      throw StorageException(
        message: 'تعذّر تعليم الإشعارات كمقروءة.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }
}
