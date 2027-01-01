// lib/features/companies/presentation/pages/member_permissions_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../domain/entities/company_member.dart';
import '../../domain/entities/member_permission.dart';
import '../../domain/repositories/company_members_repository.dart';
import '../providers/members_providers.dart';
import '../widgets/permission_group_card.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/layouts/page_action.dart';

/// Permissions editor for a single member.
///
/// The model is a deny-list: the local `_denied` set holds the codes the
/// manager wants to revoke. On save, the set replaces the member's stored
/// `denied_permissions` array.
class MemberPermissionsPage extends ConsumerStatefulWidget {
  const MemberPermissionsPage({super.key, required this.memberId});

  final String memberId;

  @override
  ConsumerState<MemberPermissionsPage> createState() =>
      _MemberPermissionsPageState();
}

class _MemberPermissionsPageState
    extends ConsumerState<MemberPermissionsPage> {
  /// Working copy of the deny-list, mutated as the manager toggles.
  Set<String> _denied = <String>{};

  /// Snapshot at page-open time, used to detect unsaved changes.
  Set<String> _initialDenied = <String>{};

  /// Id of the member we already initialized from. Ensures initialization
  /// happens exactly once per member.
  String? _initializedFor;

  bool _isSaving = false;

  bool get _hasChanges {
    if (_denied.length != _initialDenied.length) return true;
    for (final String code in _denied) {
      if (!_initialDenied.contains(code)) return true;
    }
    return false;
  }

  void _ensureInitialized(CompanyMember member) {
    if (_initializedFor == member.id) return;
    _initializedFor = member.id;
    _initialDenied = Set<String>.of(member.deniedPermissions);
    _denied = Set<String>.of(member.deniedPermissions);
  }

  // ---------------------------------------------------------------------------
  // Toggles
  // ---------------------------------------------------------------------------

  void _onToggle(String code, bool granted) {
    setState(() {
      if (granted) {
        _denied.remove(code);
      } else {
        _denied.add(code);
      }
    });
  }

  void _onToggleAll(PermissionGroup group, bool grantAll) {
    setState(() {
      if (grantAll) {
        for (final String code in group.permissions) {
          _denied.remove(code);
        }
      } else {
        for (final String code in group.permissions) {
          _denied.add(code);
        }
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  Future<void> _save(CompanyMember member) async {
    setState(() => _isSaving = true);
    try {
      await ref.read(membersProvider.notifier).updateMember(
            memberId: member.id,
            deniedPermissions: _denied.toList(growable: false),
          );
      if (!mounted) return;
      showAppMessage(context, 'تم حفظ الصلاحيات.');
      if (context.mounted) context.pop();
    } on MemberException catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      showAppError(context, _errorMessage(error));
    } on Object {
      if (!mounted) return;
      setState(() => _isSaving = false);
      showAppError(context, 'تعذّر الحفظ. حاول مرة أخرى.');
    }
  }

  /// يعيّن كلمة مرور جديدة للعضو (مالك/أدمن — الشرط النهائي على السيرفر).
  Future<void> _setPassword(CompanyMember member) async {
    final String? password = await showDialog<String>(
      context: context,
      builder: (BuildContext _) => _SetPasswordDialog(
        memberName: member.displayName ?? member.email ?? 'العضو',
      ),
    );
    if (password == null || !mounted) return;

    try {
      await ref.read(membersProvider.notifier).setMemberPassword(
            memberId: member.id,
            password: password,
          );
      if (!mounted) return;
      showAppMessage(context, 'تم تعيين كلمة المرور.');
    } on MemberException catch (error) {
      if (!mounted) return;
      showAppError(context, _errorMessage(error));
    } on Object {
      if (!mounted) return;
      showAppError(context, 'تعذّر تعيين كلمة المرور. حاول مرة أخرى.');
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<CompanyMember>> membersAsync =
        ref.watch(membersProvider);

    final CompanyMember? headerMember =
        membersAsync.maybeWhen<CompanyMember?>(
      data: (List<CompanyMember> members) => _findMember(members),
      orElse: () => null,
    );
    final bool canSave = headerMember != null && !headerMember.isOwner;
    final bool desk = isDeskLayout(context);

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? Theme.of(context).scaffoldBackgroundColor : null,
      // «حفظ» إجراء الصفحة الأساسي — بيتحوّل لنفس زرار الهيدر الموحّد على
      // كل المقاسات بدل TextButton مكتوب جوه الشاشة. على الويندوز الشريط
      // مخفي فبنحط نفس الزرار في سطر العنوان جوه الصفحة.
      pageActions: <PageAction>[
        if (canSave)
          PageAction(
            icon: Icons.save_outlined,
            label: _isSaving ? 'جارٍ الحفظ' : 'حفظ',
            isPrimary: true,
            isEnabled: _hasChanges && !_isSaving,
            onSelected: () => _save(headerMember),
          ),
      ],
      appBar: AppBar(title: const Text('الصلاحيات')),
      body: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(membersProvider);
          await ref.read(membersProvider.future);
        },
        child: membersAsync.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل الأعضاء',
          message: 'حاول مرة أخرى.',
          retryLabel: 'إعادة المحاولة',
          onRetry: () =>
              ref.read(membersProvider.notifier).refresh(),
        ),
        data: (List<CompanyMember> members) {
          final CompanyMember? member = _findMember(members);
          if (member == null) {
            return const AppErrorView(
              title: 'العضو غير موجود',
              message: 'ربما تم حذفه أو إزالته من الشركة.',
            );
          }

          _ensureInitialized(member);

          // Owners are protected by a DB trigger — no permission edits.
          if (member.isOwner) {
            return _OwnerInfoBody(member: member);
          }

          if (desk) {
            // الويندوز: عنوان الصفحة و«حفظ» في سطر واحد فوق، ومجموعات
            // الصلاحيات في عمودين بدل قايمة طويلة.
            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () {
                        if (context.mounted) {
                          context.pop();
                        }
                      },
                      icon: const Icon(Icons.arrow_forward),
                      tooltip: 'رجوع',
                    ),
                    const SizedBox(width: AppSpacing.s4),
                    Text(
                      'الصلاحيات',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: AppSpacing.s10),
                    Expanded(
                      child: Text(
                        'اختَر ما يُسمح لهذا العضو بعمله داخل الشركة.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (canSave)
                      SizedBox(
                        width: 150,
                        child: AppButton(
                          label: _isSaving ? 'جارٍ الحفظ' : 'حفظ',
                          icon: Icons.save_outlined,
                          isLoading: _isSaving,
                          onPressed: _hasChanges && !_isSaving
                              ? () => _save(headerMember)
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s12),
                _MemberHeaderCard(member: member),
                const SizedBox(height: AppSpacing.s12),
                _PasswordCard(
                  member: member,
                  onSetPassword: () => _setPassword(member),
                ),
                const SizedBox(height: AppSpacing.s12),
                _NoticeCard(),
                const SizedBox(height: AppSpacing.s16),
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints c) {
                    final int columns = c.maxWidth >= 900 ? 2 : 1;
                    const double gap = 12;
                    final double width =
                        (c.maxWidth - gap * (columns - 1)) / columns;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: <Widget>[
                        for (final PermissionGroup group in kPermissionGroups)
                          SizedBox(
                            width: width,
                            child: PermissionGroupCard(
                              group: group,
                              denied: _denied,
                              enabled: !_isSaving,
                              onToggle: _onToggle,
                              onToggleAll: (bool grantAll) =>
                                  _onToggleAll(group, grantAll),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.s8),
              ],
            );
          }

          return ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 32),
            children: <Widget>[
              _MemberHeaderCard(member: member),
              const SizedBox(height: AppSpacing.s12),
              _PasswordCard(
                member: member,
                onSetPassword: () => _setPassword(member),
              ),
              const SizedBox(height: AppSpacing.s12),
              _NoticeCard(),
              const SizedBox(height: AppSpacing.s16),
              for (final PermissionGroup group in kPermissionGroups) ...<Widget>[
                PermissionGroupCard(
                  group: group,
                  denied: _denied,
                  enabled: !_isSaving,
                  onToggle: _onToggle,
                  onToggleAll: (bool grantAll) =>
                      _onToggleAll(group, grantAll),
                ),
                const SizedBox(height: AppSpacing.s10),
              ],
              const SizedBox(height: AppSpacing.s8),
            ],
          );
        },
      ),
      ),
    );
  }

  CompanyMember? _findMember(List<CompanyMember> members) {
    for (final CompanyMember m in members) {
      if (m.id == widget.memberId) return m;
    }
    return null;
  }

  static String _errorMessage(MemberException error) {
    switch (error.type) {
      case MemberFailureType.network:
        return 'تعذّر الاتصال بالخادم.';
      case MemberFailureType.unauthorized:
        return 'ليس لديك صلاحية لتعديل الصلاحيات.';
      case MemberFailureType.cannotModifyOwner:
        return 'لا يمكن تعديل صلاحيات المالك.';
      case MemberFailureType.lastOwnerProtection:
        return 'لا يمكن إزالة آخر مالك للشركة.';
      default:
        return 'تعذّر الحفظ. حاول مرة أخرى.';
    }
  }
}

