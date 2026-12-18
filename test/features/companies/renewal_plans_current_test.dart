import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/companies/domain/entities/plan_offer.dart';
import 'package:hesabi/features/companies/presentation/pages/renewal_plans_page.dart';

const List<PlanOffer> _offers = <PlanOffer>[
  PlanOffer(
    code: 'shop_monthly',
    planRowId: 'p1',
    label: 'المحل — شهري',
    name: 'المحل',
    price: 299,
  ),
  PlanOffer(
    code: 'distributor_monthly',
    planRowId: 'p3',
    label: 'الموزع — شهري',
    name: 'الموزع',
    price: 599,
  ),
];

void main() {
  group('الباقة الحالية في شاشة التجديد', () {
    test('باقة موجودة في الكتالوج بتتطابق بالاسم', () {
      expect(matchCurrentOffer(_offers, 'المحل')?.code, 'shop_monthly');
    });

    test('باقة قديمة مش في الكتالوج مابتتطابقش', () {
      expect(matchCurrentOffer(_offers, 'الأساسية'), isNull);
    });

    test('اسم فاضي أو null مابيطابقش حاجة', () {
      expect(matchCurrentOffer(_offers, null), isNull);
      expect(matchCurrentOffer(_offers, '   '), isNull);
    });

    test('أقرب باقة للقديمة هي الأرخص', () {
      expect(nearestOfferByPrice(_offers)?.code, 'shop_monthly');
    });

    test('باقة من غير سعر مابتتحسبش أقرب باقة', () {
      const List<PlanOffer> mixed = <PlanOffer>[
        PlanOffer(code: 'custom', planRowId: 'p9', label: 'مخصص', name: 'مخصص'),
        PlanOffer(
          code: 'shop',
          planRowId: 'p1',
          label: 'المحل — شهري',
          name: 'المحل',
          price: 299,
        ),
      ];
      expect(nearestOfferByPrice(mixed)?.code, 'shop');
    });
  });
}
