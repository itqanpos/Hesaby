// test/company_banner_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/company_subscription.dart';
import 'package:hesabi/features/companies/presentation/providers/company_status_provider.dart';
import 'package:hesabi/shared/widgets/company_status_banner.dart';

CompanySubscription _sub({
  SubscriptionStatus status = SubscriptionStatus.active,
  DateTime? trialEndsAt,
  DateTime? subscribedUntil,
  bool isLifetime = false,
}) {
  return CompanySubscription(
    status: status,
    trialEndsAt: trialEndsAt,
    subscribedUntil: subscribedUntil,
    isLifetime: isLifetime,
  );
}

void main() {
  final DateTime now = DateTime.now().toUtc();
  const CompanyStatusInfo active =
      CompanyStatusInfo(status: CompanyStatus.active);

  group('companyBannerFor', () {
    test('a healthy subscription shows nothing', () {
      final CompanyBannerVisual v = companyBannerFor(
        info: active,
        sub: _sub(subscribedUntil: now.add(const Duration(days: 200))),
      );
      expect(v.kind, CompanyBannerKind.none);
      expect(v.actionLabel, isNull);
    });

    test('a lifetime licence never nags', () {
      final CompanyBannerVisual v = companyBannerFor(
        info: active,
        sub: _sub(subscribedUntil: DateTime.utc(2100, 1, 30), isLifetime: true),
      );
      expect(v.kind, CompanyBannerKind.none);
    });

    test('an expired subscription shows exactly one bar, with a renewal', () {
      final CompanyBannerVisual v = companyBannerFor(
        info: const CompanyStatusInfo(status: CompanyStatus.expired),
        sub: _sub(
          status: SubscriptionStatus.expired,
          subscribedUntil: now.subtract(const Duration(days: 2)),
        ),
      );
      expect(v.kind, CompanyBannerKind.expired);
      expect(v.title, contains('انتهى'));
      expect(v.actionLabel, 'تجديد');
    });

    test('a trial counts its remaining days', () {
      final CompanyBannerVisual v = companyBannerFor(
        info: active,
        sub: _sub(
          status: SubscriptionStatus.trial,
          trialEndsAt: now.add(const Duration(days: 7)),
        ),
      );
      expect(v.kind, CompanyBannerKind.trial);
      // daysRemaining truncates, so it reads 6 by the time the widget runs.
      expect(v.title, contains('6'));
      expect(v.actionLabel, 'ترقية');
      expect(v.subtitle, isNot(contains('يتوقف')));
    });

    test('a trial in its last three days turns into a warning', () {
      final CompanyBannerVisual v = companyBannerFor(
        info: active,
        sub: _sub(
          status: SubscriptionStatus.trial,
          trialEndsAt: now.add(const Duration(days: 1)),
        ),
      );
      expect(v.kind, CompanyBannerKind.trial);
      expect(v.subtitle, contains('قبل ما الحساب يتوقف'));
    });

    test('a suspension wins over an expired subscription', () {
      final CompanyBannerVisual v = companyBannerFor(
        info: const CompanyStatusInfo(
          status: CompanyStatus.suspended,
          reason: 'عدم سداد',
        ),
        sub: _sub(
          status: SubscriptionStatus.expired,
          subscribedUntil: now.subtract(const Duration(days: 9)),
        ),
      );
      expect(v.kind, CompanyBannerKind.suspended);
      expect(v.subtitle, contains('عدم سداد'));
      expect(v.actionLabel, isNull,
          reason: 'a suspension is lifted by the platform, not by renewing');
    });

    test('a paid period in its last days warns once', () {
      final CompanyBannerVisual v = companyBannerFor(
        info: active,
        sub: _sub(subscribedUntil: now.add(const Duration(days: 2))),
      );
      expect(v.kind, CompanyBannerKind.expiringSoon);
      expect(v.actionLabel, 'تجديد');
    });
  });
}
