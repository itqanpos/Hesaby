// lib/shared/widgets/role_gate.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../features/companies/domain/entities/company_member.dart';
import '../../features/companies/presentation/providers/members_providers.dart';

/// الأدوار اللي مسموح لها تفتح صفحة الفريق.
const List<String> teamPageRoles = <String>[
  MemberRole.owner,
  MemberRole.admin,
  MemberRole.manager,
];

/// بوابة على مستوى الشاشة: الصفحة بتتفتح لأدوار محددة بس.
///
/// - المالك بيمرّ دايمًا: صلاحية مسحوبة أو دور متغيّر ما يقدروش يقفلوا عليه
///   شركته.
/// - العضو لسه بيتحمّل → بنعرض الصفحة، عشان ما يبانش «ممنوع» وهو لسه بيقرا.
class RoleGate extends ConsumerWidget {
  const RoleGate({super.key, required this.roles, required this.child});

  final List<String> roles;
  final Widget child;

  static bool allows(CompanyMember? member, List<String> roles) {
    if (member == null) return true;
    if (member.isOwner) return true;
    if (!member.isActive) return false;
    return roles.contains(member.role);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyMember? member = ref.watch(currentMemberProvider).valueOrNull;
    if (allows(member, roles)) return child;
    return const _NoAccessPage();
  }
}

/// بوابة على مستوى الشاشة بصلاحية، مش بدور.
///
/// نفس قواعد [RoleGate]: المالك بيمرّ دايمًا، والعضو اللي لسه بيتحمّل بتعرض
/// الصفحة عشان ما تبانش «ممنوع» وهو لسه بيقرا.
class PermissionGate extends ConsumerWidget {
  const PermissionGate({
    super.key,
    required this.permission,
    required this.child,
    this.title,
  });

  final String permission;
  final Widget child;

  /// عنوان صفحة المنع. الافتراضي «الفريق».
  final String? title;

  static bool allows(CompanyMember? member, String permission) {
    if (member == null) return true;
    if (member.isOwner) return true;
    if (!member.isActive) return false;
    return member.hasPermission(permission);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyMember? member = ref.watch(currentMemberProvider).valueOrNull;
    if (allows(member, permission)) return child;
    return _NoAccessPage(title: title);
  }
}

/// هل العضو الحالي مسموح له بالكود ده؟ — نفس قواعد [PermissionGate].
///
/// بتتستخدم لإخفاء نقاط الكتابة جوّه شاشة مفتوحة (زرار «قيد يدوي»، «عكس
/// القيد»، إضافة حساب…) بدل ما تفضل ظاهرة وبعدين ترفض من السيرفر.
/// المالك دايمًا مسموح، والعضو اللي لسه بيتحمّل بنسمح (ما ينفعش نخفي زرار
/// وهو لسه بيقرا)، وبعد التحميل الغياب = منع.
bool memberCan(WidgetRef ref, String permission) => PermissionGate.allows(
      ref.watch(currentMemberProvider).valueOrNull,
      permission,
    );

class _NoAccessPage extends StatelessWidget {
  const _NoAccessPage({this.title});

  final String? title;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title ?? 'الفريق')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.lock_outline,
                size: 48,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: AppSpacing.s12),
              Text(
                'الصفحة دي للمالك والمديرين بس',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s6),
              Text(
                'كلّم مالك الحساب لو محتاج صلاحية.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s16),
              OutlinedButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('رجوع'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
