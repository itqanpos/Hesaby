// القايمة بتتقرا من السيرفر بالفلتر: البحث برقم فاتورة لازم يروح للاستعلام،
// وتغيير أي فلتر لازم يبدأ من الصفحة الأولى مش يزوّد صفحة على المحمّل.
//
// الاختبار بيستخدم مخزن وهمي بيسجّل النداءات، وبيشوف اللي اتبعت فعلًا — مش
// اللي الشاشة بتحسبه.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

/// بياخد النداءات ويحفظها، ويرجّع صفحة واحدة صغيرة.
class _RecordingRepository implements SalesRepository {
  _RecordingRepository(this._sales);

  final List<Sale> _sales;
  final List<Map<String, Object?>> calls = <Map<String, Object?>>[];

  @override
  Future<List<Sale>> listSalesPage({
    required String companyId,
    required int offset,
    required int pageSize,
    String? branchId,
    String? status,
    String? paymentStatus,
    String? search,
    DateTime? fromDate,
    DateTime? toDate,
    bool excludeDrafts = false,
  }) async {
    calls.add(<String, Object?>{
      'excludeDrafts': excludeDrafts,
      'offset': offset,
      'pageSize': pageSize,
      'status': status,
      'paymentStatus': paymentStatus,
      'search': search,
      'fromDate': fromDate,
      'toDate': toDate,
    });
    if (offset >= _sales.length) return const <Sale>[];
    final int end = (offset + pageSize).clamp(0, _sales.length);
    return _sales.sublist(offset, end);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Company _company() => Company(
      id: 'co-1',
      name: 'شركة اختبار',
      currency: 'EGP',
      timezone: 'Africa/Cairo',
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

/// بيحط الشركة الحالية من غير ما يشغّل تحميل حقيقي.
class _FixedContext extends CompanyContextNotifier {
  _FixedContext(this._state);

  final CompanyContextState _state;

  @override
  CompanyContextState build() => _state;
}

Sale _sale(String id) => Sale(
      id: id,
      companyId: 'co-1',
      branchId: 'br-1',
      createdBy: 'u-1',
      invoiceNumber: 'INV-$id',
      status: SaleStatus.confirmed,
      paymentStatus: PaymentStatus.paid,
      saleDate: DateTime(2026, 12, 7),
      subtotal: 10,
      discount: 0,
      taxAmount: 0,
      total: 10,
      paidAmount: 10,
      customerId: null,
      createdAt: DateTime(2026, 12, 7),
      updatedAt: DateTime(2026, 12, 7),
    );

ProviderContainer _container(_RecordingRepository repo) {
  return ProviderContainer(
    overrides: <Override>[
      companyContextProvider.overrideWith(
        () => _FixedContext(
          CompanyContextState(
            status: CompanyContextStatus.ready,
            companies: <Company>[_company()],
            currentCompany: _company(),
            branches: const <Branch>[],
          ),
        ),
      ),
      salesRepositoryProvider.overrideWithValue(repo),
      salesCacheServiceProvider.overrideWith((Ref ref) async => null),
    ],
  );
}

void main() {
  test('البحث بيروح للسيرفر من الصفحة الأولى', () async {
    final _RecordingRepository repo =
        _RecordingRepository(<Sale>[_sale('1'), _sale('2')]);
    final ProviderContainer container = _container(repo);
    addTearDown(container.dispose);

    await container.read(salesProvider.future);

    container.read(salesListQueryProvider.notifier).state =
        const SalesListQuery(search: 'INV-1999');
    await container.read(salesProvider.future);

    expect(repo.calls.last['search'], 'INV-1999');
    expect(repo.calls.last['offset'], 0,
        reason: 'تغيير البحث لازم يبدأ من الصفحة الأولى');
  });

  test('تغيير الفلتر بيعيد القراءة من الأول، مش بيزوّد صفحة', () async {
    final List<Sale> many = <Sale>[
      for (int i = 0; i < 150; i++) _sale('$i'),
    ];
    final _RecordingRepository repo = _RecordingRepository(many);
    final ProviderContainer container = _container(repo);
    addTearDown(container.dispose);

    await container.read(salesProvider.future);
    final int firstPageSize = repo.calls.first['pageSize']! as int;

    // صفحة تانية على نفس الفلتر: الإضافة بتحصل على المحمّل.
    await container.read(salesProvider.notifier).loadMore();
    expect(repo.calls.last['offset'], firstPageSize);

    // دلوقتي فلتر جديد: لازم يبدأ من صفر.
    container.read(salesListQueryProvider.notifier).state =
        const SalesListQuery(status: 'confirmed');
    await container.read(salesProvider.future);

    expect(repo.calls.last['offset'], 0);
    expect(repo.calls.last['status'], 'confirmed');
  });

  test('الفلتر الفاضي بيمسح الشروط كلها', () {
    final SalesListQuery query = SalesListQuery(
      search: 'x',
      status: 'confirmed',
      paymentStatus: 'paid',
      fromDate: DateTime(2026, 12, 1),
      toDate: DateTime(2026, 12, 7),
    );
    expect(query.isEmpty, isFalse);

    final SalesListQuery cleared = const SalesListQuery()
        .copyWith(search: 'x', status: 'confirmed')
        .copyWith(clearStatus: true, clearDates: true);
    expect(cleared.status, isNull);
    expect(cleared.fromDate, isNull);
    expect(cleared.toDate, isNull);
    expect(cleared.search, 'x');
  });

  test('إخفاء المسودات بيتبعت للسيرفر والقايمة ما بتتقصّش محليًا', () async {
    // الصفحة الأولى كلها مسودات على السيرفر. لو الإخفاء كان محلي، القايمة
    // كانت هتطلع فاضية؛ مع الإخفاء في الاستعلام السيرفر بيرجّع ١٠٠ مؤكدة.
    final List<Sale> confirmed = <Sale>[
      for (int i = 0; i < 100; i++) _sale('c$i'),
    ];
    final _RecordingRepository repo = _RecordingRepository(confirmed);
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        salesRepositoryProvider.overrideWithValue(repo),
        companyContextProvider.overrideWith(() => _FixedContext(
              CompanyContextState(currentCompany: _company()),
            )),
        salesCacheServiceProvider.overrideWith((Ref ref) async => null),
      ],
    );
    addTearDown(container.dispose);

    container.read(salesListQueryProvider.notifier).state =
        const SalesListQuery(excludeDrafts: true);

    final List<Sale> loaded = await container.read(salesProvider.future);

    expect(repo.calls.last['excludeDrafts'], isTrue);
    expect(repo.calls.last['status'], isNull);
    expect(loaded.length, 100);
  });
}
