// أول فتح للزيارات بعد إقلاع أندرويد: النداء الأول ممكن يسبق تجهيز التوكن
// فيرجع 401/PGRST301، أو الشركة لسه بتتحمّل. الشاشة ما تعرضش «تعذّر التحميل»
// على عطل بيختفي لوحده — الطبقة دي بتعيد المحاولة وبتستنى الحمولة.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/visits/data/repositories/visits_repository.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/providers/visits_providers.dart';

final Company _company = Company(
  id: 'co-1',
  name: 'شركة النور',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

class _ReadyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
      );
}

/// الشركة بتوصل بعد شوية — زي أول فتح على جهاز بطيء.
class _LateContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() {
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      state = CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
      );
    });
    return const CompanyContextState();
  }
}

/// سيرفر بيرمي أول [failures] نداء بالخطأ المطلوب، وبعدها بيرجّع صف.
class _FlakyRepo extends VisitsRepository {
  _FlakyRepo({required this.failures, required this.error}) : super(null);

  final int failures;
  final Object error;
  int calls = 0;

  void _maybeFail() {
    calls++;
    if (calls <= failures) throw error;
  }

  @override
  Future<List<VisitHistoryRow>> history({
    required String companyId,
    DateTime? from,
    DateTime? to,
    String? salesRepId,
  }) async {
    _maybeFail();
    return <VisitHistoryRow>[
      for (int i = 0; i < 3; i++)
        VisitHistoryRow.fromMap(<String, dynamic>{
          'id': 'v-$i',
          'visit_date': DateTime.now().toIso8601String(),
          'customer_id': 'c-$i',
          'customer_name': 'عميل $i',
          'sales_rep_id': 'rep-1',
          'sales_rep_name': 'طارق',
          'outcome': 'done',
        }),
    ];
  }

  @override
  Future<List<VisitPlanRow>> plan({
    required String companyId,
    required DateTime day,
    String? salesRepId,
  }) async {
    _maybeFail();
    return <VisitPlanRow>[
      VisitPlanRow.fromMap(<String, dynamic>{
        'plan_id': 'p-1',
        'plan_date': day.toIso8601String(),
        'sales_rep_id': 'rep-1',
        'sales_rep_name': 'طارق',
        'customer_id': 'c-1',
        'customer_name': 'عميل ١',
        'balance': 0,
        'source': 'auto',
        'status': 'planned',
      }),
    ];
  }
}

VisitsException _visitsFailure(String code, String message) => VisitsException(
      message: 'تعذّر التحميل',
      cause: PostgrestException(message: message, code: code),
    );

void main() {
  test('401/JWT عابر: بيتعاد لوحده والمستخدم مش بيدوس حاجة', () async {
    final _FlakyRepo repo = _FlakyRepo(
      failures: 1,
      error: _visitsFailure('PGRST301', 'JWT expired'),
    );
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        companyContextProvider.overrideWith(_ReadyContext.new),
        visitsRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    final List<VisitHistoryRow> rows =
        await container.read(visitsHistoryProvider.future);

    expect(rows.length, 3);
    expect(repo.calls, 2, reason: 'محاولة فاشلة + محاولة نجحت من غير تدخل');
  });

  test('فشل حقيقي (صلاحية) بيظهر فورًا من غير إعادة محاولة', () async {
    final _FlakyRepo repo = _FlakyRepo(
      failures: 1,
      error: _visitsFailure('42501', 'permission denied'),
    );
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        companyContextProvider.overrideWith(_ReadyContext.new),
        visitsRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await expectLater(
      container.read(visitsHistoryProvider.future),
      throwsA(isA<VisitsException>()),
    );
    expect(repo.calls, 1, reason: 'خطأ مش عابر مايتعادش');
  });

  test('الشركة لسه بتتحمّل: بنستناها بدل ما نعرض خطأ', () async {
    final _FlakyRepo repo = _FlakyRepo(failures: 0, error: StateError('x'));
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        companyContextProvider.overrideWith(_LateContext.new),
        visitsRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    final List<VisitPlanRow> rows =
        await container.read(visitsPlanProvider.future);

    expect(rows.single.customerName, 'عميل ١');
    expect(repo.calls, 1);
  });
}
