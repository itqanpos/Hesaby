// lib/features/settings/presentation/pages/company_settings_page.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/logger.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../data/services/logo_cache_service.dart';
import '../../data/services/logo_storage_service.dart';
import '../../domain/entities/company_settings.dart';
import '../../domain/repositories/company_settings_repository.dart';
import '../providers/company_settings_providers.dart';
import '../../../companies/domain/entities/company.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/utils/server_error_message.dart';
import '../../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/navigation/app_back.dart';

/// Company settings page — business defaults + logo.
///
/// Sections (top → bottom):
/// 1. **الشعار** — upload / preview / delete the company logo.
/// 2. **البيع والضرائب** — tax rate, max discount.
/// 3. **قواعد البيع** — allow-sale-without-stock, allow-credit-sale.
/// 4. **العرض** — إظهار/إخفاء رمز العملة في كل الشاشات والطباعة.
///
/// Print-related settings (footer text, tax number, commercial register,
/// currency symbol, font size/weight) have moved to "إعدادات الطابعة".
class CompanySettingsPage extends ConsumerStatefulWidget {
  const CompanySettingsPage({super.key});

  @override
  ConsumerState<CompanySettingsPage> createState() =>
      _CompanySettingsPageState();
}

class _CompanySettingsPageState extends ConsumerState<CompanySettingsPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _taxRateController;
  late final TextEditingController _maxDiscountController;

  bool _allowSaleWithoutStock = false;
  bool _allowCreditSale = true;
  bool _requireShiftClose = false;
  bool _showCurrencySymbol = true;
  bool _isSavingCurrencySymbol = false;
  int? _restWeekday;

  /// وضع حد الائتمان على مستوى الشركة: `warn` أو `block`.
  /// بيتمسك في `companies` مش `company_settings`، فبيتحفظ لوحده أول ما يتغيّر.
  /// ساعة بداية العمل `HH:mm` — منها بيتحسب التأخير (تقرير بس).
  String _workStartTime = '09:00';

  String _creditLimitMode = 'warn';
  bool _isSavingCreditMode = false;

  bool _initialized = false;
  bool _isSaving = false;
  CompanySettingsFailureType? _saveFailure;

  @override
  void initState() {
    super.initState();
    _taxRateController = TextEditingController();
    _maxDiscountController = TextEditingController();
    _payrollFixedDaysController = TextEditingController();
    _overtimeMultiplierController = TextEditingController();
    _absenceFactorController = TextEditingController();
    _unpaidLeaveFactorController = TextEditingController();
  }

  @override
  void dispose() {
    _taxRateController.dispose();
    _maxDiscountController.dispose();
    _payrollFixedDaysController.dispose();
    _overtimeMultiplierController.dispose();
    _absenceFactorController.dispose();
    _unpaidLeaveFactorController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Hydration
  // ---------------------------------------------------------------------------

  void _hydrate(CompanySettings settings) {
    if (_initialized) return;
    _initialized = true;
    _taxRateController.text = _formatNumber(settings.defaultTaxRate);
    _maxDiscountController.text = _formatNumber(settings.maxDiscountPercent);
    _allowSaleWithoutStock = settings.allowSaleWithoutStock;
    _allowCreditSale = settings.allowCreditSale;
    _requireShiftClose = settings.requireShiftClose;
    _showCurrencySymbol = settings.showCurrencySymbol;
    _restWeekday = settings.restWeekday;
    _workStartTime = settings.workStartTime;
  }

  /// وضع حد الائتمان بيتقرا من الشركة نفسها، مش من إعدادات الشركة.
  void _hydrateCreditMode(Company company) {
    if (_creditModeInitialized) return;
    _creditModeInitialized = true;
    _creditLimitMode = company.creditLimitMode;
  }

  bool _creditModeInitialized = false;

  /// إعدادات حساب الراتب — على `companies` زي وضع حد الائتمان.
  String _payrollDayBasis = 'fixed_30';
  late final TextEditingController _payrollFixedDaysController;
  late final TextEditingController _overtimeMultiplierController;
  late final TextEditingController _absenceFactorController;
  late final TextEditingController _unpaidLeaveFactorController;
  bool _payrollInitialized = false;

  /// إعدادات الراتب بتتقرا من الشركة نفسها، مش من إعدادات الشركة.
  void _hydratePayroll(Company company) {
    if (_payrollInitialized) return;
    _payrollInitialized = true;
    _payrollDayBasis = company.payrollDayBasis;
    _payrollFixedDaysController.text = _formatNumber(
      company.payrollFixedDays.toDouble(),
    );
    _overtimeMultiplierController.text =
        _formatNumber(company.overtimeMultiplier);
    _absenceFactorController.text = _formatNumber(company.absenceDayFactor);
    _unpaidLeaveFactorController.text =
        _formatNumber(company.unpaidLeaveFactor);
  }

  Future<void> _setCreditLimitMode(String mode) async {
    if (mode == _creditLimitMode || _isSavingCreditMode) return;
    final String previous = _creditLimitMode;
    setState(() {
      _creditLimitMode = mode;
      _isSavingCreditMode = true;
    });
    try {
      await ref.read(companyContextProvider.notifier).setCreditLimitMode(mode);
      if (!mounted) return;
      showAppMessage(
        context,
        mode == 'block' ? 'بقى الوضع: منع البيع' : 'بقى الوضع: تحذير بس',
        kind: AppMessageKind.success,
      );
    } on Object {
      if (!mounted) return;
      setState(() => _creditLimitMode = previous);
      showAppMessage(
        context,
        'مقدرناش نحفظ الوضع. حاول تاني.',
        kind: AppMessageKind.error,
      );
    } finally {
      if (mounted) setState(() => _isSavingCreditMode = false);
    }
  }

  /// اختيار ساعة بداية العمل.
  Future<void> _pickWorkStartTime() async {
    final List<String> parts = _workStartTime.split(':');
    final TimeOfDay initial = TimeOfDay(
      hour: int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 9,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
    );
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: 'بداية العمل',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _workStartTime =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    });
  }

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  Future<void> _save() async {
    FocusScope.of(context).unfocus();

    if (_saveFailure != null) {
      setState(() => _saveFailure = null);
    }

    final bool valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;

    final double taxRate =
        double.tryParse(_taxRateController.text.trim()) ?? 0;
    final double maxDiscount =
        double.tryParse(_maxDiscountController.text.trim()) ?? 0;

    setState(() => _isSaving = true);

    try {
      await ref.read(companySettingsProvider.notifier).updateSettings(
            defaultTaxRate: taxRate,
            maxDiscountPercent: maxDiscount,
            allowSaleWithoutStock: _allowSaleWithoutStock,
            allowCreditSale: _allowCreditSale,
            requireShiftClose: _requireShiftClose,
            workStartTime: _workStartTime,
            restWeekday: _restWeekday,
            clearRestWeekday: _restWeekday == null,
          );

      await ref.read(companyContextProvider.notifier).setPayrollSettings(
            dayBasis: _payrollDayBasis,
            fixedDays:
                int.tryParse(_payrollFixedDaysController.text.trim()) ?? 30,
            overtimeMultiplier: double.tryParse(
                  _overtimeMultiplierController.text.trim(),
                ) ??
                1.5,
            absenceDayFactor: double.tryParse(
                  _absenceFactorController.text.trim(),
                ) ??
                1,
            unpaidLeaveFactor: double.tryParse(
                  _unpaidLeaveFactorController.text.trim(),
                ) ??
                1,
          );

      if (!mounted) return;
      showAppMessage(context, 'تم حفظ الإعدادات.');
    } on CompanySettingsException catch (error) {
      if (!mounted) return;
      setState(() => _saveFailure = error.type);
    } on Object {
      if (!mounted) return;
      setState(() => _saveFailure = CompanySettingsFailureType.unknown);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  /// رمز العملة بيتحفظ فورًا (مش مع زرار «حفظ التعديلات»): محمد عايز
  /// يشوف أثره على طول وهو بيقلّب الشاشات.
  Future<void> _toggleShowCurrencySymbol(bool value) async {
    if (_isSavingCurrencySymbol) return;
    final bool previous = _showCurrencySymbol;
    setState(() {
      _showCurrencySymbol = value;
      _isSavingCurrencySymbol = true;
      _saveFailure = null;
    });

    try {
      await ref
          .read(companySettingsProvider.notifier)
          .updateSettings(showCurrencySymbol: value);
    } on CompanySettingsException catch (error) {
      if (!mounted) return;
      setState(() {
        _showCurrencySymbol = previous;
        _saveFailure = error.type;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _showCurrencySymbol = previous;
        _saveFailure = CompanySettingsFailureType.unknown;
      });
    } finally {
      if (mounted) {
        setState(() => _isSavingCurrencySymbol = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final AsyncValue<CompanySettings> settingsAsync =
        ref.watch(companySettingsProvider);
    final bool desk = isDeskLayout(context);

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        leading: AppBackButton(
          parent: AppRouter.settingsPath,
        ),

        title: const Text('إعدادات الشركة'),
      ),
      body: settingsAsync.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل الإعدادات',
          message: _errorMessage(error),
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.read(companySettingsProvider.notifier).refresh(),
        ),
        data: (CompanySettings settings) {
          _hydrate(settings);
          final Company? company =
              ref.watch(companyContextProvider).currentCompany;
          if (company != null) {
            _hydrateCreditMode(company);
            _hydratePayroll(company);
          }

          return Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: desk ? _buildDeskForm(context) : _buildPhoneForm(),
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Phone layout (unchanged)
  // ---------------------------------------------------------------------------

  Widget _buildPhoneForm() {
    return ListView(
      padding: const EdgeInsets.only(top: AppSpacing.s12, bottom: AppSpacing.s24),
      children: <Widget>[
        ..._logoSection(),
        ..._salesSection(),
        ..._displaySection(),
        ..._rulesSection(),
        ..._shiftSection(),
        ..._attendanceSection(),
        ..._payrollSection(),
        ..._failureBanner(),
        const SizedBox(height: AppSpacing.s24),
        AppButton(
          label: 'حفظ التعديلات',
          icon: Icons.save_outlined,
          expanded: true,
          size: AppButtonSize.large,
          isLoading: _isSaving,
          onPressed: _isSaving ? null : _save,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Desktop layout
  // ---------------------------------------------------------------------------

  /// الويندوز: العنوان و«حفظ التعديلات» في سطر واحد فوق، والقواعد في عمودين
  /// (الشعار والضرائب في عمود، قواعد البيع في عمود) بدل قايمة طويلة في نص
  /// شاشة عريضة.
  Widget _buildDeskForm(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s20),
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              onPressed: _isSaving
                  ? null
                  : () {
                      if (context.mounted) {
                        context.pop();
                      }
                    },
              icon: const Icon(Icons.arrow_forward),
              tooltip: 'رجوع',
            ),
            const SizedBox(width: AppSpacing.s4),
            Text(
              'إعدادات الشركة',
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Text(
                'نسبة الضريبة وحدود الخصم وقواعد البيع الخاصة بالشركة.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(
              width: 190,
              child: AppButton(
                label: 'حفظ التعديلات',
                icon: Icons.save_outlined,
                isLoading: _isSaving,
                onPressed: _isSaving ? null : _save,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s12),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            final int columns = c.maxWidth >= 900 ? 2 : 1;
            const double gap = 12;
            final double width = (c.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: <Widget>[
                SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      ..._logoSection(),
                      ..._salesSection(),
                      // «العرض» كان على الموبايل بس في باتش العملة؛ من غيره
                      // مفتاح رمز العملة مالوش طريق على الديسكتوب.
                      ..._displaySection(),
                    ],
                  ),
                ),
                SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      ..._rulesSection(),
                      ..._shiftSection(),
                      ..._attendanceSection(),
                      ..._payrollSection(),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        ..._failureBanner(),
      ],
    );
  }

  List<Widget> _failureBanner() {
    if (_saveFailure == null) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: AppSpacing.s16),
      _ErrorBanner(message: _saveFailureMessage(_saveFailure!)),
    ];
  }

  // ---------------------------------------------------------------------------
  // Sections (shared by the phone and the desktop layout)
  // ---------------------------------------------------------------------------

  List<Widget> _logoSection() {
    return <Widget>[
      const _SectionHeader(
        title: 'شعار الشركة',
        icon: Icons.image_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      const _LogoSection(),
      const SizedBox(height: AppSpacing.s6),
      const _HelperText(
        'يظهر الشعار أعلى كل الإيصالات الحرارية والتقارير A4. '
        'الحجم الأقصى 500 كيلوبايت (PNG أو JPG).',
      ),
      const SizedBox(height: AppSpacing.s16),
    ];
  }

  List<Widget> _salesSection() {
    return <Widget>[
      const _SectionHeader(
        title: 'البيع والضرائب',
        icon: Icons.receipt_long_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        children: <Widget>[
          AppTextField(
            controller: _taxRateController,
            label: 'نسبة الضريبة الافتراضية %',
            hint: 'مثال: 14',
            enabled: !_isSaving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: _validatePercent,
          ),
          const SizedBox(height: AppSpacing.s6),
          const _HelperText(
            'تُطبَّق تلقائيًا على كل فاتورة بيع جديدة. اتركها 0 لتعطيل الضريبة.',
          ),
          const SizedBox(height: AppSpacing.s14),
          AppTextField(
            controller: _maxDiscountController,
            label: 'الحد الأقصى للخصم %',
            hint: 'مثال: 20',
            enabled: !_isSaving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: _validatePercent,
          ),
          const SizedBox(height: AppSpacing.s6),
          const _HelperText(
            'أعلى نسبة خصم يمكن للكاشير تطبيقها على فاتورة. 0 = لا خصومات مسموحة.',
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
    ];
  }

  /// الوردية: إعداد واحد — هل الحركة الكاش محتاجة وردية مفتوحة النهاردة؟
  ///
  /// مقفول (الافتراضي): البيع مش بيتوقف على وردية. أول حركة كاش بتفتح وردية
  /// للكاشير تلقائيًا، والوردية اللي من يوم سابق بتنبه بس.
  /// مشغّل: سلوك ما قبل 19 ديسمبر — مفيش حركة كاش من غير وردية مفتوحة.
  List<Widget> _shiftSection() {
    return <Widget>[
      const _SectionHeader(
        title: 'الوردية',
        icon: Icons.point_of_sale_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        padding: EdgeInsets.zero,
        children: <Widget>[
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              title: const Text('إلزام إغلاق الوردية'),
              subtitle: const Text(
                'لما يتقفل: البيع شغال من غير وردية، وأول حركة كاش بتفتح وردية '
                'للكاشير تلقائيًا. لما يتشغّل: أي حركة كاش محتاجة وردية مفتوحة '
                'النهاردة، ومفيش بيع قبل ما تتفتح.',
              ),
              value: _requireShiftClose,
              onChanged: _isSaving
                  ? null
                  : (bool value) {
                      setState(() => _requireShiftClose = value);
                    },
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
    ];
  }

  List<Widget> _displaySection() {
    return <Widget>[
      const _SectionHeader(
        title: 'العرض',
        icon: Icons.currency_exchange_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        padding: EdgeInsets.zero,
        children: <Widget>[
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              title: const Text('رمز العملة في المبالغ'),
              subtitle: Text(
                'عند التعطيل تظهر المبالغ أرقامًا فقط بدون '
                '«${AppFormatters.currencySymbol}»، في الشاشات والطباعة.',
              ),
              value: _showCurrencySymbol,
              onChanged:
                  _isSavingCurrencySymbol ? null : _toggleShowCurrencySymbol,
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s6),
      const _HelperText(
        'الأرقام نفسها ما تتغيّرش — الإعداد بيغيّر طريقة العرض بس.',
      ),
      const SizedBox(height: AppSpacing.s16),
    ];
  }

  /// الحضور: يوم الراحة الأسبوعي.
  ///
  /// محمد (19 ديسمبر): لكل شركة يوم راحة أسبوعي، والافتراضي **مفيش**. شاشة
  /// الحضور مش بتحسبه غياب.
  /// حساب الراتب: الأساس ÷ ٣٠ أو ÷ أيام الشهر، معامل الإضافي، خصم يوم
  /// الغياب، وخصم يوم الإجازة غير المدفوعة. كل الأرقام دي بتتحدد من الشركة —
  /// مفيش رقم ثابت في الكود.
  List<Widget> _payrollSection() {
    final bool fixed = _payrollDayBasis == 'fixed_30';
    return <Widget>[
      const _SectionHeader(
        title: 'حساب الراتب',
        icon: Icons.payments_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        children: <Widget>[
          _CreditModeOption(
            title: 'أجر اليوم = الأساس ÷ عدد أيام ثابت',
            description: 'الافتراضي ٣٠ يوم. تقدر تغيّر العدد تحت.',
            selected: fixed,
            enabled: !_isSaving,
            onTap: () => setState(() => _payrollDayBasis = 'fixed_30'),
          ),
          _CreditModeOption(
            title: 'أجر اليوم = الأساس ÷ أيام الشهر',
            description: 'الشهر اللي فيه ٣١ يوم بيقسم على ٣١، وهكذا.',
            selected: !fixed,
            enabled: !_isSaving,
            onTap: () => setState(() => _payrollDayBasis = 'month_days'),
          ),
          const SizedBox(height: AppSpacing.s12),
          if (fixed) ...<Widget>[
            AppTextField(
              controller: _payrollFixedDaysController,
              label: 'عدد أيام الأساس',
              hint: 'مثال: 30',
              enabled: !_isSaving,
              keyboardType: TextInputType.number,
              validator: _validateFixedDays,
            ),
            const SizedBox(height: AppSpacing.s14),
          ],
          AppTextField(
            controller: _overtimeMultiplierController,
            label: 'معامل ساعة الإضافي',
            hint: 'مثال: 1.5',
            enabled: !_isSaving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: _validatePayrollFactor,
          ),
          const SizedBox(height: AppSpacing.s6),
          const _HelperText(
            'ساعة الإضافي = (أجر اليوم ÷ ٨) × المعامل. الافتراضي ١٫٥.',
          ),
          const SizedBox(height: AppSpacing.s14),
          AppTextField(
            controller: _absenceFactorController,
            label: 'خصم يوم الغياب (معامل من أجر اليوم)',
            hint: 'مثال: 1',
            enabled: !_isSaving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: _validatePayrollFactor,
          ),
          const SizedBox(height: AppSpacing.s6),
          const _HelperText(
            '١ = خصم يوم كامل، ٠٫٥ = نص يوم. التأخير مش داخل الخصم — تقرير بس.',
          ),
          const SizedBox(height: AppSpacing.s14),
          AppTextField(
            controller: _unpaidLeaveFactorController,
            label: 'خصم يوم الإجازة غير المدفوعة (معامل من أجر اليوم)',
            hint: 'مثال: 1',
            enabled: !_isSaving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: _validatePayrollFactor,
          ),
          const SizedBox(height: AppSpacing.s6),
          const _HelperText(
            'الإجازة المدفوعة مفيش عليها خصم. غير المدفوعة بتتخصم بالمعامل ده.',
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
    ];
  }

  String? _validateFixedDays(String? value) {
    final int? parsed = int.tryParse((value ?? '').trim());
    if (parsed == null) return 'الرجاء إدخال رقم صحيح';
    if (parsed < 1 || parsed > 31) return 'من ١ إلى ٣١ يوم';
    return null;
  }

  String? _validatePayrollFactor(String? value) {
    final double? parsed = double.tryParse((value ?? '').trim());
    if (parsed == null) return 'الرجاء إدخال رقم صحيح';
    if (parsed < 0) return 'لا يمكن أن تكون القيمة سالبة';
    if (parsed > 10) return 'القيمة كبيرة جدًا';
    return null;
  }

  List<Widget> _attendanceSection() {
    return <Widget>[
      const _SectionHeader(
        title: 'الحضور',
        icon: Icons.event_available_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        padding: EdgeInsets.zero,
        children: <Widget>[
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              title: const Text('يوم الراحة الأسبوعي'),
              subtitle: const Text(
                'اليوم اللي الشركة بتقفل فيه كل أسبوع. شاشة الحضور مش بتحسبه '
                'غياب. الافتراضي: مفيش.',
              ),
              trailing: DropdownButton<int>(
                value: _restWeekday ?? 0,
                underline: const SizedBox.shrink(),
                onChanged: _isSaving
                    ? null
                    : (int? value) => setState(
                          () => _restWeekday =
                              (value == null || value == 0) ? null : value,
                        ),
                items: <DropdownMenuItem<int>>[
                  const DropdownMenuItem<int>(
                    value: 0,
                    child: Text('مفيش'),
                  ),
                  for (final int day in kWeekdayNames.keys)
                    DropdownMenuItem<int>(
                      value: day,
                      child: Text(kWeekdayNames[day]!),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
    ];
  }

  List<Widget> _rulesSection() {
    return <Widget>[
      const _SectionHeader(
        title: 'قواعد البيع',
        icon: Icons.rule_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        padding: EdgeInsets.zero,
        children: <Widget>[
          // ListTile جوه DecoratedBox بيكسر assertion الخلفية/الـripple،
          // فبنلفّه في Material شفاف: الشكل زي ما هو بالظبط.
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              title: const Text('السماح بالبيع بدون رصيد'),
              subtitle: const Text(
                'يتيح للكاشير بيع منتج حتى لو كان رصيده صفرًا أو أقل من الكمية المطلوبة.',
              ),
              value: _allowSaleWithoutStock,
              onChanged: _isSaving
                  ? null
                  : (bool value) {
                      setState(() => _allowSaleWithoutStock = value);
                    },
            ),
          ),
          const Divider(height: 1),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              title: const Text('السماح بالبيع الآجل'),
              subtitle: const Text(
                'يتيح إتمام البيع مع ترك المبلغ مستحقًا على رصيد العميل.',
              ),
              value: _allowCreditSale,
              onChanged: _isSaving
                  ? null
                  : (bool value) {
                      setState(() => _allowCreditSale = value);
                    },
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
      const _SectionHeader(
        title: 'الحضور',
        icon: Icons.schedule_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        padding: EdgeInsets.zero,
        children: <Widget>[
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              title: const Text('بداية العمل'),
              subtitle: Text(
                _workStartTime,
                textDirection: TextDirection.ltr,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              trailing: const Icon(Icons.schedule),
              onTap: _isSaving ? null : _pickWorkStartTime,
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
      const _SectionHeader(
        title: 'حد الائتمان للعميل',
        icon: Icons.speed_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        children: <Widget>[
          Text(
            'بيشتغل لما العميل يكون ليه حد محدد، والرصيد بعد الفاتورة يعدّيه.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.meta,
                  height: 1.5,
                ),
          ),
          const SizedBox(height: AppSpacing.s8),
          _CreditModeOption(
            title: 'تحذير بس (الافتراضي)',
            description:
                'الكاشير بيشوف تحذير بالحد والزيادة، ويكمّل البيع لو أكّد.',
            selected: _creditLimitMode != 'block',
            enabled: !_isSavingCreditMode,
            onTap: () => _setCreditLimitMode('warn'),
          ),
          _CreditModeOption(
            title: 'منع البيع',
            description:
                'نقطة البيع بترفض إتمام البيع، والكاشير بيشوف رسالة إن العميل '
                'عدّى الحد ولازم تسوية.',
            selected: _creditLimitMode == 'block',
            enabled: !_isSavingCreditMode,
            onTap: () => _setCreditLimitMode('block'),
          ),
        ],
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Validators
  // ---------------------------------------------------------------------------

  String? _validatePercent(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'الرجاء إدخال قيمة';
    final double? parsed = double.tryParse(trimmed);
    if (parsed == null) return 'الرجاء إدخال رقم صحيح';
    if (parsed < 0) return 'لا يمكن أن تكون القيمة سالبة';
    if (parsed > 100) return 'القيمة يجب ألا تتجاوز 100';
    return null;
  }

  // ---------------------------------------------------------------------------
  // Localization
  // ---------------------------------------------------------------------------

  static String _errorMessage(Object error) {
    final String? server = serverMessageOf(error);
    if (server != null) return server;
    if (error is CompanySettingsException) {
      return _failureMessage(error.type);
    }
    return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
  }

  static String _saveFailureMessage(CompanySettingsFailureType type) =>
      _failureMessage(type);

  static String _failureMessage(CompanySettingsFailureType type) {
    switch (type) {
      case CompanySettingsFailureType.network:
        return 'تعذّر الاتصال بالخادم. تحقق من اتصالك بالإنترنت.';
      case CompanySettingsFailureType.unauthorized:
        return 'ليس لديك صلاحية لتعديل الإعدادات. تواصل مع مدير الشركة.';
      case CompanySettingsFailureType.notFound:
        return 'لم يتم العثور على إعدادات هذه الشركة.';
      case CompanySettingsFailureType.invalidTaxRate:
        return 'نسبة الضريبة يجب أن تكون بين 0 و 100.';
      case CompanySettingsFailureType.invalidDiscountLimit:
        return 'حد الخصم يجب أن يكون بين 0 و 100.';
      case CompanySettingsFailureType.invalidFooter:
        return 'نص التذييل غير صالح (فارغ أو يتجاوز 200 حرف).';
      case CompanySettingsFailureType.invalidResponse:
        return 'تعذّر قراءة البيانات من الخادم.';
      case CompanySettingsFailureType.unknown:
        return 'تعذّر حفظ الإعدادات. حاول مرة أخرى.';
    }
  }
}

// ============================================================================
// Logo section
// ============================================================================

class _LogoSection extends ConsumerStatefulWidget {
  const _LogoSection();

  @override
  ConsumerState<_LogoSection> createState() => _LogoSectionState();
}

class _LogoSectionState extends ConsumerState<_LogoSection> {
  static const int _maxBytes = 500 * 1024; // 500 KB

  bool _isUploading = false;
  bool _isDeleting = false;
  String? _errorMessage;

  Future<void> _pickAndUpload() async {
    if (_isUploading || _isDeleting) return;

    setState(() {
      _errorMessage = null;
    });

    final ImagePicker picker = ImagePicker();
    XFile? file;
    try {
      file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 90,
      );
    } on Object catch (e, s) {
      AppLogger.error('Image picker failed', e, s);
      if (mounted) {
        setState(() => _errorMessage = 'تعذّر فتح الصور. تحقق من الصلاحيات.');
      }
      return;
    }

    if (file == null) return; // User cancelled.

    final Uint8List bytes = await file.readAsBytes();
    if (bytes.length > _maxBytes) {
      if (mounted) {
        setState(() => _errorMessage =
            'حجم الصورة يتجاوز 500 كيلوبايت. اختر صورة أصغر.');
      }
      return;
    }

    final String? companyId = _currentCompanyId();
    if (companyId == null) {
      if (mounted) {
        setState(() => _errorMessage = 'لم يتم اختيار شركة.');
      }
      return;
    }

    setState(() => _isUploading = true);

    try {
      final String extension = _extensionOf(file.name);
      final String url = await ref.read(logoStorageServiceProvider).upload(
        companyId: companyId,
        bytes: bytes,
        fileExtension: extension,
      );

      await ref
          .read(companySettingsProvider.notifier)
          .updateSettings(logoUrl: url);

      await const LogoCacheService().save(companyId, bytes);

      if (!mounted) return;
      setState(() => _isUploading = false);
      _snack('تم رفع الشعار.');
    } on LogoStorageException catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _errorMessage = e.message;
      });
    } on Object catch (e, s) {
      AppLogger.error('Logo upload flow failed', e, s);
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _errorMessage = 'تعذّر رفع الشعار. حاول مرة أخرى.';
      });
    }
  }

  Future<void> _delete() async {
    if (_isUploading || _isDeleting) return;

    final String? companyId = _currentCompanyId();
    if (companyId == null) return;

    setState(() {
      _isDeleting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(logoStorageServiceProvider).delete(companyId);
      await ref
          .read(companySettingsProvider.notifier)
          .updateSettings(clearLogo: true);
      await const LogoCacheService().clear(companyId);

      if (!mounted) return;
      setState(() => _isDeleting = false);
      _snack('تم حذف الشعار.');
    } on Object catch (e, s) {
      AppLogger.error('Logo delete flow failed', e, s);
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _errorMessage = 'تعذّر حذف الشعار.';
      });
    }
  }

  String? _currentCompanyId() {
    final CompanySettings? s =
        ref.read(companySettingsProvider).valueOrNull;
    if (s == null || s.companyId.isEmpty) return null;
    return s.companyId;
  }

  static String _extensionOf(String fileName) {
    final int dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return 'png';
    return fileName.substring(dot + 1).toLowerCase();
  }

  void _snack(String message) {
    showAppMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AsyncValue<CompanySettings> async =
        ref.watch(companySettingsProvider);
    final CompanySettings? settings = async.valueOrNull;
    final String? logoUrl = settings?.logoUrl;
    final bool hasLogo = logoUrl != null && logoUrl.isNotEmpty;
    final bool busy = _isUploading || _isDeleting;

    return _Card(
      children: <Widget>[
        Center(
          child: SizedBox(
            width: 140,
            height: 140,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: hasLogo
                    ? Image.network(
                        logoUrl,
                        fit: BoxFit.contain,
                        loadingBuilder: (
                          BuildContext _,
                          Widget child,
                          ImageChunkEvent? progress,
                        ) {
                          if (progress == null) return child;
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        },
                        errorBuilder: (
                          BuildContext _,
                          Object error,
                          StackTrace? __,
                        ) {
                          return Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              size: 36,
                              color: scheme.onSurfaceVariant,
                            ),
                          );
                        },
                      )
                    : Center(
                        child: Icon(
                          Icons.image_outlined,
                          size: 40,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
              ),
            ),
          ),
        ),

        if (busy) ...<Widget>[
          const SizedBox(height: AppSpacing.s12),
          const Center(
            child: SizedBox(
              width: AppSpacing.s20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ],

        if (_errorMessage != null) ...<Widget>[
          const SizedBox(height: AppSpacing.s12),
          _ErrorBanner(message: _errorMessage!),
        ],

        const SizedBox(height: AppSpacing.s16),

        AppButton(
          label: hasLogo ? 'تغيير الشعار' : 'رفع الشعار',
          icon: hasLogo ? Icons.swap_horiz : Icons.upload_outlined,
          expanded: true,
          isLoading: _isUploading,
          onPressed: busy ? null : _pickAndUpload,
        ),
        if (hasLogo) ...<Widget>[
          const SizedBox(height: AppSpacing.s8),
          AppButton(
            label: 'حذف الشعار',
            icon: Icons.delete_outline,
            variant: AppButtonVariant.danger,
            expanded: true,
            isLoading: _isDeleting,
            onPressed: busy ? null : _delete,
          ),
        ],
      ],
    );
  }
}

// ============================================================================
// Section header
// ============================================================================

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      children: <Widget>[
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: scheme.primary),
        ),
        const SizedBox(width: AppSpacing.s10),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// Card
// ============================================================================

class _Card extends StatelessWidget {
  const _Card({required this.children, this.padding});

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: padding ?? const EdgeInsets.all(AppSpacing.s14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

// ============================================================================
// Helper text
// ============================================================================

class _HelperText extends StatelessWidget {
  const _HelperText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

// ============================================================================
// Error banner
// ============================================================================

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.error.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s14,
          vertical: AppSpacing.s12,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.error_outline,
              color: scheme.onErrorContainer,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// خيار واحد من خيارات وضع حد الائتمان (تحذير / منع).
class _CreditModeOption extends StatelessWidget {
  const _CreditModeOption({
    required this.title,
    required this.description,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String description;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s12,
            vertical: AppSpacing.s10,
          ),
          decoration: BoxDecoration(
            color: selected ? scheme.primary.withValues(alpha: 0.06) : null,
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 20,
                color: selected ? scheme.primary : AppColors.meta,
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: AppFontSize.f10_5,
                        height: 1.45,
                        color: AppColors.meta,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
