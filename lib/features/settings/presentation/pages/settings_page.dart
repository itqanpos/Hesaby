// lib/features/settings/presentation/pages/settings_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../core/preferences/app_preferences_providers.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../core/version/app_version_text.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../assistant/presentation/widgets/assistant_section.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../companies/domain/entities/company_subscription.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../companies/presentation/providers/subscription_providers.dart';

/// Application settings page.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeMode themeMode =
        ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.system;
    final Locale? locale = ref.watch(localeProvider).valueOrNull;
    final CompanySubscription? subscription = ref.watch(subscriptionProvider);
    // Cards are filtered by permission. While the membership is still loading
    // everything is shown so the list does not flash; after that an unknown
    // membership means denied, never "allow".
    final AsyncValue<CompanyMember?> memberAsync =
        ref.watch(currentMemberProvider);
    final CompanyMember? member = memberAsync.valueOrNull;
    final bool permissionsUnknown = memberAsync.isLoading;
    bool can(String code) =>
        permissionsUnknown || (member != null && member.hasPermission(code));

    final bool desktop = isDeskLayout(context);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(title: const Text('الإعدادات')),
      body: desktop
          ? _buildDesktopBody(
              context,
              ref,
              themeMode: themeMode,
              locale: locale,
              subscription: subscription,
              can: can,
            )
          : ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: <Widget>[
          // ---- الحساب ----
          const _SectionHeader(title: 'الحساب'),
          _SettingsTile(
            icon: Icons.person_outline,
            title: 'الملف الشخصي',
            subtitle: 'الاسم، الهاتف، كلمة المرور',
            onTap: () => context.pushNamed(AppRouter.profileName),
          ),
          // ⬇️ البطاقة الموحدة الجديدة (تحل محل الدعم الفني والاشتراك)
          _SettingsTile(
            icon: Icons.account_circle_outlined,
            title: 'حسابي',
            subtitle: subscription != null
                ? _subscriptionSubtitle(subscription)
                : 'الاشتراك، الدعم الفني، الفواتير',
            onTap: () => context.pushNamed(AppRouter.accountName),
          ),

          const SizedBox(height: 8),

          // ---- الشركة ----
          const _SectionHeader(title: 'الشركة'),
          if (can(MemberPermission.settingsCompany))
            _SettingsTile(
              icon: Icons.business_outlined,
              title: 'بيانات الشركة',
              subtitle: 'الاسم، الهاتف، العنوان، العملة، المنطقة الزمنية',
              onTap: () => context.pushNamed(AppRouter.companyProfileName),
            ),
          if (can(MemberPermission.settingsBranches))
            _SettingsTile(
              icon: Icons.store_mall_directory_outlined,
              title: 'الفروع',
              subtitle: 'إضافة وتعديل فروع الشركة',
              onTap: () => context.pushNamed(AppRouter.branchesName),
            ),
          if (can(MemberPermission.settingsCompany))
            _SettingsTile(
              icon: Icons.devices_outlined,
              title: 'الأجهزة',
              subtitle: 'الأجهزة المسجّلة على الشركة وإدارة أماكنها',
              onTap: () => context.pushNamed(AppRouter.companyDevicesName),
            ),
          // الفريق مش هنا عن قصد: مدخله من السايد بار، ونفس الصفحة فيها تبويبات
          // الموظفين والمناديب والعهد والتارجتس. وجوده في الإعدادات كان بيفتحها
          // لأدوار مش مسموحة ليها من السايد بار.
          if (can(MemberPermission.payrollView))
            _SettingsTile(
              icon: Icons.payments_outlined,
              title: 'السلف',
              subtitle: 'سلف الموظفين وتتبع الخصم',
              onTap: () => context.pushNamed(AppRouter.advancesName),
            ),
          if (can(MemberPermission.payrollView))
            _SettingsTile(
              icon: Icons.account_balance_outlined,
              title: 'الرواتب',
              subtitle: 'دفع رواتب الموظفين الشهرية',
              onTap: () => context.pushNamed(AppRouter.salariesName),
            ),
          if (can(MemberPermission.expensesView))
            _SettingsTile(
              icon: Icons.receipt_long_outlined,
              title: 'المصروفات',
              subtitle: 'الإيجار، الكهرباء، الصيانة، ومصاريف التشغيل',
              onTap: () => context.pushNamed(AppRouter.expensesName),
            ),
          _SettingsTile(
            icon: Icons.settings_backup_restore,
            title: 'النسخ الاحتياطي',
            subtitle: 'نسخة يدوية على جهازك',
            onTap: () => context.pushNamed(AppRouter.backupName),
          ),
          if (can(MemberPermission.settingsCompany))
            _SettingsTile(
              icon: Icons.tune_outlined,
              title: 'إعدادات الشركة',
              subtitle: 'الضريبة والخصم وقواعد البيع وتذييل الإيصال',
              onTap: () => context.pushNamed(AppRouter.companySettingsName),
            ),
          // ملاحظة: تم حذف بطاقة "الاشتراك" القديمة لأنها أصبحت داخل "حسابي"

          const SizedBox(height: 8),

          // ---- الكتالوج ----
          const _SectionHeader(title: 'الكتالوج'),
          if (can(MemberPermission.productsEdit))
            _SettingsTile(
              icon: Icons.category_outlined,
              title: 'التصنيفات',
              subtitle: 'مجموعات المنتجات لتنظيم الكتالوج',
              onTap: () => context.pushNamed(AppRouter.categoriesName),
            ),
          if (can(MemberPermission.productsEdit))
            _SettingsTile(
              icon: Icons.straighten_outlined,
              title: 'وحدات القياس',
              subtitle: 'الوحدات الأساسية ومعاملات التحويل',
              onTap: () => context.pushNamed(AppRouter.unitsName),
            ),

          const SizedBox(height: 8),

          // ---- المظهر ----
          const _SectionHeader(title: 'المظهر'),
          _SettingsTile(
            icon: Icons.brightness_6_outlined,
            title: 'وضع المظهر',
            subtitle: _themeModeLabel(themeMode),
            onTap: () => _pickThemeMode(context, ref, themeMode),
          ),

          const SizedBox(height: 8),

          // ---- اللغة ----
          const _SectionHeader(title: 'اللغة'),
          _SettingsTile(
            icon: Icons.language_outlined,
            title: 'لغة التطبيق',
            subtitle: _localeLabel(locale),
            onTap: () => _pickLocale(context, ref, locale),
          ),

          const SizedBox(height: 8),

          // ---- الطابعة ----
          const _SectionHeader(title: 'الطابعة'),
          if (can(MemberPermission.settingsPrinter))
            _SettingsTile(
              icon: Icons.print_outlined,
              title: 'إعدادات الطابعة',
              subtitle: 'اختيار طابعة حرارية للطباعة المباشرة',
              onTap: () => context.pushNamed(AppRouter.printerSettingsName),
            ),

          const SizedBox(height: 8),

          // ---- الجلسة ----
          const _SectionHeader(title: 'الجلسة'),
          _SettingsTile(
            icon: Icons.logout,
            title: 'تسجيل الخروج',
            subtitle: 'إنهاء الجلسة على هذا الجهاز',
            isDestructive: true,
            onTap: () => _confirmLogout(context, ref),
          ),

          const SizedBox(height: 8),

          // ---- المساعد ----
          // آخر قسم في الإعدادات، فوق سطر الإصدار وسطر المطور: الشرح كله هنا
          // بدل ما يتكتب جوه الشاشات، فالصفحات تفضل بالعناوين والزرار
          // الأساسية. القسم مقفول في الأول عشان الإعدادات تفضل زي ما هي.
          const AssistantSection(),
          const SizedBox(height: 8),

          // ---- حول التطبيق ----
          const _SectionHeader(title: 'حول التطبيق'),
          const _SettingsTile(
            icon: Icons.info_outline,
            title: 'الإصدار',
            // The build the phone is actually running, read from the platform:
            // a typed-in string goes stale on the next build.
            subtitleWidget:
                AppVersionText(prefix: 'v', textAlign: TextAlign.end),
            subtitle: '',
            enabled: false,
          ),
          const _SettingsTile(
            icon: Icons.code_outlined,
            title: 'المطوّر',
            subtitle: 'itqanpos',
            enabled: false,
          ),
        ],
      ),
    );
  }

  static String _subscriptionSubtitle(CompanySubscription? sub) {
    if (sub == null) return 'الاشتراك، الدعم الفني، الفواتير';
    if (sub.isCancelled) return 'ملغى — جدّد للعودة';
    if (sub.isExpired) return 'انتهى — جدّد الآن';
    final int? days = sub.daysRemaining;
    if (sub.isTrial) {
      if (days == null) return 'تجربة مجانية';
      return 'تجربة مجانية — $days ${days == 1 ? "يوم" : "أيام"} متبقية';
    }
    final String planLabel = sub.planLabel;
    if (days == null) return 'باقة $planLabel';
    return 'باقة $planLabel · متبقي $days ${days == 1 ? "يوم" : "أيام"}';
  }

  Future<void> _pickThemeMode(
    BuildContext context,
    WidgetRef ref,
    ThemeMode current,
  ) async {
    final ThemeMode? picked = await showModalBottomSheet<ThemeMode>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext ctx) => _PickerSheet<ThemeMode>(
        title: 'وضع المظهر',
        options: const <_PickerOption<ThemeMode>>[
          _PickerOption<ThemeMode>(
            value: ThemeMode.system,
            label: 'تلقائي',
            subtitle: 'يتبع إعدادات النظام',
            icon: Icons.brightness_auto_outlined,
          ),
          _PickerOption<ThemeMode>(
            value: ThemeMode.light,
            label: 'فاتح',
            subtitle: 'خلفية بيضاء دائمًا',
            icon: Icons.light_mode_outlined,
          ),
          _PickerOption<ThemeMode>(
            value: ThemeMode.dark,
            label: 'داكن',
            subtitle: 'خلفية داكنة دائمًا',
            icon: Icons.dark_mode_outlined,
          ),
        ],
        current: current,
      ),
    );
    if (picked == null) return;
    await ref.read(themeModeProvider.notifier).setThemeMode(picked);
  }

  static String _themeModeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'فاتح';
      case ThemeMode.dark:
        return 'داكن';
      case ThemeMode.system:
        return 'تلقائي';
    }
  }

  Future<void> _pickLocale(
    BuildContext context,
    WidgetRef ref,
    Locale? current,
  ) async {
    final _LocaleChoice? picked = await showModalBottomSheet<_LocaleChoice>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext ctx) => _PickerSheet<_LocaleChoice>(
        title: 'لغة التطبيق',
        options: const <_PickerOption<_LocaleChoice>>[
          _PickerOption<_LocaleChoice>(
            value: _LocaleChoice.system,
            label: 'تلقائي',
            subtitle: 'يتبع لغة النظام',
            icon: Icons.settings_suggest_outlined,
          ),
          _PickerOption<_LocaleChoice>(
            value: _LocaleChoice.ar,
            label: 'العربية',
            subtitle: 'الواجهة بالعربية',
            icon: Icons.translate,
          ),
          // English مقفول مؤقتًا: نصوص التطبيق لسه عربي مثبتة، فاختياره
          // بيقلب اتجاه الشاشة لـLTR والنص يفضل عربي. القيمة المحفوظة
          // بتتساب زي ما هي، وبيترجع مع كتالوج الترجمة.
        ],
        current: _currentLocaleChoice(current),
      ),
    );
    if (picked == null) return;
    final Locale? newLocale = switch (picked) {
      _LocaleChoice.system => null,
      _LocaleChoice.ar => const Locale('ar'),
      _LocaleChoice.en => const Locale('en'),
    };
    await ref.read(localeProvider.notifier).setLocale(newLocale);
  }

  static _LocaleChoice _currentLocaleChoice(Locale? locale) {
    if (locale == null) return _LocaleChoice.system;
    // الإنجليزي مقفول دلوقتي، فأي قيمة محفوظة له بتتعرض كالعربية لأن ده
    // اللي بيتطبق فعلاً.
    return _LocaleChoice.ar;
  }

  static String _localeLabel(Locale? locale) {
    if (locale == null) return 'تلقائي (لغة النظام)';
    return 'العربية';
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('هل تريد تسجيل الخروج من هذا الجهاز؟'),
        actions: <Widget>[
          AppButton(
            label: 'إلغاء',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'تسجيل الخروج',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(authProvider.notifier).logout();
  }

  // ---------------------------------------------------------------------------
  // Desktop (Windows)
  // ---------------------------------------------------------------------------

  Widget _buildDesktopBody(
    BuildContext context,
    WidgetRef ref, {
    required ThemeMode themeMode,
    required Locale? locale,
    required CompanySubscription? subscription,
    required bool Function(String code) can,
  }) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);

    return DeskShortcuts(
      onSearch: () {},
      onFilter: () {},
      onRefresh: () {
        ref.invalidate(companyContextProvider);
        ref.invalidate(currentMemberProvider);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
        Desk.pagePadding,
        Desk.gap,
        Desk.pagePadding,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DeskPageBar(
            title: 'الإعدادات',
            subtitle: 'النظام',
            chips: <Widget>[
              DeskTopChip(
                icon: Icons.business_outlined,
                label: 'الشركة',
                value: ctx.currentCompany?.name ?? '—',
              ),
              DeskTopChip(
                icon: Icons.storefront_outlined,
                label: 'الفرع',
                value: ctx.currentBranch?.name ?? 'كل الفروع',
              ),
            ],
            actions: <Widget>[
              DeskActionButton(
                label: 'حسابي',
                icon: Icons.account_circle_outlined,
                onPressed: () => context.pushNamed(AppRouter.accountName),
              ),
            ],
          ),
          const SizedBox(height: Desk.gap),
          Expanded(
            child: SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _SettingsDeskCard(
                          title: 'الحساب',
                          tiles: <Widget>[
                            _SettingsDeskTile(
                              icon: Icons.person_outline,
                              title: 'الملف الشخصي',
                              subtitle: 'الاسم، الهاتف، كلمة المرور',
                              onTap: () => context.pushNamed(AppRouter.profileName),
                            ),
                            _SettingsDeskTile(
                              icon: Icons.account_circle_outlined,
                              title: 'حسابي',
                              subtitle: subscription != null
                                  ? _subscriptionSubtitle(subscription)
                                  : 'الاشتراك، الدعم الفني، الفواتير',
                              onTap: () => context.pushNamed(AppRouter.accountName),
                            ),
                          ],
                        ),
                        const SizedBox(height: Desk.gap),
                        _SettingsDeskCard(
                          title: 'المظهر واللغة',
                          tiles: <Widget>[
                            _SettingsDeskTile(
                              icon: Icons.brightness_6_outlined,
                              title: 'وضع المظهر',
                              subtitle: _themeModeLabel(themeMode),
                              onTap: () => _pickThemeMode(context, ref, themeMode),
                            ),
                            _SettingsDeskTile(
                              icon: Icons.language_outlined,
                              title: 'لغة التطبيق',
                              subtitle: _localeLabel(locale),
                              onTap: () => _pickLocale(context, ref, locale),
                            ),
                          ],
                        ),
                        const SizedBox(height: Desk.gap),
                        const AssistantSection(),
                      ],
                    ),
                  ),
                  const SizedBox(width: Desk.gap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _SettingsDeskCard(
                          title: 'الشركة',
                          tiles: <Widget>[
                            if (can(MemberPermission.settingsCompany))
                              _SettingsDeskTile(
                                icon: Icons.business_outlined,
                                title: 'بيانات الشركة',
                                subtitle:
                                    'الاسم، الهاتف، العنوان، العملة، المنطقة الزمنية',
                                onTap: () =>
                                    context.pushNamed(AppRouter.companyProfileName),
                              ),
                            if (can(MemberPermission.settingsBranches))
                              _SettingsDeskTile(
                                icon: Icons.store_mall_directory_outlined,
                                title: 'الفروع',
                                subtitle: 'إضافة وتعديل فروع الشركة',
                                onTap: () =>
                                    context.pushNamed(AppRouter.branchesName),
                              ),
                            if (can(MemberPermission.settingsCompany))
                              _SettingsDeskTile(
                                icon: Icons.devices_outlined,
                                title: 'الأجهزة',
                                subtitle:
                                    'الأجهزة المسجّلة على الشركة وإدارة أماكنها',
                                onTap: () => context
                                    .pushNamed(AppRouter.companyDevicesName),
                              ),
                            if (can(MemberPermission.payrollView))
                              _SettingsDeskTile(
                                icon: Icons.payments_outlined,
                                title: 'السلف',
                                subtitle: 'سلف الموظفين وتتبع الخصم',
                                onTap: () =>
                                    context.pushNamed(AppRouter.advancesName),
                              ),
                            if (can(MemberPermission.payrollView))
                              _SettingsDeskTile(
                                icon: Icons.account_balance_outlined,
                                title: 'الرواتب',
                                subtitle: 'دفع رواتب الموظفين الشهرية',
                                onTap: () =>
                                    context.pushNamed(AppRouter.salariesName),
                              ),
                            if (can(MemberPermission.expensesView))
                              _SettingsDeskTile(
                                icon: Icons.receipt_long_outlined,
                                title: 'المصروفات',
                                subtitle:
                                    'الإيجار، الكهرباء، الصيانة، ومصاريف التشغيل',
                                onTap: () =>
                                    context.pushNamed(AppRouter.expensesName),
                              ),
                            if (can(MemberPermission.settingsCompany))
                              _SettingsDeskTile(
                                icon: Icons.tune_outlined,
                                title: 'إعدادات الشركة',
                                subtitle:
                                    'الضريبة والخصم وقواعد البيع وتذييل الإيصال',
                                onTap: () => context
                                    .pushNamed(AppRouter.companySettingsName),
                              ),
                            _SettingsDeskTile(
                              icon: Icons.settings_backup_restore,
                              title: 'النسخ الاحتياطي',
                              subtitle: 'نسخة يدوية على جهازك',
                              onTap: () => context.pushNamed(AppRouter.backupName),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Desk.gap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _SettingsDeskCard(
                          title: 'الكتالوج والطابعة',
                          tiles: <Widget>[
                            if (can(MemberPermission.productsEdit))
                              _SettingsDeskTile(
                                icon: Icons.category_outlined,
                                title: 'التصنيفات',
                                subtitle: 'مجموعات المنتجات لتنظيم الكتالوج',
                                onTap: () =>
                                    context.pushNamed(AppRouter.categoriesName),
                              ),
                            if (can(MemberPermission.productsEdit))
                              _SettingsDeskTile(
                                icon: Icons.straighten_outlined,
                                title: 'وحدات القياس',
                                subtitle: 'الوحدات الأساسية ومعاملات التحويل',
                                onTap: () => context.pushNamed(AppRouter.unitsName),
                              ),
                            if (can(MemberPermission.settingsPrinter))
                              _SettingsDeskTile(
                                icon: Icons.print_outlined,
                                title: 'إعدادات الطابعة',
                                subtitle: 'اختيار طابعة حرارية للطباعة المباشرة',
                                onTap: () => context
                                    .pushNamed(AppRouter.printerSettingsName),
                              ),
                          ],
                        ),
                        const SizedBox(height: Desk.gap),
                        _SettingsDeskCard(
                          title: 'حول التطبيق',
                          tiles: <Widget>[
                            _SettingsDeskTile(
                              icon: Icons.info_outline,
                              title: 'الإصدار',
                              subtitleWidget: const AppVersionText(
                                prefix: 'v',
                                textAlign: TextAlign.end,
                              ),
                            ),
                            const _SettingsDeskTile(
                              icon: Icons.code_outlined,
                              title: 'المطوّر',
                              subtitle: 'itqanpos',
                              enabled: false,
                            ),
                          ],
                        ),
                        const SizedBox(height: Desk.gap),
                        _SettingsDeskCard(
                          title: 'الجلسة',
                          tiles: <Widget>[
                            _SettingsDeskTile(
                              icon: Icons.logout,
                              title: 'تسجيل الخروج',
                              subtitle: 'إنهاء الجلسة على هذا الجهاز',
                              isDestructive: true,
                              onTap: () => _confirmLogout(context, ref),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Desk.gap),
          const DeskKeyBar(
            hints: <(String, String)>[
              ('F5', 'تحديث'),
            ],
          ),
        ],
      ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Row(
        children: <Widget>[
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.subtitleWidget,
    this.onTap,
    this.enabled = true,
    this.isDestructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  /// Shown instead of [subtitle] when the value is not a plain string, such as
  /// the build number read from the platform.
  final Widget? subtitleWidget;
  final VoidCallback? onTap;
  final bool enabled;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final Color iconColor = !enabled
        ? scheme.onSurfaceVariant.withValues(alpha: 0.5)
        : isDestructive
            ? scheme.error
            : scheme.primary;

    final Color titleColor = !enabled
        ? scheme.onSurfaceVariant.withValues(alpha: 0.65)
        : isDestructive
            ? scheme.error
            : scheme.onSurface;

    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                subtitleWidget ??
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (enabled)
            Icon(
              Icons.chevron_left,
              color: scheme.onSurfaceVariant,
            ),
        ],
      ),
    );

    final Widget decorated = DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: enabled && onTap != null
          ? InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: content,
            )
          : content,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Opacity(opacity: enabled ? 1.0 : 0.85, child: decorated),
    );
  }
}

enum _LocaleChoice { system, ar, en }

class _PickerOption<T> {
  const _PickerOption({
    required this.value,
    required this.label,
    required this.subtitle,
    required this.icon,
  });

  final T value;
  final String label;
  final String subtitle;
  final IconData icon;
}

class _PickerSheet<T> extends StatelessWidget {
  const _PickerSheet({
    required this.title,
    required this.options,
    required this.current,
  });

  final String title;
  final List<_PickerOption<T>> options;
  final T current;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final _PickerOption<T> option in options)
              _OptionTile<T>(
                option: option,
                selected: option.value == current,
                onTap: () => Navigator.of(context).pop(option.value),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إلغاء'),
            ),
            const SizedBox(height: 4),
            Text(
              'التغيير يُحفظ فورًا على هذا الجهاز',
              style: theme.textTheme.labelSmall?.copyWith(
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

class _OptionTile<T> extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final _PickerOption<T> option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: 0.35)
            : scheme.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 1.5 : 1,
              ),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  option.icon,
                  color: selected ? scheme.primary : scheme.onSurface,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        option.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        option.subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Icon(
                    Icons.check_circle,
                    color: scheme.primary,
                    size: 22,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
// ============================================================================
// Desktop cards
// ============================================================================

/// كارت قسم في شاشة الإعدادات على الديسكتوب: بياخد قد محتواه.
class _SettingsDeskCard extends StatelessWidget {
  const _SettingsDeskCard({required this.title, required this.tiles});

  final String title;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: deskPanelDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: DeskColors.headerBg,
              border: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
            ),
            child: Row(
              children: <Widget>[
                Text(
                  title,
                  style: deskText(
                    size: Desk.titleFontSize,
                    weight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < tiles.length; i++) ...<Widget>[
            tiles[i],
            if (i != tiles.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
          ],
        ],
      ),
    );
  }
}

/// صف إعداد مضغوط: أيقونة، عنوان، شرح، وسهم.
class _SettingsDeskTile extends StatelessWidget {
  const _SettingsDeskTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.onTap,
    this.enabled = true,
    this.isDestructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final VoidCallback? onTap;
  final bool enabled;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color accent = isDestructive ? DeskColors.danger : scheme.primary;
    final Color fg = !enabled
        ? scheme.onSurfaceVariant
        : isDestructive
            ? DeskColors.danger
            : scheme.onSurface;

    final Widget row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: <Widget>[
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 15, color: accent),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: deskText(
                    size: Desk.smallFontSize,
                    weight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                if (subtitleWidget != null)
                  subtitleWidget!
                else if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: deskText(
                      size: Desk.smallFontSize,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (enabled && onTap != null)
            Icon(Icons.chevron_left, size: 16, color: scheme.onSurfaceVariant),
        ],
      ),
    );

    if (!enabled || onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}
