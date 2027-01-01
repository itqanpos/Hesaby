// test/app_scoped_notifications_test.dart
//
// إشعارات كل تطبيق في صندوقه.
//
// محمد بعت سكرين شوت (١ يناير، ٥:١١ م) فيه إشعار «تحديث جديد متوفر:
// الإصدار 1.0» بتاع تطبيق المندوب جوه صفحة إشعارات حسابي، ومعاه زرار
// «تحديث الآن». الاختبار بيثبّت حاجتين:
//   1) صندوق حسابي بينادي الدالة بنطاق 'hesaby' — لو النطاق اتشال، إشعارات
//      المندوب ترجع تظهر تاني.
//   2) إصدار بيخص تطبيق تاني مايتحمّلش من هنا، حتى لو إشعاره اتسلّم قبل
//      ما النطاق يتصلح.

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:hesabi/features/notifications/data/app_scope.dart';
import 'package:hesabi/features/notifications/data/models/company_notification.dart';

void main() {
  group('باراميترات الصندوق', () {
    test('قايمة الإشعارات بتبعت نطاق حسابي دايمًا', () {
      final Map<String, dynamic> params = notificationListParams(
        companyId: 'co-1',
        limit: 50,
        onlyUnread: true,
      );

      expect(params['p_app'], 'hesaby');
      expect(params['p_company_id'], 'co-1');
      expect(params['p_limit'], 50);
      expect(params['p_only_unread'], true);
    });

    test('عدّاد غير المقروء بنفس النطاق — الجرس ما يعدّش صفوف مخفية', () {
      final Map<String, dynamic> params = unreadCountParams(companyId: 'co-1');

      expect(params['p_app'], 'hesaby');
      expect(params['p_company_id'], 'co-1');
    });

    test('الباراميترات القديمة من غير نطاق (للرجوع بس)', () {
      final Map<String, dynamic> params = legacyNotificationListParams(
        companyId: 'co-1',
        limit: 20,
        onlyUnread: false,
      );

      expect(params.containsKey('p_app'), isFalse);
      expect(legacyUnreadCountParams(companyId: 'co-1').containsKey('p_app'),
          isFalse);
    });
  });

  group('ظهور الإشعار في التطبيق', () {
    test('إشعار عام (app = null) بيظهر في التطبيقين', () {
      expect(notificationVisibleInApp(null), isTrue);
      expect(notificationVisibleInApp(''), isTrue);
      expect(notificationVisibleInApp('   '), isTrue);
    });

    test('إشعار حسابي بيظهر في حسابي بس', () {
      expect(notificationVisibleInApp('hesaby'), isTrue);
      expect(notificationVisibleInApp('rep'), isFalse);
    });

    test('نطاق تطبيق تاني بيتحسب لوحده', () {
      expect(notificationVisibleInApp('rep', appId: 'rep'), isTrue);
      expect(notificationVisibleInApp('hesaby', appId: 'rep'), isFalse);
    });
  });

  _fallbackGroup();

  group('الرجوع للدالة القديمة', () {
    test('دالة مش موجودة على القاعدة (PGRST202) = رجوع', () {
      expect(
        isMissingAppScopedFunction(
          const PostgrestException(
            message: 'Could not find the function public.my_notifications_app',
            code: 'PGRST202',
          ),
        ),
        isTrue,
      );
    });

    test('42883 من Postgres = رجوع', () {
      expect(
        isMissingAppScopedFunction(
          const PostgrestException(
            message: 'function does not exist',
            code: '42883',
          ),
        ),
        isTrue,
      );
    });

    test('رسالة من غير كود لسه بتتعرف', () {
      expect(
        isMissingAppScopedFunction(
          const PostgrestException(
            message: 'Could not find the function public.my_notifications_app',
          ),
        ),
        isTrue,
      );
    });

    test('خطأ شبكة أو صلاحيات مش سبب للرجوع', () {
      expect(
        isMissingAppScopedFunction(
          const PostgrestException(message: 'permission denied', code: '42501'),
        ),
        isFalse,
      );
      expect(isMissingAppScopedFunction(Exception('socket closed')), isFalse);
    });
  });
}

CompanyNotification _row({
  required String type,
  String? entityId,
  String id = 'n1',
}) =>
    CompanyNotification(
      id: id,
      companyId: 'co-1',
      type: type,
      severity: NotificationSeverity.info,
      title: 'عنوان',
      body: 'نص',
      route: null,
      entityId: entityId,
      createdAt: DateTime(2027, 1, 1),
      isRead: false,
    );

void _fallbackGroup() {
  group('فلترة التحديث قبل تنفيذ الميجريشن', () {
    test('إشعار تحديث المندوب بيتشال من صندوق حسابي', () {
      final List<CompanyNotification> rows = <CompanyNotification>[
        _row(type: 'app_update', entityId: 'rel-rep', id: 'a'),
        _row(type: 'app_update', entityId: 'rel-hesaby', id: 'b'),
        _row(type: 'low_stock', entityId: 'prod-1', id: 'c'),
      ];

      final List<CompanyNotification> kept = dropForeignUpdateNotifications(
        rows,
        <String, String>{'rel-rep': 'rep', 'rel-hesaby': 'hesaby'},
      );

      expect(kept.map((CompanyNotification n) => n.id), <String>['b', 'c']);
    });

    test('إصدار مش معروف مايتخباش', () {
      final List<CompanyNotification> kept = dropForeignUpdateNotifications(
        <CompanyNotification>[_row(type: 'app_update', entityId: 'gone')],
        <String, String>{},
      );

      expect(kept, hasLength(1));
    });

    test('إشعار تحديث من غير إصدار مايتشالش', () {
      final List<CompanyNotification> kept = dropForeignUpdateNotifications(
        <CompanyNotification>[_row(type: 'app_update')],
        <String, String>{},
      );

      expect(kept, hasLength(1));
    });

    test('إشعارات مش تحديث مابتتأثرش بالفلتر', () {
      final List<CompanyNotification> kept = dropForeignUpdateNotifications(
        <CompanyNotification>[
          _row(type: 'sale_created', entityId: 'rel-rep', id: 'x'),
        ],
        <String, String>{'rel-rep': 'rep'},
      );

      expect(kept, hasLength(1));
    });
  });
}
