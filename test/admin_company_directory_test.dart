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

  group('billingCycleFor', () {
    test('a plan without a duration is a lifetime licence', () {
      expect(billingCycleFor(lifetime), 'lifetime');
    });

    test('a year or more counts as yearly', () {
      const AdminSubscriptionPlan yearly = AdminSubscriptionPlan(
        id: 'plan-yearly',
        name: 'yearly',
        label: 'اشتراك سنوي',
        price: 1500,
        durationDays: 365,
      );
      expect(billingCycleFor(yearly), 'yearly');
    });

    test('anything shorter is monthly', () {
      expect(billingCycleFor(monthly), 'monthly');
    });
  });

  group('renewalCompanyUpdate', () {
    test('never writes plan_id (companies_plan_id_valid allows basic/pro only)',
        () {
      final Map<String, dynamic> update = renewalCompanyUpdate(
        plan: monthly,
        expiry: DateTime.utc(2027, 1, 5),
      );
      expect(update.containsKey('plan_id'), isFalse);
      expect(update['billing_cycle'], 'monthly');
      expect(update['subscribed_until'], '2027-01-05T00:00:00.000Z');
      expect(update['is_lifetime'], isFalse);
    });

    test('a lifetime plan leaves billing_cycle alone and sets is_lifetime', () {
      final Map<String, dynamic> update =
          renewalCompanyUpdate(plan: lifetime);
      expect(update.containsKey('billing_cycle'), isFalse);
      expect(update.containsKey('plan_id'), isFalse);
      expect(update['is_lifetime'], isTrue);
    });
  });

  group('renewalNote', () {
    test('names the plan and the date it ends', () {
      expect(
        renewalNote(plan: monthly, expiry: DateTime.utc(2027, 1, 5, 22)),
        'تجديد — اشتراك شهري — ينتهي 2027-01-05',
      );
    });

    test('a lifetime plan says so instead of a date', () {
      expect(
        renewalNote(plan: lifetime),
        'تجديد — ترخيص مدى الحياة — مدى الحياة',
      );
    });
  });

  group('subscriptionStatusLabel', () {
    test('the raw column value never reaches the operator', () {
      expect(subscriptionStatusLabel('trial'), 'تجربة');
      expect(subscriptionStatusLabel('active'), 'نشط');
      expect(subscriptionStatusLabel('expired'), 'منتهي');
      expect(subscriptionStatusLabel('cancelled'), 'ملغى');
    });

    test('an unknown value is shown as it is instead of vanishing', () {
      expect(subscriptionStatusLabel('paused'), 'paused');
    });
  });

  group('normalizeTier', () {
    test('null and empty mean "leave plan_id alone"', () {
      expect(normalizeTier(null), isNull);
      expect(normalizeTier('   '), isNull);
    });

    test('the two values the table accepts pass through', () {
      expect(normalizeTier('basic'), 'basic');
      expect(normalizeTier(' pro '), 'pro');
    });

    test('anything else is rejected before it reaches the database', () {
      // companies_plan_id_valid allows only NULL, basic, pro. A plan row uuid
      // is what broke the renewal in production.
      expect(
        () => normalizeTier('3f1c2b4a-0000-4000-8000-000000000000'),
        throwsArgumentError,
      );
      expect(() => normalizeTier('lifetime'), throwsArgumentError);
      expect(() => normalizeTier('PRO'), throwsArgumentError);
    });
  });

  group('renewalRpcParams', () {
    final DateTime expiry = DateTime.utc(2027, 1, 5);

    test('sends the five original arguments and a null tier by default', () {
      final Map<String, dynamic> params = renewalRpcParams(
        companyId: 'c1',
        plan: monthly,
        expiry: expiry,
      );

      expect(params['p_company_id'], 'c1');
      expect(params['p_plan_id'], 'plan-monthly');
      expect(params['p_plan_name'], 'اشتراك شهري');
      expect(params['p_amount'], 150);
      expect(params['p_expiry_date'], '2027-01-05T00:00:00.000Z');
      // The key must be absent, not null: PostgREST matches the function by
      // the parameter names it receives, so an explicit null would make the
      // call unresolvable on a database without migration 008.
      expect(params.containsKey('p_tier'), isFalse);
    });

    test('carries the tier the operator picked', () {
      final Map<String, dynamic> params = renewalRpcParams(
        companyId: 'c1',
        plan: monthly,
        expiry: expiry,
        tier: 'basic',
      );

      expect(params['p_tier'], 'basic');
    });

    test('a lifetime renewal sends no expiry date', () {
      final Map<String, dynamic> params = renewalRpcParams(
        companyId: 'c1',
        plan: lifetime,
        expiry: null,
        tier: 'pro',
      );

      expect(params['p_expiry_date'], isNull);
      expect(params['p_tier'], 'pro');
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
        'subscribed_until': '2026-11-24T08:10:00+00',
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

    test('a trial company ends when its trial ends', () {
      final entry = AdminCompanyDirectoryEntry.fromMap(<String, dynamic>{
        'id': 'c3',
        'name': 'شركة في التجربة',
        'trial_ends_at': '2026-12-13T00:00:00+00',
      });

      expect(entry.subscriptionEnd?.toUtc(), DateTime.utc(2026, 12, 13));
      expect(entry.subscriptionStatus, 'trial');
    });

    test('reads the tier so the renewal dialog can pre-select it', () {
      final entry = AdminCompanyDirectoryEntry.fromMap(<String, dynamic>{
        'id': 'c5',
        'name': 'شركة برو',
        'plan_id': 'pro',
      });

      expect(entry.planId, 'pro');
    });

    test('a paid end date wins over the trial one', () {
      final entry = AdminCompanyDirectoryEntry.fromMap(<String, dynamic>{
        'id': 'c4',
        'name': 'شركة مدفوعة',
        'subscribed_until': '2027-01-05T00:00:00+00',
        'trial_ends_at': '2026-12-13T00:00:00+00',
      });

      expect(entry.subscriptionEnd?.toUtc(), DateTime.utc(2027, 1, 5));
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
