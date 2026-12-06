// test/admin_company_directory_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/admin/data/models/admin_company_directory.dart';

void main() {
  const AdminSubscriptionPlan monthly = AdminSubscriptionPlan(
    id: 'plan-monthly',
    name: 'monthly',
    label: 'اشتراك شهري',
    price: 150,
    durationDays: 30,
  );

  const AdminSubscriptionPlan lifetime = AdminSubscriptionPlan(
    id: 'plan-lifetime',
    name: 'lifetime',
    label: 'ترخيص مدى الحياة',
    price: 5000,
  );

  group('subscriptionExpiryFor', () {
    final DateTime now = DateTime(2026, 12, 6, 12);

    test('a lifetime plan has no end date', () {
      expect(
        subscriptionExpiryFor(
          plan: lifetime,
          now: now,
          currentEnd: DateTime(2026, 1, 1),
        ),
        isNull,
      );
    });

    test('an active subscription keeps its remaining days', () {
      final DateTime currentEnd = DateTime(2026, 12, 20, 12);
      expect(
        subscriptionExpiryFor(plan: monthly, now: now, currentEnd: currentEnd),
        DateTime(2027, 1, 19, 12),
      );
    });

    test('an expired subscription restarts from now', () {
      expect(
        subscriptionExpiryFor(
          plan: monthly,
          now: now,
          currentEnd: DateTime(2026, 11, 1),
        ),
        DateTime(2027, 1, 5, 12),
      );
    });

    test('a company with no end date restarts from now', () {
      expect(
        subscriptionExpiryFor(plan: monthly, now: now),
        DateTime(2027, 1, 5, 12),
      );
    });
  });

  group('AdminCompanyDirectoryEntry.fromMap', () {
    test('reads the fields the directory shows', () {
      final entry = AdminCompanyDirectoryEntry.fromMap(<String, dynamic>{
        'id': 'c1',
        'name': 'شركه حمزة',
        'is_active': true,
        'subscription_status': 'active',
        'created_at': '2026-10-25T08:10:00+00',
        'subscription_end': '2026-11-24T08:10:00+00',
        'suspension_reason': null,
      });

      expect(entry.name, 'شركه حمزة');
      expect(entry.isActive, isTrue);
      expect(entry.subscriptionStatus, 'active');
      expect(entry.createdAt.toUtc(), DateTime.utc(2026, 10, 25, 8, 10));
      expect(entry.subscriptionEnd?.toUtc(), DateTime.utc(2026, 11, 24, 8, 10));
    });

    test('a missing end date stays null instead of becoming now', () {
      final entry = AdminCompanyDirectoryEntry.fromMap(<String, dynamic>{
        'id': 'c2',
        'name': 'شركة بدون اشتراك',
        'created_at': '2026-10-25 08:10:00',
      });

      expect(entry.subscriptionEnd, isNull);
      expect(entry.subscriptionStatus, 'trial');
      expect(entry.isActive, isTrue);
      expect(entry.createdAt.toUtc(), DateTime.utc(2026, 10, 25, 8, 10));
    });
  });

  group('AdminCompanyPayment.fromMap', () {
    test('translates the stored method and keeps notes', () {
      final payment = AdminCompanyPayment.fromMap(<String, dynamic>{
        'amount': 1500,
        'created_at': '2026-11-01T09:30:00+00',
        'payment_method': 'bank',
        'notes': 'تجديد سنوي',
      });

      expect(payment.amount, 1500);
      expect(payment.methodLabel, 'تحويل بنكي');
      expect(payment.notes, 'تجديد سنوي');
    });

    test('an unknown method shows as stored rather than disappearing', () {
      final payment = AdminCompanyPayment.fromMap(<String, dynamic>{
        'amount': 100,
        'created_at': '2026-11-01T09:30:00+00',
        'payment_method': 'wallet',
      });

      expect(payment.methodLabel, 'wallet');
    });
  });
}
