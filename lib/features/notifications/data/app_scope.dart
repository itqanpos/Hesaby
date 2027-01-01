// lib/features/notifications/data/app_scope.dart
//
// نطاق التطبيق في صندوق الإشعارات.
//
// حسابي وتطبيق المندوب على نفس القاعدة ونفس جدول `notifications`. الميجريشن
// 202701010001 زوّد عمود `notifications.app` ودالتين جديدتين بمعامل `p_app`
// (`my_notifications_app` و`my_unread_notification_count_app`)، والقاعدة
// بتعتبر `app is null` إشعار للتطبيقين (كل الإشعارات غير التحديثات)، وأي قيمة
// تانية = تطبيق واحد بس.
//
// اللي هنا هو القرار نفسه في مكان واحد قابل للاختبار: إيه اللي يتبعت للسيرفر،
// وإيه اللي يظهر، وإيه اللي ينفع يتحمّل كتحديث.

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException;

import 'models/company_notification.dart';

/// اسم تطبيق حسابي زي ما هو مكتوب في `notifications.app` و`app_releases.app`.
const String kHesabyAppId = 'hesaby';

/// الصف ده يظهر في التطبيق ده؟
///
/// `null` أو فاضي = إشعار عام للتطبيقين (كل الإشعارات ما عدا التحديثات).
bool notificationVisibleInApp(String? rowApp, {String appId = kHesabyAppId}) {
  final String? clean = rowApp?.trim();
  if (clean == null || clean.isEmpty) return true;
  return clean == appId;
}

/// باراميترات `my_notifications_app`.
///
/// `p_app` موجود دايمًا: لو اتشال، القاعدة بترجّع صفوف التطبيق التاني تاني —
/// وده بالظبط الباج اللي محمد بلّغ عنه (إشعار تحديث المندوب جوه حسابي).
Map<String, dynamic> notificationListParams({
  required String? companyId,
  required int limit,
  required bool onlyUnread,
  String appId = kHesabyAppId,
}) =>
    <String, dynamic>{
      'p_company_id': companyId,
      'p_limit': limit,
      'p_only_unread': onlyUnread,
      'p_app': appId,
    };

/// باراميترات `my_unread_notification_count_app` — نفس النطاق، عشان الجرس
/// ما يعدّش صفوف مش ظاهرة في القايمة.
Map<String, dynamic> unreadCountParams({
  required String? companyId,
  String appId = kHesabyAppId,
}) =>
    <String, dynamic>{
      'p_company_id': companyId,
      'p_app': appId,
    };

/// الدالتين القدام (من غير نطاق) — بتتنادى بس لو الجداد لسه ما اتنفذوش.
Map<String, dynamic> legacyNotificationListParams({
  required String? companyId,
  required int limit,
  required bool onlyUnread,
}) =>
    <String, dynamic>{
      'p_company_id': companyId,
      'p_limit': limit,
      'p_only_unread': onlyUnread,
    };

Map<String, dynamic> legacyUnreadCountParams({required String? companyId}) =>
    <String, dynamic>{'p_company_id': companyId};

/// هل الرفض معناه إن دالة الـapp scope لسه مش على القاعدة؟
///
/// PostgREST بيرجّع `PGRST202` لما الدالة مش في كاش الـschema، وPostgres
/// بيرجّع `42883` لو نادتها. أي خطأ تاني (شبكة، صلاحيات) مش سبب للرجوع
/// للدالة القديمة.
bool isMissingAppScopedFunction(Object error) {
  if (error is! PostgrestException) return false;
  final String code = error.code ?? '';
  if (code == 'PGRST202' || code == '42883') return true;
  final String message = error.message.toLowerCase();
  return message.contains('could not find the function') ||
      message.contains('does not exist');
}

/// إشعارات التحديث اللي بتشاور على إصدار تطبيق تاني.
///
/// بتتنادى بس لما القاعدة لسه ما اتنفذتش عليها دالة النطاق: الدالة القديمة
/// بترجّع صفوف التطبيقين، وصندوق حسابي ما بيعرفش تطبيق الصف من غيره إلا من
/// الإصدار اللي بيشاور عليه. [appByReleaseId] هو رد استعلام واحد على
/// `app_releases` لكل الإصدارات المذكورة.
List<CompanyNotification> dropForeignUpdateNotifications(
  List<CompanyNotification> rows,
  Map<String, String> appByReleaseId, {
  String appId = kHesabyAppId,
}) {
  return rows.where((CompanyNotification row) {
    if (row.type != 'app_update') return true;
    final String? releaseId = row.entityId;
    if (releaseId == null) return true;
    final String? releaseApp = appByReleaseId[releaseId];
    // إصدار مش معروف (اتشال؟) → بنسيب الإشعار، مش بنخبي حاجة من غير دليل.
    if (releaseApp == null) return true;
    return notificationVisibleInApp(releaseApp, appId: appId);
  }).toList(growable: false);
}
