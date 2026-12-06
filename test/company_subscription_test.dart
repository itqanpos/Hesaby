// test/company_subscription_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_subscription.dart';

Company _company({
  String status = 'active',
  DateTime? trialEndsAt,
  DateTime? subscribedUntil,
  String? planId,
  String? billingCycle,
  bool isLifetime = false,
}) {
  final DateTime created = DateTime.utc(2026, 10, 25);
  return Company(
    id: 'c1',
    name: 'شركه حمزة',
    currency: 'EGP',
    timezone: 'Africa/Cairo',
    isActive: true,
    createdAt: created,
    updatedAt: created,
    subscriptionStatus: status,
    trialEndsAt: trialEndsAt,
    subscribedUntil: subscribedUntil,
    planId: planId,
    billingCycle: billingCycle,
    isLifetime: isLifetime,
  );
}

void main() {
  final DateTime now = DateTime.now().toUtc();

  group('CompanySubscription.fromCompany', () {
    test('a lifetime flag keeps the account active with no end date', () {
      final CompanySubscription sub =
          CompanySubscription.fromCompany(_company(isLifetime: true));

      expect(sub.status, SubscriptionStatus.active);
      expect(sub.isLifetime, isTrue);
      expect(sub.isBlocked, isFalse);
      expect(sub.daysRemaining, isNull);
      expect(sub.planLabel, 'مدى الحياة');
    });

    test('a subscribed_until in 2100 is a lifetime licence, not 26718 days', () {
      final CompanySubscription sub = CompanySubscription.fromCompany(
        _company(subscribedUntil: DateTime.utc(2100, 1, 30)),
      );

      expect(sub.status, SubscriptionStatus.active);
      expect(sub.isLifetime, isTrue);
      expect(sub.daysRemaining, isNull);
      expect(sub.isExpiringSoon, isFalse);
    });

    test('a paid period in the future still counts its days', () {
      final CompanySubscription sub = CompanySubscription.fromCompany(
        _company(
          subscribedUntil: now.add(const Duration(days: 30)),
          billingCycle: 'monthly',
        ),
      );

      expect(sub.status, SubscriptionStatus.active);
      expect(sub.isLifetime, isFalse);
      expect(sub.daysRemaining, inInclusiveRange(28, 30));
    });

    test('a paid period in the past is expired', () {
      final CompanySubscription sub = CompanySubscription.fromCompany(
        _company(subscribedUntil: now.subtract(const Duration(days: 1))),
      );

      expect(sub.status, SubscriptionStatus.expired);
      expect(sub.isBlocked, isTrue);
    });

    test('a trial counts down from trial_ends_at', () {
      final CompanySubscription sub = CompanySubscription.fromCompany(
        _company(
          status: 'trial',
          trialEndsAt: now.add(const Duration(days: 7)),
        ),
      );

      expect(sub.status, SubscriptionStatus.trial);
      expect(sub.daysRemaining, inInclusiveRange(6, 7));
      expect(sub.planLabel, 'تجربة مجانية');
    });
  });

  group('CompanySubscription.planLabel', () {
    test('an unrecognised plan_id falls back to the billing cycle', () {
      final CompanySubscription sub = CompanySubscription.fromCompany(
        _company(
          subscribedUntil: now.add(const Duration(days: 200)),
          planId: '3f1c2b4a-0000-4000-8000-000000000000',
          billingCycle: 'yearly',
        ),
      );

      expect(sub.plan, isNull, reason: 'a uuid is not a known tier');
      expect(sub.planLabel, 'اشتراك سنوي');
    });

    test('a known tier still wins over the cycle', () {
      final CompanySubscription sub = CompanySubscription.fromCompany(
        _company(
          subscribedUntil: now.add(const Duration(days: 200)),
          planId: 'pro',
          billingCycle: 'yearly',
        ),
      );

      expect(sub.planLabel, 'برو');
    });
  });
}
