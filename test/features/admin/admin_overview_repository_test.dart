// test/features/admin/admin_overview_repository_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/errors/app_exception.dart';
import 'package:hesabi/features/admin/data/repositories/admin_overview_repository.dart';

void main() {
  group('singleRowFromRpc', () {
    test('returns the row when the RPC answered with a map', () {
      final Map<String, Object?> row = singleRowFromRpc(
        <String, dynamic>{'total_companies': 12, 'total_revenue': 3400.5},
        rpc: 'get_super_admin_overview',
        label: 'ملخص المنصة',
      );

      expect(row['total_companies'], 12);
      expect(row['total_revenue'], 3400.5);
    });

    test('fails with a typed exception when the RPC answered with a list', () {
      // The screen renders one row; a list means the server shape changed and
      // the widget would otherwise fail on a cast with no useful message.
      expect(
        () => singleRowFromRpc(
          <dynamic>[],
          rpc: 'get_database_usage',
          label: 'استهلاك قاعدة البيانات',
        ),
        throwsA(isA<UnexpectedException>()),
      );
    });

    test('fails when the RPC answered with nothing', () {
      expect(
        () => singleRowFromRpc(
          null,
          rpc: 'get_super_admin_overview',
          label: 'ملخص المنصة',
        ),
        throwsA(isA<UnexpectedException>()),
      );
    });
  });
}
