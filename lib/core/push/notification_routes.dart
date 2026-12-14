// lib/core/push/notification_routes.dart

/// خرائط مسارات الإشعارات: القيمة اللي بيكتبها السيرفر في `notifications.route`
/// → المسار الداخلي في التطبيق.
///
/// نفس الخريطة موجودة في `supabase/functions/send-push/index.ts` عشان لينك
/// الضغطة والتوجيه جوه التطبيق يوصلوا لنفس الشاشة. أي تعديل هنا لازم يقابله
/// تعديل هناك، والعكس.
///
/// القيمة غير المعروفة بتروح لصفحة الإشعارات: المستخدم يشوف الإشعار اللي
/// داس عليه بدل ما يتودّى لشاشة غلط.
abstract final class NotificationRoutes {
  /// صفحة الإشعارات، ودي كمان الـfallback.
  static const String notifications = '/notifications';

  /// خرائط تطبيق «حسابي» (لوحة التحكم).
  static const Map<String, String> _hesaby = <String, String>{
    'inventory': '/inventory',
    // `/invoices` مجرد alias بيعمل redirect لـ`/sales`؛ بنروح للمسار النهائي.
    'sales': '/sales',
    'custody-requests': '/custody/requests',
    'custody': '/custody/me',
    'subscription': '/subscription',
    'release': notifications,
  };

  /// خرائط تطبيق المندوب: مساراته مختلفة تمامًا، وفيه شاشات مش موجودة في
  /// لوحة التحكم (وردية، تحصيل، زيارات).
  static const Map<String, String> _rep = <String, String>{
    'inventory': '/custody',
    'sales': '/invoices',
    'custody-requests': '/custody',
    'custody': '/custody',
    'subscription': '/settings',
    'shift': '/shifts',
    'collections': '/collections',
    'release': notifications,
  };

  /// المسار الداخلي للقيمة [route] في تطبيق [app] (`hesaby` أو `rep`).
  static String pathFor(String? route, {required String app}) {
    final String key = (route ?? '').trim();
    final Map<String, String> map = app == 'rep' ? _rep : _hesaby;
    return map[key] ?? notifications;
  }
}
