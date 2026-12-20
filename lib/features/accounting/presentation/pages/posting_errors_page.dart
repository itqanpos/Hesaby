// lib/features/accounting/presentation/pages/posting_errors_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../domain/entities/journal_entry.dart';
import '../../domain/entities/posting_error.dart';
import '../providers/accounting_providers.dart';
import 'posting_errors_desktop_layout.dart';
import '../../../../shared/layouts/page_action.dart';

/// مستندات اتحفظت من غير قيد. البيع أو المرتجع بيكمل عادي (من 073)، والسطر
/// هنا هو الإشارة الوحيدة إن الحسابات ناقصاها.
class PostingErrorsPage extends ConsumerWidget {
  const PostingErrorsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<PostingError>> errorsAsync =
        ref.watch(postingErrorsProvider);
    // حركات الخزنة اليدوية بتترحّل على حساب «غير مصنفة» (1299) عشان الدفتر
    // يتوازن. الرصيد المفروض يفضل صفر؛ لو مش صفر بيبان هنا لحد ما يتصنّف.
    final double unclassified =
        ref.watch(unclassifiedCashBalanceProvider).valueOrNull ?? 0;

    // الويندوز: جدول كثيف ولوحة تفاصيل — نفس بيانات الشاشة.
    if (isDeskLayout(context)) {
      return AppShell(
        hideAppBar: true,
        constrainContentWidth: false,
        applyHorizontalPadding: false,
        body: errorsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('$error', textAlign: TextAlign.center),
            ),
          ),
          data: (List<PostingError> errors) => PostingErrorsDesktopLayout(
            errors: errors,
            onRetry: (PostingError error) => _retry(context, ref, error),
            onRefresh: () async => ref.invalidate(postingErrorsProvider),
          ),
        ),
      );
    }

    return AppShell(
      appBar: AppBar(
        title: const Text('أخطاء الترحيل'),
        leading: BackButton(onPressed: () => context.go('/accounting')),
      ),
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.refresh,
          label: 'تحديث',
          onSelected: () => ref.invalidate(postingErrorsProvider),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (unclassified.abs() >= 0.005)
            _UnclassifiedBanner(amount: unclassified),
          Expanded(
            child: errorsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (Object error, StackTrace _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('$error', textAlign: TextAlign.center),
                ),
              ),
              data: (List<PostingError> errors) {
                if (errors.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'مفيش مستندات من غير قيد. كل حاجة مرحّلة.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                final DateFormat dateFormat = DateFormat('yyyy-MM-dd HH:mm');
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: errors.length,
                  separatorBuilder: (BuildContext context, int index) =>
                      const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final PostingError error = errors[index];
                    return ListTile(
                      leading: Icon(
                        Icons.error_outline,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      title: Text(glSourceLabel(error.sourceType)),
                      subtitle: Text(
                        '${error.message}\n${dateFormat.format(error.createdAt)}',
                      ),
                      isThreeLine: true,
                      trailing: error.sourceId == null
                          ? null
                          : IconButton(
                              tooltip: 'إعادة المحاولة',
                              icon: const Icon(Icons.refresh),
                              onPressed: () => _retry(context, ref, error),
                            ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _retry(
    BuildContext context,
    WidgetRef ref,
    PostingError error,
  ) async {
    final String? companyId = ref.read(activeCompanyIdProvider);
    if (companyId == null || error.sourceId == null) {
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await AccountingActions(ref).retryPosting(
        companyId: companyId,
        sourceType: error.sourceType,
        sourceId: error.sourceId!,
      );
      messenger.showSnackBar(
        const SnackBar(
            content: Text(
                'المستند مش محتاج ترحيل — القيد موجود بالفعل، والسطر اتشال.')),
      );
    } catch (message) {
      messenger.showSnackBar(SnackBar(content: Text('$message')));
    }
  }
}

/// تنبيه رصيد «حركات خزنة غير مصنفة». بيختفي لوحده لما الرصيد يرجع صفر.
class _UnclassifiedBanner extends StatelessWidget {
  const _UnclassifiedBanner({required this.amount});

  final double amount;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.tertiaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          Icon(Icons.report_problem_outlined,
              color: scheme.onTertiaryContainer),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              'حركات خزنة غير مصنفة: '
              '${NumberFormat('#,##0.00', 'en_US').format(amount)} — '
              'اترحّلت على حساب 1299 لحد ما تتصنّف.',
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
