// lib/features/custody/presentation/pages/rep_custody_detail_route_page.dart
//
// صفحة المندوب كانت بتتفتح بـ`Navigator.push` بكائن `CustodyRepSummary` جاهز،
// فمكانش ليها راوت: المستخدم ما يقدرش يشارك لينك، والتحديث بيرجّعه للقايمة،
// والـ☰ بيختفي.
//
// الصفحة دي راوت حقيقي: بتاخد معرّف المندوب، بتجيب ملخصه من نفس المصدر اللي
// القايمة بتقرا منه (`admin_rep_custody_overview` — فيه مبيعات النهارده
// وحالة الوردية اللي الموك بيعرضهم)، وبتسلّمه للصفحة الأصلية. مفيش أي منطق جديد — بس حالة
// تحميل وحالة «مش موجود» بدل سبينر مالوش آخر.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../domain/entities/custody_dashboard.dart';
import '../providers/custody_providers.dart';
import 'rep_custody_detail_page.dart';
import '../../../../shared/layouts/app_shell.dart';

class RepCustodyDetailRoutePage extends ConsumerWidget {
  const RepCustodyDetailRoutePage({required this.salesRepId, super.key});

  final String salesRepId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<CustodyRepSummary>> repsAsync =
        ref.watch(custodyOverviewProvider);

    return repsAsync.when(
      loading: () => AppShell(
        applyHorizontalPadding: false,
        constrainContentWidth: false,
        appBar: AppBar(
          title: const Text('عهدة المندوب'),
          leading: BackButton(
            onPressed: () => context.go(AppRouter.custodyPath),
          ),
        ),
        body: const Center(child: AppLoader()),
      ),
      error: (Object error, StackTrace stackTrace) => AppShell(
        applyHorizontalPadding: false,
        constrainContentWidth: false,
        appBar: AppBar(
          title: const Text('عهدة المندوب'),
          leading: BackButton(
            onPressed: () => context.go(AppRouter.custodyPath),
          ),
        ),
        body: AppErrorView(
          message: 'تعذّر تحميل بيانات المندوب.',
          onRetry: () => ref.invalidate(custodyOverviewProvider),
        ),
      ),
      data: (List<CustodyRepSummary> reps) {
        CustodyRepSummary? found;
        for (final CustodyRepSummary rep in reps) {
          if (rep.salesRepId == salesRepId) {
            found = rep;
            break;
          }
        }

        if (found == null) {
          // طرف مش موجود ≠ تحميل: رسالة وزرار رجوع، مش سبينر.
          return AppShell(
            applyHorizontalPadding: false,
            constrainContentWidth: false,
            appBar: AppBar(
              title: const Text('عهدة المندوب'),
              leading: BackButton(
                onPressed: () => context.go(AppRouter.custodyPath),
              ),
            ),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('المندوب مش موجود.', textAlign: TextAlign.center),
              ),
            ),
          );
        }

        return RepCustodyDetailPage(rep: found);
      },
    );
  }
}
