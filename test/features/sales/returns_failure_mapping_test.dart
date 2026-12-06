// test/features/sales/returns_failure_mapping_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import 'package:hesabi/features/sales/data/datasources/sales_remote_datasource.dart';
import 'package:hesabi/features/sales/data/repositories/returns_repository_impl.dart';
import 'package:hesabi/features/sales/data/models/sale_return_model.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';

/// The database is the one that decides a return is not allowed: too many
/// items, a credit note without a customer, a return on an unconfirmed sale.
/// Those rejections arrive as PostgREST errors, and the cashier only sees the
/// screen if the error is translated into something the UI understands.
class _FakeSalesRemote extends SalesRemoteDataSource {
  _FakeSalesRemote() : super(null);

  Object? error;

  @override
  Future<SaleReturnModel> confirmReturn(String returnId) async {
    if (error != null) throw error!;
    throw StateError('confirmReturn should have thrown');
  }

  @override
  Future<SaleReturnModel> createReturn({
    required String companyId,
    required String branchId,
    String? saleId,
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    required String refundMethod,
    String? notes,
  }) async {
    if (error != null) throw error!;
    throw StateError('createReturn should have thrown');
  }

  @override
  Future<List<SaleReturnModel>> listReturns(
    String companyId, {
    String? branchId,
    String? saleId,
    String? status,
    int? limit,
  }) async {
    if (error != null) throw error!;
    return <SaleReturnModel>[];
  }
}

void main() {
  late _FakeSalesRemote remote;
  late ReturnsRepositoryImpl repo;

  setUp(() {
    remote = _FakeSalesRemote();
    repo = ReturnsRepositoryImpl(remote);
  });

  Future<ReturnFailureType> confirmFailure() async {
    try {
      await repo.confirmReturn('return-1');
      fail('expected a ReturnException');
    } on ReturnException catch (error) {
      return error.type;
    }
  }

  test('too many items is its own failure, not a generic error', () async {
    remote.error = supabase.PostgrestException(
      message: 'quantity exceeds remaining returnable quantity for item 12',
      code: '23514',
    );

    expect(await confirmFailure(), ReturnFailureType.excessiveQuantity);
  });

  test('a credit note without a customer is reported as such', () async {
    remote.error = supabase.PostgrestException(
      message: 'credit_note refund requires a customer',
      code: '23514',
    );

    expect(await confirmFailure(), ReturnFailureType.creditNoteRequiresCustomer);
  });

  test('an empty return is reported as empty', () async {
    remote.error = supabase.PostgrestException(
      message: 'cannot confirm a return without items',
      code: '23514',
    );

    expect(await confirmFailure(), ReturnFailureType.emptyReturn);
  });

  test('a return on an unconfirmed sale is reported as such', () async {
    remote.error = supabase.PostgrestException(
      message: 'return of a non-confirmed sale is not allowed',
      code: '23514',
    );

    expect(await confirmFailure(), ReturnFailureType.saleNotConfirmed);
  });

  test('editing a confirmed return is refused as immutable', () async {
    remote.error = supabase.PostgrestException(
      message: 'cannot modify a confirmed return',
      code: '23514',
    );

    expect(await confirmFailure(), ReturnFailureType.immutableConfirmedReturn);
  });

  test('a missing row is not found', () async {
    remote.error = supabase.PostgrestException(
      message: 'JSON object requested, multiple (or no) rows returned',
      code: 'PGRST116',
    );

    expect(await confirmFailure(), ReturnFailureType.notFound);
  });

  test('a permission error is unauthorized', () async {
    remote.error = supabase.PostgrestException(
      message: 'new row violates row-level security policy',
      code: '42501',
    );

    expect(await confirmFailure(), ReturnFailureType.unauthorized);
  });

  test('a foreign key rejection points at a missing reference', () async {
    remote.error = supabase.PostgrestException(
      message: 'insert or update violates foreign key constraint '
          'sale_return_items_sale_item_company_fk',
      code: '23503',
    );

    expect(await confirmFailure(), ReturnFailureType.referenceNotFound);
  });

  test('a dropped connection is a network failure, not unknown', () async {
    remote.error = Exception('SocketException: connection closed by peer');

    expect(await confirmFailure(), ReturnFailureType.network);
  });

  test('a row that cannot be parsed is an invalid response', () async {
    remote.error = const FormatException('sale_returns.total is not a number');

    expect(await confirmFailure(), ReturnFailureType.invalidResponse);
  });

  test('an unclassifiable database error stays unknown', () async {
    remote.error = supabase.PostgrestException(
      message: 'something nobody expected',
      code: 'XX000',
    );

    expect(await confirmFailure(), ReturnFailureType.unknown);
  });

  test('a create that the database rejects surfaces the same way', () async {
    remote.error = supabase.PostgrestException(
      message: 'credit_note refund requires a customer',
      code: '23514',
    );

    try {
      await repo.createReturn(
        companyId: 'company-1',
        branchId: 'branch-1',
        returnDate: DateTime(2026, 2, 10),
        items: <SaleReturnItemDraft>[
          SaleReturnItemDraft(
            productId: 'product-1',
            unitId: 'unit-1',
            quantity: 1,
            unitPrice: 10,
          ),
        ],
      );
      fail('expected a ReturnException');
    } on ReturnException catch (error) {
      expect(error.type, ReturnFailureType.creditNoteRequiresCustomer);
    }
  });
}
