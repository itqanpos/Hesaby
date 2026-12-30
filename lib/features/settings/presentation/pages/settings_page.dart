// lib/features/settings/presentation/pages/settings_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/preferences/app_preferences_providers.dart';
import '../../../../core/version/app_version_text.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../assistant/presentation/widgets/assistant_section.dart';
import '../widgets/windows_update_card.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/domain/entities/company_subscription.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/company_devices_providers.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../companies/presentation/providers/subscription_providers.dart';
import '../../../pos/data/services/pos_preferences.dart';
import '../../../pos/domain/entities/printer_device.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../products/presentation/providers/category_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/company_settings.dart';
import '../providers/company_settings_providers.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../../shared/widgets/app_feedback.dart';

/// الإعدادات: سبعة أقسام، كل قسم كارت بعنوان وعدّاد، والصفوف جوّه بتتحكم
/// في مكانها وبتتحفظ فورًا — نفس إعدادات الشاشات اللي بتفتح منها.
///
/// الصفحات اللي فيها حقول كتير (بيانات الشركة، الملف الشخصي، الأعضاء،
/// الفروع، الأجهزة) بتفضل صفحات؛ الصف هنا ملخّص ومدخل بس.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final CompanySettings settings =
        ref.watch(companySettingsProvider).valueOrNull ??
            CompanySettings.defaults('');
    final ThemeMode themeMode =
        ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.system;
    final Locale? locale = ref.watch(localeProvider).valueOrNull;
    final CompanySubscription? subscription = ref.watch(subscriptionProvider);
    final SavedPrinter? printer = ref.watch(savedPrinterProvider).valueOrNull;

    // العدّادات: بتظهر لما القيمة تكون متاحة، و«—» غير كده. مفيش رقم مخترع.
    final int? branchesCount =
        ctx.isLoadingBranches ? null : ctx.branches.length;
    final int? devicesCount =
        ref.watch(companyDevicesProvider).valueOrNull?.length;
    final int? membersCount = ref.watch(membersProvider).valueOrNull?.length;
    final int? categoriesCount =
        ref.watch(categoriesProvider).valueOrNull?.length;
    final int? unitsCount = ref.watch(unitsProvider).valueOrNull?.length;

    // الصلاحيات: أثناء التحميل بنعرض كل حاجة (مفيش وميض)، وبعدها العضوية
    // المجهولة = ممنوع، مش مسموح.
    final AsyncValue<CompanyMember?> memberAsync =
        ref.watch(currentMemberProvider);
    final CompanyMember? member = memberAsync.valueOrNull;
    final bool permissionsUnknown = memberAsync.isLoading;
    bool can(String code) =>
        permissionsUnknown || (member != null && member.hasPermission(code));

    final List<_SettingSection> sections = _sections(
      context: context,
      ctx: ctx,
      settings: settings,
      themeMode: themeMode,
      locale: locale,
      subscription: subscription,
      printer: printer,
      branchesCount: branchesCount,
      devicesCount: devicesCount,
      membersCount: membersCount,
      categoriesCount: categoriesCount,
      unitsCount: unitsCount,
      can: can,
    );

    final bool desktop = isDeskLayout(context);
    final String companyName = ctx.currentCompany?.name ?? '';

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor:
          desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(title: const Text('الإعدادات')),
      body: desktop
          ? _desktopBody(context, sections, companyName)
          : _phoneBody(context, sections, companyName),
    );
  }

  // ---------------------------------------------------------------------------
  // الأقسام
  // ---------------------------------------------------------------------------

  List<_SettingSection> _sections({
    required BuildContext context,
    required CompanyContextState ctx,
    required CompanySettings settings,
    required ThemeMode themeMode,
    required Locale? locale,
    required CompanySubscription? subscription,
    required SavedPrinter? printer,
    required int? branchesCount,
    required int? devicesCount,
    required int? membersCount,
    required int? categoriesCount,
    required int? unitsCount,
    required bool Function(String code) can,
  }) {
    String pct(double value) =>
        '${value == value.roundToDouble() ? value.toInt() : value}%';
    final String footer = settings.receiptFooter.trim();
    final String fontLabel =
        '×${settings.printFontScale.toStringAsFixed(1)} · ${settings.printFontWeight.label}';

    Future<void> save({
      bool? allowSaleWithoutStock,
      bool? allowCreditSale,
      bool? requireShiftClose,
      bool? shiftAutoOpen,
      bool? shiftAutoClose,
      bool? printDirectEnabled,
      bool? showTaxNumberOnPrint,
      bool? showCommercialRegisterOnPrint,
      bool? showCurrencySymbol,
      bool? showQrOnPrint,
    }) async {
      await ref.read(companySettingsProvider.notifier).updateSettings(
            allowSaleWithoutStock: allowSaleWithoutStock,
            allowCreditSale: allowCreditSale,
            requireShiftClose: requireShiftClose,
            shiftAutoOpen: shiftAutoOpen,
            shiftAutoClose: shiftAutoClose,
            printDirectEnabled: printDirectEnabled,
            showTaxNumberOnPrint: showTaxNumberOnPrint,
            showCommercialRegisterOnPrint: showCommercialRegisterOnPrint,
            showCurrencySymbol: showCurrencySymbol,
            showQrOnPrint: showQrOnPrint,
          );
    }

    return <_SettingSection>[
      _SettingSection(
        title: 'الشركة',
        icon: Icons.business_outlined,
        rows: <_SettingRow>[
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'بيانات الشركة',
              icon: Icons.business_outlined,
              aliases: <String>['اسم', 'هاتف', 'عنوان', 'عملة'],
              value: ctx.currentCompany?.name,
              onTap: () => context.goNamed(AppRouter.companyProfileName),
            ),
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'شعار الشركة',
              icon: Icons.local_offer_outlined,
              aliases: <String>['لوجو', 'صورة'],
              value: settings.hasLogo ? 'مرفوع' : 'مفيش',
              onTap: () => context.goNamed(AppRouter.companySettingsName),
            ),
          if (can(MemberPermission.settingsBranches))
            _SettingRow(
              title: 'الفروع',
              icon: Icons.alt_route,
              aliases: <String>['فرع', 'فروع'],
              value: _countLabel(branchesCount),
              onTap: () => context.goNamed(AppRouter.branchesName),
            ),
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'الأجهزة',
              icon: Icons.desktop_windows_outlined,
              aliases: <String>['جهاز', 'أجهزة'],
              value: _countLabel(devicesCount),
              onTap: () => context.goNamed(AppRouter.companyDevicesName),
            ),
        ],
      ),
      _SettingSection(
        title: 'البيع والضرائب',
        icon: Icons.percent,
        rows: <_SettingRow>[
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'نسبة الضريبة الافتراضية',
              icon: Icons.percent,
              aliases: <String>['ضريبة', 'tax'],
              value: pct(settings.defaultTaxRate),
              // الحقل واحد، فبيتعدّل هنا بدل ما نفتح إعدادات الشركة كلها.
              onTap: () => _editPercent(
                title: 'نسبة الضريبة الافتراضية',
                helper: 'بتتطبق تلقائيًا على كل فاتورة بيع جديدة. 0 = الضريبة مقفولة.',
                current: settings.defaultTaxRate,
                onSave: (double v) =>
                    _saveSettings(defaultTaxRate: v),
              ),
            ),
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'الحد الأقصى للخصم',
              icon: Icons.sell_outlined,
              aliases: <String>['خصم', 'discount'],
              value: pct(settings.maxDiscountPercent),
              onTap: () => _editPercent(
                title: 'الحد الأقصى للخصم',
                helper: 'أعلى نسبة خصم يقدر الكاشير يطبقها. 0 = مفيش خصومات.',
                current: settings.maxDiscountPercent,
                onSave: (double v) =>
                    _saveSettings(maxDiscountPercent: v),
              ),
            ),
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'البيع بدون رصيد',
              icon: Icons.inventory_2_outlined,
              aliases: <String>['مخزون', 'رصيد'],
              trailing: _SettingSwitch(
                value: settings.allowSaleWithoutStock,
                onChanged: (bool v) => save(allowSaleWithoutStock: v),
              ),
            ),
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'البيع الآجل',
              icon: Icons.schedule,
              aliases: <String>['آجل', 'تقسيط', 'رصيد العميل'],
              trailing: _SettingSwitch(
                value: settings.allowCreditSale,
                onChanged: (bool v) => save(allowCreditSale: v),
              ),
            ),
        ],
      ),
      // الوردية: سياسة اليوم كلها في مكان واحد — الفتح التلقائي، والقفل
      // الإجباري، والمفتاح القديم «منع البيع النقدي بدون وردية» اللي اتنقل
      // هنا من «إعدادات الشركة» عشان كل حاجة عن الوردية تبقى في كارت واحد.
      _SettingSection(
        title: 'الوردية',
        icon: Icons.point_of_sale_outlined,
        rows: <_SettingRow>[
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'فتح الوردية تلقائيًا كل يوم',
              subtitle:
                  'وردية لكل مستخدم تتفتح لوحدها أول ما يفتح التطبيق في يوم جديد.',
              icon: Icons.wb_sunny_outlined,
              aliases: <String>['وردية', 'فتح', 'تلقائي', 'يوم'],
              trailing: _SettingSwitch(
                value: settings.shiftAutoOpen,
                onChanged: (bool v) => save(shiftAutoOpen: v),
              ),
            ),
          if (can(MemberPermission.settingsCompany) && settings.shiftAutoOpen)
            const _SettingRow(
              title: 'الرصيد الافتتاحي',
              subtitle: 'المتوقع في آخر وردية مقفولة — اللي في الدرج.',
              icon: Icons.savings_outlined,
              aliases: <String>['رصيد', 'افتتاحي'],
              value: 'الموجود',
              infoOnly: true,
            ),
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'قفل الوردية تلقائيًا قبل اليوم الجديد',
              subtitle:
                  'الوردية بتتقفل لوحدها قبل اليوم الجديد (12 بالليل) بالمتوقع، من غير جرد.',
              icon: Icons.lock_clock,
              aliases: <String>['قفل', 'تلقائي', 'إجباري', 'تقفيل', 'وردية'],
              trailing: _SettingSwitch(
                value: settings.shiftAutoClose,
                onChanged: (bool v) => save(shiftAutoClose: v),
              ),
            ),
          if (can(MemberPermission.settingsCompany) && settings.shiftAutoClose)
            const _SettingRow(
              title: 'الفرق لو محدش جرد',
              subtitle:
                  'بيفضل مفتوح في تقرير الوردية لحد ما المدير يسجّل المعدود.',
              icon: Icons.rule,
              aliases: <String>['فرق', 'جرد', 'معدود'],
              value: 'مفتوح',
              infoOnly: true,
            ),
          if (can(MemberPermission.settingsCompany))
            _SettingRow(
              title: 'منع البيع النقدي بدون وردية',
              subtitle: 'مش محتاجه والفتح التلقائي شغال.',
              icon: Icons.block_outlined,
              aliases: <String>['منع', 'بيع', 'نقدي', 'وردية'],
              trailing: _SettingSwitch(
                value: settings.requireShiftClose,
                onChanged: (bool v) => save(requireShiftClose: v),
              ),
            ),
        ],
      ),
      _SettingSection(
        title: 'الطباعة والفاتورة',
        icon: Icons.print_outlined,
        rows: <_SettingRow>[
          if (can(MemberPermission.settingsPrinter))
            _SettingRow(
              title: 'الطباعة المباشرة',
              icon: Icons.print_outlined,
              aliases: <String>['طابعة', 'طباعة'],
              trailing: _SettingSwitch(
                value: settings.printDirectEnabled,
                onChanged: (bool v) => save(printDirectEnabled: v),
              ),
            ),
          if (can(MemberPermission.settingsPrinter))
            _SettingRow(
              title: 'زر فتح الدرج',
              icon: Icons.point_of_sale_outlined,
              aliases: <String>['درج', 'درج النقود', 'خزنة', 'drawer', 'نقود'],
              // إعداد الجهاز زي الطباعة التلقائية: كل جهاز وليه درجه.
              trailing: _SettingSwitch(
                value: ref.watch(drawerButtonProvider).valueOrNull ?? false,
                onChanged: (bool v) =>
                    ref.read(drawerButtonProvider.notifier).setEnabled(v),
              ),
            ),
          if (can(MemberPermission.settingsPrinter))
            _SettingRow(
              title: 'الطابعة',
              icon: Icons.desktop_windows_outlined,
              aliases: <String>['طابعة', 'usb', 'بلوتوث'],
              value: printer == null ? 'مش متصلة' : printer.name,
              onTap: () => context.goNamed(AppRouter.printerSettingsName),
            ),
          if (can(MemberPermission.settingsPrinter))
            _SettingRow(
              title: 'خيارات الفاتورة',
              icon: Icons.receipt_long_outlined,
              aliases: <String>['فاتورة', 'رقم ضريبي', 'سجل تجاري', 'عملة', 'qr'],
              inline: <Widget>[
                _InvoiceToggle(
                  label: 'الرقم الضريبي',
                  value: settings.showTaxNumberOnPrint,
                  onChanged: (bool v) => save(showTaxNumberOnPrint: v),
                ),
                _InvoiceToggle(
                  label: 'السجل التجاري',
                  value: settings.showCommercialRegisterOnPrint,
                  onChanged: (bool v) => save(showCommercialRegisterOnPrint: v),
                ),
                _InvoiceToggle(
                  label: 'رمز العملة',
                  value: settings.showCurrencySymbol,
                  onChanged: (bool v) => save(showCurrencySymbol: v),
                ),
                _InvoiceToggle(
                  label: 'QR على الإيصال',
                  value: settings.showQrOnPrint,
                  onChanged: (bool v) => save(showQrOnPrint: v),
                ),
              ],
            ),
          // حجم الورق صف معلومات: 80 مم ثابتة، مفيش سهم ومفيش onTap.
          if (can(MemberPermission.settingsPrinter))
            const _SettingRow(
              title: 'حجم الورق',
              icon: Icons.straighten_outlined,
              aliases: <String>['ورق', 'مم', 'حجم'],
              value: '80 مم',
              infoOnly: true,
            ),
          if (can(MemberPermission.settingsPrinter))
            _SettingRow(
              title: 'تذييل الإيصال',
              icon: Icons.text_fields,
              aliases: <String>['تذييل', 'إيصال'],
              value: footer.isEmpty ? 'فاضي' : footer,
              onTap: () => context.goNamed(AppRouter.printerSettingsName),
            ),
          if (can(MemberPermission.settingsPrinter))
            _SettingRow(
              title: 'حجم وثقل الخط',
              icon: Icons.format_size,
              aliases: <String>['خط', 'حجم'],
              value: fontLabel,
              onTap: () => context.goNamed(AppRouter.printerSettingsName),
            ),
        ],
      ),
      _SettingSection(
        title: 'الكتالوج',
        icon: Icons.category_outlined,
        rows: <_SettingRow>[
          if (can(MemberPermission.productsEdit))
            _SettingRow(
              title: 'التصنيفات',
              icon: Icons.category_outlined,
              aliases: <String>['تصنيف', 'أقسام المنتجات'],
              value: _countLabel(categoriesCount),
              onTap: () => context.goNamed(AppRouter.categoriesName),
            ),
          if (can(MemberPermission.productsEdit))
            _SettingRow(
              title: 'وحدات القياس',
              icon: Icons.straighten_outlined,
              aliases: <String>['وحدة', 'وحدات'],
              value: _countLabel(unitsCount),
              onTap: () => context.goNamed(AppRouter.unitsName),
            ),
        ],
      ),
      _SettingSection(
        title: 'المظهر واللغة',
        icon: Icons.palette_outlined,
        rows: <_SettingRow>[
          _SettingRow(
            title: 'وضع المظهر',
            icon: Icons.brightness_6_outlined,
            aliases: <String>['مظهر', 'فاتح', 'داكن'],
            value: _themeModeLabel(themeMode),
            onTap: () => _pickThemeMode(context, themeMode),
          ),
          _SettingRow(
            title: 'لغة التطبيق',
            icon: Icons.translate,
            aliases: <String>['لغة', 'عربي'],
            value: _localeLabel(locale),
            onTap: () => _pickLocale(context, locale),
          ),
        ],
      ),
      _SettingSection(
        title: 'الحساب والنظام',
        icon: Icons.manage_accounts_outlined,
        rows: <_SettingRow>[
          _SettingRow(
            title: 'الملف الشخصي',
            icon: Icons.person_outline,
            aliases: <String>['اسم', 'هاتف', 'كلمة المرور', 'بروفايل'],
            onTap: () => context.goNamed(AppRouter.profileName),
          ),
          _SettingRow(
            title: 'حسابي',
            icon: Icons.account_circle_outlined,
            aliases: <String>['اشتراك', 'دعم', 'فواتير'],
            value: subscription != null
                ? _subscriptionSubtitle(subscription)
                : 'الاشتراك والدعم',
            onTap: () => context.goNamed(AppRouter.accountName),
          ),
          _SettingRow(
            title: 'النسخ الاحتياطي',
            icon: Icons.settings_backup_restore,
            aliases: <String>['نسخة', 'استرجاع', 'باكلب'],
            onTap: () => context.goNamed(AppRouter.backupName),
          ),
          _SettingRow(
            title: 'تسجيل الخروج',
            icon: Icons.logout,
            aliases: <String>['خروج', 'خروج من الحساب'],
            isDestructive: true,
            onTap: () => _confirmLogout(context),
          ),
          _SettingRow(
            title: 'المساعد',
            icon: Icons.help_outline,
            aliases: <String>['مساعدة', 'شرح', 'أسئلة', 'دليل'],
            onTap: () => _openAssistant(context),
          ),
          const _SettingRow(
            title: 'الإصدار',
            icon: Icons.info_outline,
            aliases: <String>['نسخة التطبيق', 'version'],
            value: 'itqanpos',
            valueWidget: AppVersionText(prefix: 'v', textAlign: TextAlign.end),
            infoOnly: true,
          ),
        ],
      ),
    ];
  }

  static String _countLabel(int? count) => count == null ? '—' : '$count';

  // ---------------------------------------------------------------------------
  // الموبايل
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // تعديل حقل واحد من غير ما نفتح «إعدادات الشركة» كلها
  // ---------------------------------------------------------------------------

  Future<void> _saveSettings({
    double? defaultTaxRate,
    double? maxDiscountPercent,
    int? restWeekday,
    bool clearRestWeekday = false,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    try {
      await ref.read(companySettingsProvider.notifier).updateSettings(
            defaultTaxRate: defaultTaxRate,
            maxDiscountPercent: maxDiscountPercent,
            restWeekday: restWeekday,
            clearRestWeekday: clearRestWeekday,
          );
    } on Object {
      showAppMessageWith(messenger, scheme, 'تعذّر الحفظ — جرّب تاني');
    }
  }

  /// ديالوج نسبة مئوية واحدة (ضريبة/خصم) بدل صفحة الإعدادات كلها.
  Future<void> _editPercent({
    required String title,
    required String helper,
    required double current,
    required Future<void> Function(double value) onSave,
  }) async {
    final double? value = await showDialog<double>(
      context: context,
      builder: (BuildContext dialogContext) => _PercentDialog(
        title: title,
        helper: helper,
        current: current,
      ),
    );
    if (value == null) return;
    await onSave(value);
  }

  Widget _phoneBody(
    BuildContext context,
    List<_SettingSection> sections,
    String companyName,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<_SettingSection> visible = _filtered(sections);

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s8, AppSpacing.s14, AppSpacing.s24),
      children: <Widget>[
        // العنوان في الـAppBar؛ هنا اسم الشركة بس.
        if (companyName.isNotEmpty) ...<Widget>[
          Text(
            companyName,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.s8),
        ],
        _SearchField(controller: _search, onChanged: _onSearch),
        const SizedBox(height: AppSpacing.s14),
        for (final _SettingSection section in visible) ...<Widget>[
          _SectionTitle(section: section),
          const SizedBox(height: AppSpacing.s8),
          _SectionCard(section: section, query: _query),
          const SizedBox(height: AppSpacing.s14),
        ],
        // تحديث نسخة الويندوز من جوه التطبيق (بيدخل نفسه لو المنصة ويندوز).
        const WindowsUpdateCard(),
        const SizedBox(height: AppSpacing.s14),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Text(
              'مفيش إعداد بالاسم ده',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // الديسكتوب: تلات أعمدة، السبعة أقسام باينة من غير سكرول على 1366×768
  // ---------------------------------------------------------------------------

  Widget _desktopBody(
    BuildContext context,
    List<_SettingSection> sections,
    String companyName,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<_SettingSection> visible = _filtered(sections);

    _SettingSection? byTitle(String title) {
      for (final _SettingSection s in visible) {
        if (s.title == title) return s;
      }
      return null;
    }

    final List<List<_SettingSection>> columns = <List<_SettingSection>>[
      <_SettingSection>[
        if (byTitle('الشركة') != null) byTitle('الشركة')!,
        if (byTitle('البيع والضرائب') != null) byTitle('البيع والضرائب')!,
      ],
      <_SettingSection>[
        if (byTitle('الطباعة والفاتورة') != null) byTitle('الطباعة والفاتورة')!,
        if (byTitle('الكتالوج') != null) byTitle('الكتالوج')!,
      ],
      <_SettingSection>[
        if (byTitle('المظهر واللغة') != null) byTitle('المظهر واللغة')!,
        if (byTitle('الحساب والنظام') != null) byTitle('الحساب والنظام')!,
      ],
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Desk.pagePadding,
        Desk.gap,
        Desk.pagePadding,
        Desk.gap,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'الإعدادات',
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  if (companyName.isNotEmpty)
                    Text(
                      companyName,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
              const Spacer(),
              SizedBox(
                width: 320,
                child: _SearchField(
                  controller: _search,
                  onChanged: _onSearch,
                ),
              ),
            ],
          ),
          const SizedBox(height: Desk.gap),
          // تحديث نسخة الويندوز — سطر واحد فوق الأعمدة، بيدخل نفسه على ويندوز بس.
          const WindowsUpdateCard(),
          const SizedBox(height: Desk.gap),
          Expanded(
            child: SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (int i = 0; i < columns.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: Desk.gap),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (final _SettingSection section in columns[i])
                            Padding(
                              padding: const EdgeInsets.only(bottom: Desk.gap),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  _SectionTitle(section: section),
                                  const SizedBox(height: AppSpacing.s8),
                                  _SectionCard(
                                    section: section,
                                    query: _query,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // البحث
  // ---------------------------------------------------------------------------

  void _onSearch(String value) {
    setState(() => _query = value.trim());
  }

  List<_SettingSection> _filtered(List<_SettingSection> sections) {
    if (_query.isEmpty) {
      return sections
          .where((_SettingSection s) => s.rows.isNotEmpty)
          .toList(growable: false);
    }
    final String needle = _query.toLowerCase();
    return <_SettingSection>[
      for (final _SettingSection s in sections)
        if (s.matches(needle))
          _SettingSection(
            title: s.title,
            icon: s.icon,
            rows: s.rows
                .where((_SettingRow r) => r.matches(needle))
                .toList(growable: false),
          ),
    ];
  }

  // ---------------------------------------------------------------------------
  // المظهر واللغة (نفس المنطق اللي كان في الصفحة)
  // ---------------------------------------------------------------------------

  Future<void> _pickThemeMode(BuildContext context, ThemeMode current) async {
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

  Future<void> _pickLocale(BuildContext context, Locale? current) async {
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
          // English مقفول مؤقتًا: نصوص التطبيق لسه عربي مثبتة.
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
    return _LocaleChoice.ar;
  }

  static String _localeLabel(Locale? locale) {
    if (locale == null) return 'تلقائي';
    return 'العربية';
  }

  static String _subscriptionSubtitle(CompanySubscription subscription) {
    final DateTime? until = subscription.subscribedUntil;
    if (until == null) return 'اشتراك';
    return 'باقية حتى ${_dateLabel(until)}';
  }

  static String _dateLabel(DateTime date) {
    final String day = date.day.toString().padLeft(2, '0');
    final String month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  /// «المساعد» كان قسم في آخر الصفحة؛ بقى سطر بيفتح نفس المحتوى في شيت.
  Future<void> _openAssistant(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (BuildContext c, ScrollController controller) =>
            SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s0, AppSpacing.s14, AppSpacing.s20),
          child: const AssistantSection(initiallyExpanded: true),
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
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
}

// ============================================================================
// الموديل
// ============================================================================

class _SettingRow {
  const _SettingRow({
    required this.title,
    required this.icon,
    this.aliases = const <String>[],
    this.value,
    this.valueWidget,
    this.trailing,
    this.subtitle,
    this.inline = const <Widget>[],
    this.onTap,
    this.isDestructive = false,
    this.infoOnly = false,
  });

  final String title;
  final IconData icon;
  final List<String> aliases;
  final String? value;
  final Widget? valueWidget;
  final Widget? trailing;

  /// سطر شرح تحت العنوان — للخيارات اللي محتاجة جملة توضّح اللي بيحصل.
  final String? subtitle;
  final List<Widget> inline;
  final VoidCallback? onTap;
  final bool isDestructive;
  final bool infoOnly;

  bool matches(String needle) {
    if (title.toLowerCase().contains(needle)) return true;
    for (final String alias in aliases) {
      if (alias.toLowerCase().contains(needle)) return true;
    }
    return false;
  }
}

class _SettingSection {
  const _SettingSection({
    required this.title,
    required this.icon,
    required this.rows,
  });

  final String title;
  final IconData icon;
  final List<_SettingRow> rows;

  bool matches(String needle) =>
      title.toLowerCase().contains(needle) ||
      rows.any((_SettingRow r) => r.matches(needle));
}

// ============================================================================
// الويدجتس
// ============================================================================

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'ابحث في الإعدادات',
        prefixIcon: const Icon(Icons.search, size: 20),
        isDense: true,
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
      ),
    );
  }
}

/// ديالوج نسبة واحدة. StatefulWidget لوحده عشان يملك الـcontroller
/// ويتخلص منه بعد ما الديالوج يتقفل بالكامل (مش قبل أنيميشن الخروج).
class _PercentDialog extends StatefulWidget {
  const _PercentDialog({
    required this.title,
    required this.helper,
    required this.current,
  });

  final String title;
  final String helper;
  final double current;

  @override
  State<_PercentDialog> createState() => _PercentDialogState();
}

class _PercentDialogState extends State<_PercentDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.current == widget.current.roundToDouble()
        ? widget.current.toInt().toString()
        : widget.current.toString(),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextFormField(
              controller: _controller,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'النسبة %',
                border: OutlineInputBorder(),
              ),
              validator: (String? raw) {
                final String trimmed = raw?.trim() ?? '';
                if (trimmed.isEmpty) return 'الرجاء إدخال قيمة';
                final double? parsed = double.tryParse(trimmed);
                if (parsed == null) return 'الرجاء إدخال رقم صحيح';
                if (parsed < 0) return 'لا يمكن أن تكون القيمة سالبة';
                if (parsed > 100) return 'القيمة يجب ألا تتجاوز 100';
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              widget.helper,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            Navigator.of(context)
                .pop(double.parse(_controller.text.trim()));
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.section});

  final _SettingSection section;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Row(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: AppSpacing.s2),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            '${section.rows.length}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: Text(
            section.title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(section.icon, size: 15, color: scheme.primary),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.section, required this.query});

  final _SettingSection section;
  final String query;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < section.rows.length; i++) ...<Widget>[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
            _RowTile(row: section.rows[i]),
          ],
        ],
      ),
    );
  }
}