// ============================================================================
// Header
// ============================================================================

class _MemberHeaderCard extends StatelessWidget {
  const _MemberHeaderCard({required this.member});

  final CompanyMember member;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final String displayName = member.displayName?.trim().isNotEmpty == true
        ? member.displayName!.trim()
        : (member.email?.split('@').first ?? 'مستخدم');

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: <Widget>[
            CircleAvatar(
              radius: 22,
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimaryContainer,
              child: Text(
                displayName.characters.first.toUpperCase(),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    displayName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (member.email != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      member.email!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    'الدور: ${MemberRole.label(member.role)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Notice
// ============================================================================

class _NoticeCard extends StatelessWidget {
  const _NoticeCard();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.info_outline,
              size: 18,
              color: scheme.primary,
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Text(
                'كل الصلاحيات مفعّلة افتراضيًا. ألغِ ما لا تريده '
                'لهذا العضو ثم اضغط "حفظ".',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Owner body (read-only)
// ============================================================================

class _OwnerInfoBody extends StatelessWidget {
  const _OwnerInfoBody({required this.member});

  final CompanyMember member;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.shield_outlined,
              size: 56,
              color: scheme.primary,
            ),
            const SizedBox(height: AppSpacing.s16),
            Text(
              'المالك',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              'المالك يمتلك جميع الصلاحيات دائمًا، ولا يمكن '
              'إلغاء أي منها. هذه حماية مدمجة لمنع قفل الشركة.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// كلمة المرور
// ============================================================================

/// كارت «كلمة المرور» في شاشة صلاحيات العضو.
///
/// العضو اللي بيتعمل من شاشة الفريق بياخد كود دخول وباسورد؛ من هنا صاحب
/// المحل أو الأدمن يعيّن باسورد جديد لو العضو نسيه.
class _PasswordCard extends StatelessWidget {
  const _PasswordCard({required this.member, required this.onSetPassword});

  final CompanyMember member;
  final VoidCallback onSetPassword;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s14),
        child: Row(
          children: <Widget>[
            Icon(Icons.password, color: scheme.onSurfaceVariant),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'كلمة المرور',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    'تعيين كلمة مرور جديدة للعضو. بيدخل بيها من شاشة الدخول '
                    'ببريده أو بكود الدخول.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            AppButton(
              label: 'تعيين كلمة مرور',
              icon: Icons.lock_reset,
              size: AppButtonSize.small,
              onPressed: onSetPassword,
            ),
          ],
        ),
      ),
    );
  }
}

/// حوار كلمة المرور الجديدة: باسورد + تأكيد، وبيرجّع الباسورد لو اتأكد.
class _SetPasswordDialog extends StatefulWidget {
  const _SetPasswordDialog({required this.memberName});

  final String memberName;

  @override
  State<_SetPasswordDialog> createState() => _SetPasswordDialogState();
}

class _SetPasswordDialogState extends State<_SetPasswordDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تعيين كلمة مرور'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('كلمة المرور الجديدة لـ${widget.memberName}.'),
            const SizedBox(height: AppSpacing.s12),
            TextFormField(
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'كلمة المرور الجديدة',
                border: OutlineInputBorder(),
              ),
              validator: (String? v) {
                final String t = v ?? '';
                if (t.length < 6) return 'كلمة المرور 6 أحرف على الأقل';
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.s12),
            TextFormField(
              controller: _confirmController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'تأكيد كلمة المرور',
                border: OutlineInputBorder(),
              ),
              validator: (String? v) =>
                  v == _passwordController.text ? null : 'كلمتين المرور مش زي بعض',
            ),
          ],
        ),
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: 'تعيين',
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop(_passwordController.text);
          },
        ),
      ],
    );
  }
}
