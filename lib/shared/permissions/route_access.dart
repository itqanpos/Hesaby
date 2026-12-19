// lib/shared/permissions/route_access.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/companies/domain/entities/company_member.dart';
import '../../features/companies/domain/entities/member_permission.dart';
import '../../features/companies/presentation/providers/members_providers.dart';

/// خريطة «المسار → الصلاحية اللي بتفتحه».
///
/// مصدر واحد للحقيقة بيخدم حاجتين: السايد بار (بند يتشال لو الصلاحية ممنوعة)
/// والراوتر (المسار نفسه يتحجب لو حد كتبه في المتصفح). قبل كده كل حاجة كانت
/// متكررة في مكانين، فأي بند جديد كان بيتنسى في واحد منهم.
///
/// الصلاحية واحدة من القايمة أو أي واحدة منهم بتكفي — `/settings` مثلًا بيتفتح
/// للي معاه إعدادات الشركة أو الفروع أو الطابعة أو الأعضاء.
const List<(String, List<String>)> kRoutePermissions =
    <(String, List<String>)>[
  ('/pos', <String>[MemberPermission.posUse]),
  ('/products', <String>[MemberPermission.productsView]),
  ('/inventory', <String>[MemberPermission.inventoryView]),
  ('/sales', <String>[MemberPermission.salesView]),
  ('/returns', <String>[MemberPermission.returnsView]),
  ('/purchases', <String>[MemberPermission.purchasesView]),
  ('/suppliers', <String>[MemberPermission.suppliersView]),
  ('/customers', <String>[MemberPermission.customersView]),
  ('/cash', <String>[MemberPermission.cashView]),
  ('/custody', <String>[MemberPermission.inventoryView]),
  ('/employees', <String>[MemberPermission.employeesView]),
  ('/advances', <String>[MemberPermission.payrollView]),
  ('/salaries', <String>[MemberPermission.payrollView]),
  ('/expenses', <String>[MemberPermission.expensesView]),
  ('/targets', <String>[MemberPermission.employeesView]),
  ('/accounting', <String>[MemberPermission.accountingView]),
  ('/reports', <String>[MemberPermission.reportsView]),
  ('/settings', <String>[
    MemberPermission.settingsCompany,
    MemberPermission.settingsBranches,
    MemberPermission.settingsPrinter,
    MemberPermission.membersView,
  ]),
];

/// الصلاحيات اللي بتفتح [path]، أو `null` لو المسار مفتوح لكل عضو نشط.
///
/// أطول بادئة هي اللي بتفوز، عشان أي مسار أخص يتضاف بعدين يورث صلاحية
/// الأب من غير ترتيب معيّن في الجدول.
List<String>? routePermissionsFor(String path) {
  List<String>? best;
  int bestLength = -1;
  for (final (String prefix, List<String> permissions) in kRoutePermissions) {
    if (path == prefix || path.startsWith('$prefix/')) {
      if (prefix.length > bestLength) {
        best = permissions;
        bestLength = prefix.length;
      }
    }
  }
  return best;
}

/// هل [member] يقدر يفتح [path]؟
///
/// المالك بيمرّ دايمًا. عضو لسه بيتحمّل (`null`) بيمرّ كمان: القرار بيأجل
/// لحد ما بياناته توصل بدل ما الشاشة ترميه على الرئيسية وهو داخل.
bool memberCanOpenPath(CompanyMember? member, String path) {
  if (member == null) return true;
  if (member.isOwner) return true;
  final List<String>? permissions = routePermissionsFor(path);
  if (permissions == null) return true;
  for (final String permission in permissions) {
    if (member.hasPermission(permission)) return true;
  }
  return false;
}

/// نسخة تفاعلية من [memberCanOpenPath] للواجهة: بتتغيّر فورًا لما صلاحيات
/// العضو تتغيّر، فالزر أو البلاطة اللي بتوصل لصفحة ممنوعة تختفي من غير
/// ما المستخدم يعمل refresh.
final canOpenPathProvider = Provider.autoDispose.family<bool, String>(
  (Ref ref, String path) =>
      memberCanOpenPath(ref.watch(currentMemberProvider).valueOrNull, path),
);