class _RowTile extends StatelessWidget {
  const _RowTile({required this.row});

  final _SettingRow row;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color titleColor =
        row.isDestructive ? AppColors.danger : scheme.onSurface;

    final Widget body = Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s10, AppSpacing.s12, AppSpacing.s10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: row.isDestructive
                      ? AppColors.danger.withValues(alpha: 0.10)
                      : scheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  row.icon,
                  size: 16,
                  color: row.isDestructive
                      ? AppColors.danger
                      : scheme.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      row.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: titleColor,
                      ),
                    ),
                    if (row.subtitle != null)
                      Text(
                        row.subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              if (row.valueWidget != null)
                row.valueWidget!
              else if (row.value != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    row.value!,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: row.isDestructive
                          ? AppColors.danger
                          : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (row.trailing != null) ...<Widget>[
                const SizedBox(width: AppSpacing.s8),
                row.trailing!,
              ],
              if (!row.infoOnly && row.trailing == null) ...<Widget>[
                const SizedBox(width: AppSpacing.s2),
                Icon(
                  Icons.chevron_left,
                  size: 18,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ],
            ],
          ),
          if (row.inline.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            Wrap(spacing: 6, runSpacing: 6, children: row.inline),
          ],
        ],
      ),
    );

    if (row.onTap == null) return body;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(onTap: row.onTap, child: body),
    );
  }
}

