// lib/features/cash/presentation/widgets/shift_person.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../domain/entities/cash_entities.dart';
import '../pages/shift_display_labels.dart';
import '../providers/cash_providers.dart';

/// صاحب الوردية: اسمه ودوره.
///
/// جدول الورديات بيحمل معرّفات بس — مافيهوش حقل دور، ومافيش ربط بين المندوب
/// وعضوية المستخدم. فالدور بيتحدد كده: لو اسم العضو مطابق لاسم عهدة مندوب في
/// الخزائن → «مندوب»؛ وإلا بنعرض دوره الحقيقي من `company_members`
/// (كاشير/مدير/المالك/أمين مخزن). القرار ده مقصود: عمود دور جديد في قاعدة
/// البيانات مخاطرة أكبر من كلمة على الشاشة.
typedef ShiftPerson = ({String name, String role, bool isRep});

/// [myShift] بيقول إن الوردية دي بتاعة اللي فاتح الشاشة (بنكتب «ورديتي»).
ShiftPerson shiftPersonOf(
  WidgetRef ref,
  Shift shift, {
  bool myShift = false,
}) {
  final List<CompanyMember> members =
      ref.watch(membersProvider).valueOrNull ?? const <CompanyMember>[];
  final CompanyMember? current = ref.watch(currentMemberProvider).valueOrNull;

  CompanyMember? match;
  for (final CompanyMember member in members) {
    if (member.userId == shift.userId || member.id == shift.cashierId) {
      match = member;
      break;
    }
  }
  if (match == null &&
      current != null &&
      (current.userId == shift.userId || current.id == shift.cashierId)) {
    match = current;
  }

  final Set<String> repNames = <String>{
    for (final TreasuryBalance treasury
        in ref.watch(treasuryBalancesProvider).valueOrNull ??
            const <TreasuryBalance>[])
      if (treasury.isRepCustody) (treasury.salesRepName ?? '').trim(),
  }..remove('');

  final String name = (match?.displayName ?? '').trim();
  final String role = shiftRoleLabel(
    memberName: name,
    memberRole: match?.role,
    repNames: repNames,
  );
  final bool isRep = role == 'مندوب';

  if (name.isEmpty) {
    return (name: 'كاشير/مندوب', role: role, isRep: isRep);
  }
  return (
    name: myShift ? '$name · ورديتي' : name,
    role: role,
    isRep: isRep,
  );
}

/// هل اللي فاتح الشاشة يقدر يقفل الوردية دي؟
///
/// نفس قاعدة قاعدة البيانات: صاحب الوردية، أو owner/admin/manager. الوردية
/// اللي مش بتاعتك ومش من دور إداري مايتعرضش لها زرار «اقفل» أصلًا.
bool canCloseShift(WidgetRef ref, Shift shift) {
  if (!shift.isOpen) return false;
  final CompanyMember? current = ref.watch(currentMemberProvider).valueOrNull;
  if (current == null) return false;
  if (shift.userId != null && shift.userId == current.userId) return true;
  return const <String>{
    MemberRole.owner,
    MemberRole.admin,
    MemberRole.manager,
  }.contains(current.role);
}

/// دايرة الدور اللي جنب الاسم في الكارت والشيت.
class ShiftRoleAvatar extends StatelessWidget {
  const ShiftRoleAvatar({super.key, required this.isRep, this.size = 38});

  final bool isRep;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Color background =
        isRep ? const Color(0xFFE0F2FE) : const Color(0xFFFCE4EC);
    final Color foreground =
        isRep ? AppColors.infoSky : const Color(0xFFAD1457);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(
        isRep ? Icons.badge_outlined : Icons.point_of_sale_outlined,
        size: size * 0.55,
        color: foreground,
      ),
    );
  }
}

/// شيب صغير للدور («كاشير» / «مندوب») — بيستخدم في الشيت.
class ShiftRoleChip extends StatelessWidget {
  const ShiftRoleChip({super.key, required this.role});

  final String role;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Text(
      role,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
    );
  }
}

/// شيب «من يوم سابق» — التحذير اللي بيمشي مع الوردية في الكارت والشيت والجدول.
class ShiftPreviousDayChip extends StatelessWidget {
  const ShiftPreviousDayChip({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'من يوم سابق',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.warningFgStrong,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

/// عدد الكاشير والمندوب في مجموعة ورديات — بيتحسب من نفس مصدر الاسم والدور.
({int cashiers, int reps}) countShiftRoles(WidgetRef ref, List<Shift> shifts) {
  int cashiers = 0;
  int reps = 0;
  for (final Shift shift in shifts) {
    if (shiftPersonOf(ref, shift).isRep) {
      reps++;
    } else {
      cashiers++;
    }
  }
  return (cashiers: cashiers, reps: reps);
}
