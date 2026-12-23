// lib/features/companies/presentation/widgets/member_role_sheet.dart
//
// شاشة تغيير دور عضو. الدور بيحدد الصلاحيات الافتراضية بس — أي تعديل يدوي
// على صلاحيات العضو بيفضل زي ما هو.

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/company_member.dart';

/// وصف كل دور في سطر واحد، للعرض تحت اسمه في الشاشة.
String memberRoleHint(String role) {
  switch (role) {
    case MemberRole.owner:
      return 'فوق الكل. حد واحد بس يقدر يرقّي حد لمالك.';
    case MemberRole.admin:
      return 'كل التشغيل والمالية والمحاسبة + إعدادات الشركة. مش بيغيّر أدوار حد.';
    case MemberRole.manager:
      return 'التشغيل والتقارير. مش معاه محاسبة ولا رواتب ولا إعدادات ولا أعضاء.';
    case MemberRole.cashier:
      return 'نقطة البيع والتحصيل. مقفول عليه الرواتب والإعدادات والتقارير المالية.';
    case MemberRole.inventoryClerk:
      return 'مخزون ومنتجات ومشتريات وموردين. ممنوع من البيع والخزنة.';
    default:
      return '';
  }
}

/// الأدوار اللي تظهر في الاختيار. المالك مش منهم: الترقية لمالك بتتعمل من
/// مكانها، وليها حماية في القاعدة.
const List<String> kSelectableRoles = <String>[
  MemberRole.admin,
  MemberRole.manager,
  MemberRole.cashier,
  MemberRole.inventoryClerk,
];

/// يفتح شاشة تغيير الدور ويرجّع الدور الجديد، أو `null` لو اتقفلت.
Future<String?> showMemberRoleSheet({
  required BuildContext context,
  required CompanyMember member,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext ctx) => _MemberRoleSheet(member: member),
  );
}

class _MemberRoleSheet extends StatefulWidget {
  const _MemberRoleSheet({required this.member});

  final CompanyMember member;

  @override
  State<_MemberRoleSheet> createState() => _MemberRoleSheetState();
}

class _MemberRoleSheetState extends State<_MemberRoleSheet> {
  late String _selected = widget.member.role;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s0,
          AppSpacing.s16,
          AppSpacing.s16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('تغيير الدور',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: AppSpacing.s2),
            Text(
              widget.member.displayName ?? 'عضو',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.meta),
            ),
            const SizedBox(height: AppSpacing.s12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: <Widget>[
                    for (final String role in kSelectableRoles)
                      _RoleOption(
                        role: role,
                        selected: _selected == role,
                        onTap: () => setState(() => _selected = role),
                      ),
                    // المالك: معروض للعلم بس، مش بيتختار من هنا.
                    _RoleOption(
                      role: MemberRole.owner,
                      selected: _selected == MemberRole.owner,
                      locked: true,
                      onTap: null,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Row(
              children: <Widget>[
                const Icon(Icons.info_outline,
                    size: 15, color: AppColors.warning),
                const SizedBox(width: AppSpacing.s6),
                Expanded(
                  child: Text(
                    'الدور بيحدد الصلاحيات الافتراضية بس. أي تعديل صلاحيات '
                    'اتعمل بإيدك على العضو بيفضل زي ما هو.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: AppFontSize.f10_5,
                      height: 1.5,
                      color: AppColors.meta,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            SizedBox(
              height: AppColors.sizeActionButton,
              child: FilledButton(
                onPressed: _selected == widget.member.role
                    ? null
                    : () => Navigator.of(context).pop(_selected),
                child: const Text('حفظ الدور'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleOption extends StatelessWidget {
  const _RoleOption({
    required this.role,
    required this.selected,
    required this.onTap,
    this.locked = false,
  });

  final String role;
  final bool selected;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color border =
        selected ? scheme.primary : AppColors.cardBorder;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s12,
            vertical: AppSpacing.s10,
          ),
          decoration: BoxDecoration(
            color: selected ? scheme.primary.withValues(alpha: 0.06) : null,
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: Border.all(color: border),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                locked
                    ? Icons.lock_outline
                    : (selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked),
                size: 19,
                color: locked
                    ? AppColors.meta
                    : (selected ? scheme.primary : AppColors.meta),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      MemberRole.label(role),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: locked ? AppColors.meta : AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      memberRoleHint(role),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: AppFontSize.f10_5,
                        height: 1.4,
                        color: AppColors.meta,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected && !locked)
                Text(
                  'الدور الحالي',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: AppFontSize.f10,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