class _SettingSwitch extends StatelessWidget {
  const _SettingSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Switch.adaptive(
      value: value,
      onChanged: onChanged,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

/// توجل صغير لخيارات الفاتورة: بيفضل في السطر نفسه وبيتحفظ فورًا.
class _InvoiceToggle extends StatelessWidget {
  const _InvoiceToggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Material(
      color: value
          ? scheme.primary.withValues(alpha: 0.10)
          : scheme.surface,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => onChanged(!value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: value ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                value ? Icons.check : Icons.remove,
                size: 13,
                color: value ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: value ? scheme.primary : scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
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
        padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s4, AppSpacing.s16, AppSpacing.s16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
              child: Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            for (final _PickerOption<T> option in options)
              _OptionTile<T>(
                option: option,
                selected: option.value == current,
                onTap: () => Navigator.of(context).pop(option.value),
              ),
            const SizedBox(height: AppSpacing.s8),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إلغاء'),
            ),
            const SizedBox(height: AppSpacing.s4),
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
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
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
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s12),
            child: Row(
              children: <Widget>[
                Icon(
                  option.icon,
                  color: selected ? scheme.primary : scheme.onSurface,
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.s12),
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
                      const SizedBox(height: AppSpacing.s2),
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
                  Icon(Icons.check_circle, color: scheme.primary, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
