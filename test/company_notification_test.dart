// test/company_notification_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/notifications/data/models/company_notification.dart';

Map<String, dynamic> _row({
  Object? severity = 'warning',
  Object? isRead = false,
  Object? createdAt = '2026-12-08T06:30:00Z',
  Object? body = 'المتبقي 2 — الحد الأدنى 5',
  Object? route = 'inventory',
}) {
  return <String, dynamic>{
    'id': 'n1',
    'company_id': 'c1',
    'type': 'low_stock',
    'severity': severity,
    'title': 'مخزون منخفض: صنف',
    'body': body,
    'route': route,
    'entity_id': 'p1',
    'created_at': createdAt,
    'is_read': isRead,
  };
}

void main() {
  group('CompanyNotification.fromMap', () {
    test('reads every column of a notification row', () {
      final CompanyNotification notification =
          CompanyNotification.fromMap(_row());

      expect(notification.id, 'n1');
      expect(notification.companyId, 'c1');
      expect(notification.type, 'low_stock');
      expect(notification.severity, NotificationSeverity.warning);
      expect(notification.title, 'مخزون منخفض: صنف');
      expect(notification.body, 'المتبقي 2 — الحد الأدنى 5');
      expect(notification.route, 'inventory');
      expect(notification.entityId, 'p1');
      expect(notification.isRead, isFalse);
      expect(notification.createdAt.isUtc, isFalse);
      expect(notification.createdAt.toUtc(), DateTime.utc(2026, 12, 8, 6, 30));
    });

    test('an unknown severity falls back to info', () {
      expect(
        CompanyNotification.fromMap(_row(severity: 'loud')).severity,
        NotificationSeverity.info,
      );
      expect(
        CompanyNotification.fromMap(_row(severity: null)).severity,
        NotificationSeverity.info,
      );
    });

    test('a missing is_read counts as unread', () {
      expect(
        CompanyNotification.fromMap(_row(isRead: null)).isRead,
        isFalse,
      );
    });

    test('optional fields may be null', () {
      final CompanyNotification notification = CompanyNotification.fromMap(
        _row(body: null, route: null),
      );
      expect(notification.body, isNull);
      expect(notification.route, isNull);
    });

    test('an unparseable date does not throw', () {
      final CompanyNotification notification =
          CompanyNotification.fromMap(_row(createdAt: 'not-a-date'));
      expect(notification.createdAt, isA<DateTime>());
    });
  });

  group('CompanyNotification.copyWith', () {
    test('only flips the read flag and keeps everything else', () {
      final CompanyNotification original = CompanyNotification.fromMap(_row());
      final CompanyNotification read = original.copyWith(isRead: true);

      expect(read.isRead, isTrue);
      expect(read.id, original.id);
      expect(read.title, original.title);
      expect(read.severity, original.severity);
      expect(read.createdAt, original.createdAt);
    });
  });

  group('NotificationSeverity.fromValue', () {
    test('maps the three known values', () {
      expect(
        NotificationSeverity.fromValue('info'),
        NotificationSeverity.info,
      );
      expect(
        NotificationSeverity.fromValue('warning'),
        NotificationSeverity.warning,
      );
      expect(
        NotificationSeverity.fromValue('critical'),
        NotificationSeverity.critical,
      );
    });
  });
}
