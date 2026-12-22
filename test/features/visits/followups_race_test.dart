// سباق في «المتابعة»: لو المدير بدّل المندوب قبل ما طلب اللي قبله يخلص،
// نتيجة الطلب القديم (نجاح أو فشل) **مالهاش لازمة** — الشاشة تعرض نتيجة
// آخر اختيار بس، وما تعرضش «تعذّر تحميل المتابعة» بسبب طلب اتساب.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/visits/data/repositories/visits_repository.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/visits/presentation/providers/visits_providers.dart';

/// مستودع مزيّف: طلب المندوب «أ» بيرمي بعد 200ms، وطلب «ب» بيرد فورًا.
class _RacingRepository extends VisitsRepository {
  _RacingRepository() : super(null);

  @override
  Future<List<VisitFollowupRow>> followups({
    required String companyId,
    int days = 7,
    String? salesRepId,
  }) async {
    if (salesRepId == 'rep-a') {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      throw const VisitsException(message: 'الطلب القديم فشل');
    }
    return <VisitFollowupRow>[
      VisitFollowupRow(
        kind: 'due',
        salesRepId: salesRepId ?? 'rep-b',
        salesRepName: 'مندوب ب',
        customerId: 'c2',
        customerName: 'بقالة الحاج سيد',
        balance: 10,
      ),
    ];
  }
}

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        currentCompany: Company(
          id: 'co1',
          name: 'شركة اختبار',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          subscriptionStatus: 'active',
          subscribedUntil: DateTime(2027, 6, 1),
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

class _Probe extends ConsumerWidget {
  const _Probe({this.skipError = false});

  final bool skipError;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<VisitFollowupRow>> async =
        ref.watch(visitsFollowupsProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: async.when(
          skipError: skipError,
          loading: () => const Text('تحميل'),
          error: (Object e, StackTrace _) => Text('خطأ: $e'),
          data: (List<VisitFollowupRow> rows) =>
              Text('بيانات: ${rows.length}'),
        ),
      ),
    );
  }
}

void main() {
  testWidgets('تبديل المندوب بسرعة ما بيعرضش خطأ الطلب القديم',
      (WidgetTester tester) async {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        visitsRepositoryProvider.overrideWithValue(_RacingRepository()),
        companyContextProvider.overrideWith(_FakeCompanyContext.new),
      ],
    );
    addTearDown(container.dispose);

    container.read(visitsRepFilterProvider.notifier).state = 'rep-a';

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: _Probe()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    // المستخدم بدّل المندوب قبل ما طلب «أ» يخلص (وهو بيرمي).
    container.read(visitsRepFilterProvider.notifier).state = 'rep-b';

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('خطأ'), findsNothing,
        reason: 'ظهر خطأ طلب اتساب — المفروض نعرض نتيجة آخر اختيار بس');
    expect(find.text('بيانات: 1'), findsOneWidget);
  });

  testWidgets('فشل تحديث بعد تحميل ناجح ما بيمسحش القايمة', (WidgetTester tester) async {
    final _SwitchableRepository repo = _SwitchableRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        visitsRepositoryProvider.overrideWithValue(repo),
        companyContextProvider.overrideWith(_FakeCompanyContext.new),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        // نفس اللي تاب «المتابعة» بيعمله: `skipError: true`.
        child: const MaterialApp(home: _Probe(skipError: true)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('بيانات: 1'), findsOneWidget);

    // التحديث اللي بعده بيفشل (زي طلب وقع على السيرفر).
    repo.fail = true;
    container.invalidate(visitsFollowupsProvider);
    await tester.pump();
    // بنستنى الطلب الفاشل يخلص فعلًا، وإلا التيست بيعدّي من غير ما يحصل حاجة.
    try {
      await container.read(visitsFollowupsProvider.future);
    } on Object {
      // متوقع
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final AsyncValue<List<VisitFollowupRow>> after =
        container.read(visitsFollowupsProvider);
    expect(after.hasValue, isTrue,
        reason: 'الخطأ مسح القيمة السابقة، فمفيش حاجة تتقري منها');
    expect(find.text('بيانات: 1'), findsOneWidget,
        reason: 'القايمة القديمة اتسمحت بمجرد فشل تحديث');
    expect(find.textContaining('خطأ'), findsNothing);
  });
}

class _SwitchableRepository extends VisitsRepository {
  _SwitchableRepository() : super(null);

  bool fail = false;

  @override
  Future<List<VisitFollowupRow>> followups({
    required String companyId,
    int days = 7,
    String? salesRepId,
  }) async {
    if (fail) throw const VisitsException(message: 'فشل التحديث');
    return <VisitFollowupRow>[
      VisitFollowupRow(
        kind: 'due',
        salesRepId: 'rep-b',
        salesRepName: 'مندوب ب',
        customerId: 'c2',
        customerName: 'بقالة الحاج سيد',
        balance: 10,
      ),
    ];
  }
}
