// test/admin_company_actions_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/admin/presentation/dialogs/admin_company_actions_dialog.dart';

void main() {
  group('effectOf', () {
    test('each action maps to the thing its label promises', () {
      expect(
        effectOf(AdminSubscriptionAction.renew),
        AdminActionEffect.renewSubscription,
      );
      expect(
        effectOf(AdminSubscriptionAction.suspend),
        AdminActionEffect.suspendCompany,
      );
      expect(
        effectOf(AdminSubscriptionAction.unsuspend),
        AdminActionEffect.unsuspendCompany,
      );
      expect(
        effectOf(AdminSubscriptionAction.cancel),
        AdminActionEffect.cancelSubscription,
      );
      expect(
        effectOf(AdminSubscriptionAction.viewPayments),
        AdminActionEffect.showPayments,
      );
    });

    test('only renew extends a subscription', () {
      // The companies page used to send every non-cancel action down the
      // renewal branch, so "view payments", "unblock" and "block" each set
      // subscription_status = active and pushed subscribed_until 30 days out.
      final List<AdminSubscriptionAction> notRenewals =
          AdminSubscriptionAction.values
              .where((AdminSubscriptionAction a) =>
                  a != AdminSubscriptionAction.renew)
              .toList(growable: false);

      expect(notRenewals, hasLength(4));
      for (final AdminSubscriptionAction action in notRenewals) {
        expect(
          effectOf(action),
          isNot(AdminActionEffect.renewSubscription),
          reason: '$action must not be treated as a renewal',
        );
      }
    });

    test('every action has its own effect, so none can be mistaken', () {
      final Set<AdminActionEffect> effects =
          AdminSubscriptionAction.values.map(effectOf).toSet();
      expect(effects, hasLength(AdminSubscriptionAction.values.length));
    });
  });
}
