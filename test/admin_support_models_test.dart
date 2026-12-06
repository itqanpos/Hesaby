// test/admin_support_models_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/admin/data/models/admin_audit_log_entry.dart';
import 'package:hesabi/features/admin/data/models/admin_dates.dart';
import 'package:hesabi/features/admin/data/models/admin_notification.dart';
import 'package:hesabi/features/admin/data/models/support_ticket.dart';

void main() {
  group('AdminSupportTicket', () {
    test('reads the joined company name and the Arabic labels', () {
      final ticket = AdminSupportTicket.fromMap(<String, dynamic>{
        'id': 't1',
        'subject': 'طلب تجديد اشتراك',
        'description': 'العميل يرغب في تجديد الاشتراك.',
        'status': 'in_progress',
        'priority': 'high',
        'created_at': '2026-10-25 13:24:00+00',
        'companies': <String, dynamic>{'name': 'شركه حمزة'},
      });

      expect(ticket.companyName, 'شركه حمزة');
      expect(ticket.statusLabel, 'قيد المعالجة');
      expect(ticket.priorityLabel, 'عالية');
      expect(ticket.createdAt.toUtc(), DateTime.utc(2026, 10, 25, 13, 24));
    });

    test('an unknown status shows as stored instead of disappearing', () {
      final ticket = AdminSupportTicket.fromMap(<String, dynamic>{
        'id': 't2',
        'status': 'waiting_on_customer',
        'created_at': '2026-10-25T13:24:00Z',
      });

      expect(ticket.statusLabel, 'waiting_on_customer');
      expect(ticket.priorityLabel, 'متوسطة');
      expect(ticket.companyName, isNull);
      expect(ticket.subject, 'بدون عنوان');
    });
  });

  group('AdminTicketReply', () {
    test('separates admin replies from customer messages', () {
      final reply = AdminTicketReply.fromMap(<String, dynamic>{
        'id': 'r1',
        'message': 'تم التجديد',
        'is_admin_reply': true,
        'created_at': '2026-10-25T14:00:00Z',
      });

      expect(reply.isAdminReply, isTrue);
      expect(reply.message, 'تم التجديد');
    });
  });

  group('AdminNotification', () {
    test('an unread notification defaults to unread with the system type', () {
      final notification = AdminNotification.fromMap(<String, dynamic>{
        'id': 'n1',
        'title': 'تذكرة دعم جديدة',
        'message': 'شركه حمزة أرسلت تذكرة',
        'created_at': '2026-10-25T13:24:00Z',
      });

      expect(notification.isRead, isFalse);
      expect(notification.type, 'system');
    });
  });

  group('AdminAuditLogEntry', () {
    test('falls back to "غير معروف" when the actor is missing', () {
      final entry = AdminAuditLogEntry.fromMap(<String, dynamic>{
        'id': 'a1',
        'action': 'user.update',
        'entity_type': 'user',
        'created_at': '2026-10-25T13:24:00Z',
      });

      expect(entry.actorEmail, 'غير معروف');
      expect(entry.entityLabel, isNull);
      expect(entry.metadata, isNull);
    });
  });

  group('parseAdminDate', () {
    test('keeps a broken value null so the UI can print blank', () {
      expect(parseAdminDate(''), isNull);
      expect(parseAdminDate(42), isNull);
      expect(parseAdminDate('2026-10-25T13:24:00Z')?.toUtc(),
          DateTime.utc(2026, 10, 25, 13, 24));
    });
  });
}
