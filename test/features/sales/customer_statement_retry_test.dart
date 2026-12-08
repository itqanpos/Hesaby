// test/features/sales/customer_statement_retry_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import 'package:hesabi/features/sales/data/datasources/sales_remote_datasource.dart';
import 'package:hesabi/features/sales/data/models/sale_models.dart';
import 'package:hesabi/features/sales/data/repositories/customer_repository_impl.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';

/// The statement is assembled from six round trips. When one of them fails
/// because the database was busy, the screen must not end in a generic
/// "something unexpected happened": that failure is named, and one automatic
/// second attempt happens before the customer sees an error.
class _FakeStatementRemote extends SalesRemoteDataSource {
  _FakeStatementRemote() : super(null);

  /// Every call to [getCustomer] — the first thing the statement fetches.
  int getCustomerCalls = 0;

  Object firstError = StateError('unused');
  Object secondError = StateError('second attempt reached');

  @override
  Future<CustomerModel> getCustomer(String customerId) async {
    getCustomerCalls++;
    throw getCustomerCalls == 1 ? firstError : secondError;
  }
}

void main() {
  late _FakeStatementRemote remote;
  late CustomerRepositoryImpl repo;

  setUp(() {
    remote = _FakeStatementRemote();
    repo = CustomerRepositoryImpl(remote);
  });

  test('a statement timeout is retried once before it surfaces', () async {
    remote.firstError = supabase.PostgrestException(
      message: 'canceling statement due to statement timeout',
      code: '57014',
    );

    await expectLater(
      repo.buildStatement(customerId: 'customer-1'),
      throwsA(isA<CustomerException>()),
    );

    expect(
      remote.getCustomerCalls,
      2,
      reason: 'a transient failure gets one more attempt',
    );
  });

  test('a busy connection pool is retried once', () async {
    remote.firstError = supabase.PostgrestException(
      message: 'Timed out acquiring connection from connection pool',
      code: 'PGRST003',
    );

    await expectLater(
      repo.buildStatement(customerId: 'customer-1'),
      throwsA(isA<CustomerException>()),
    );

    expect(remote.getCustomerCalls, 2);
  });

  test('a rejected request is not retried', () async {
    remote.firstError = supabase.PostgrestException(
      message: 'new row violates check constraint',
      code: '23514',
    );

    await expectLater(
      repo.buildStatement(customerId: 'customer-1'),
      throwsA(isA<CustomerException>()),
    );

    expect(
      remote.getCustomerCalls,
      1,
      reason: 'a constraint violation will fail the same way again',
    );
  });

  test('a statement timeout reads as a busy server, not a generic error',
      () async {
    final supabase.PostgrestException timeout = supabase.PostgrestException(
      message: 'canceling statement due to statement timeout',
      code: '57014',
    );
    remote.firstError = timeout;
    remote.secondError = timeout;

    try {
      await repo.buildStatement(customerId: 'customer-1');
      fail('buildStatement should have thrown');
    } on CustomerException catch (error) {
      expect(error.type, CustomerFailureType.serverBusy);
      expect(remote.getCustomerCalls, 2);
    }
  });
}
