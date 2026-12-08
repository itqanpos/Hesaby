// test/features/sales/sale_seller_label_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/presentation/seller_names.dart';

/// Every invoice shows who sold it. A sale stores the seller as `created_by`
/// (an auth user id), so these pin how that id becomes a readable label:
/// a real name when the profile is readable, and an honest fallback when it
/// is not, never an invented name.
void main() {
  group('saleSellerLabel', () {
    test('shows the profile name of the seller', () {
      expect(
        saleSellerLabel(
          createdBy: 'user-1',
          names: const <String, String>{'user-1': 'محمد'},
          currentUserId: 'user-2',
        ),
        'محمد',
      );
    });

    test('marks the signed-in user as the seller', () {
      expect(
        saleSellerLabel(
          createdBy: 'user-1',
          names: const <String, String>{'user-1': 'محمد'},
          currentUserId: 'user-1',
        ),
        'محمد (أنت)',
      );
    });

    test('falls back to the short id when the name is not readable', () {
      expect(
        saleSellerLabel(
          createdBy: '9f8e7d6c-1111-2222-3333-444455556666',
          names: const <String, String>{},
          currentUserId: 'user-2',
        ),
        'مستخدم 556666',
      );
    });

    test('says أنت for the signed-in user without a readable name', () {
      expect(
        saleSellerLabel(
          createdBy: 'user-1',
          names: const <String, String>{},
          currentUserId: 'user-1',
        ),
        'أنت',
      );
    });

    test('says غير معروف when the invoice records no seller', () {
      expect(
        saleSellerLabel(createdBy: null, names: const <String, String>{}),
        unknownSellerLabel,
      );
      expect(
        saleSellerLabel(createdBy: '   ', names: const <String, String>{}),
        unknownSellerLabel,
      );
    });
  });
}
