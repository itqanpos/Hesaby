// lib/features/companies/presentation/pages/company_profile_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../domain/entities/company.dart';
import '../../domain/entities/company_subscription.dart';
import '../../domain/repositories/company_repository.dart';
import '../providers/company_context_provider.dart';
import '../providers/company_context_state.dart';
import '../providers/subscription_providers.dart';
import '../../../../shared/layouts/page_action.dart';

/// Company profile page — basic identity, tax identification, contact
/// info and regional settings of the currently selected company.
class CompanyProfilePage extends ConsumerStatefulWidget {
  const CompanyProfilePage({super.key});

  @override
  ConsumerState<CompanyProfilePage> createState() =>
      _CompanyProfilePageState();
}

class _CompanyProfilePageState extends ConsumerState<CompanyProfilePage> {
  static const List<String> _currencies = <String>[
    'EGP',
    'SAR',
    'AED',
    'KWD',
    'QAR',
    'BHD',
    'OMR',
    'JOD',
    'USD',
    'EUR',
  ];

  static const List<String> _timezones = <String>[
    'Africa/Cairo',
    'Africa/Casablanca',
    'Africa/Tunis',
    'Africa/Algiers',
    'Africa/Khartoum',
    'Asia/Riyadh',
    'Asia/Dubai',
    'Asia/Kuwait',
    'Asia/Qatar',
    'Asia/Bahrain',
    'Asia/Muscat',
    'Asia/Amman',
    'Asia/Beirut',
    'Asia/Baghdad',
    'UTC',
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _legalNameController;
  late final TextEditingController _taxNumberController;
  late final TextEditingController _commercialRegisterController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _addressController;

  String _currency = 'EGP';
  String _timezone = 'Africa/Cairo';

  bool _initialized = false;
  bool _isSaving = false;
  CompanyFailureType? _saveFailure;

  /// آخر قيم محفوظة — عليها بيتحدد لو فيه تغييرات، فزرار الحفظ بيتعطّل
  /// لما مفيش حاجة تتغيّر.
  final Map<String, String> _saved = <String, String>{};

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController()..addListener(_onFieldChanged);
    _legalNameController = TextEditingController()
      ..addListener(_onFieldChanged);
    _taxNumberController = TextEditingController()
      ..addListener(_onFieldChanged);
    _commercialRegisterController = TextEditingController()
      ..addListener(_onFieldChanged);
    _phoneController = TextEditingController()..addListener(_onFieldChanged);
    _emailController = TextEditingController()..addListener(_onFieldChanged);
    _addressController = TextEditingController()..addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (mounted && _initialized) setState(() {});
  }

  /// بصمة القيم الحالية — لو اختلفت عن المحفوظة يبقى فيه تغييرات.
  Map<String, String> get _current => <String, String>{
        'name': _nameController.text.trim(),
        'legalName': _legalNameController.text.trim(),
        'taxNumber': _taxNumberController.text.trim(),
        'commercialRegister': _commercialRegisterController.text.trim(),
        'phone': _phoneController.text.trim(),
        'email': _emailController.text.trim(),
        'address': _addressController.text.trim(),
        'currency': _currency,
        'timezone': _timezone,
      };

  bool get _hasChanges {
    if (!_initialized) return false;
    final Map<String, String> now = _current;
    for (final String key in now.keys) {
      if (now[key] != _saved[key]) return true;
    }
    return false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _legalNameController.dispose();
    _taxNumberController.dispose();
    _commercialRegisterController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Hydration
  // ---------------------------------------------------------------------------

  void _hydrate(Company company) {
    if (_initialized) return;
    _initialized = true;

    _nameController.text = company.name;
    _legalNameController.text = company.legalName ?? '';
    _taxNumberController.text = company.taxNumber ?? '';
    _commercialRegisterController.text = company.commercialRegister ?? '';
    _phoneController.text = company.phone ?? '';
    _emailController.text = company.email ?? '';
    _addressController.text = company.address ?? '';

    _currency = _currencies.contains(company.currency)
        ? company.currency
        : _currencies.first;
    _timezone = _timezones.contains(company.timezone)
        ? company.timezone
        : _timezones.first;

    _saved
      ..clear()
      ..addAll(_current);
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

    setState(() => _isSaving = true);

    try {
      await ref.read(companyContextProvider.notifier).updateCurrentCompany(
            name: _nameController.text.trim(),
            currency: _currency,
            timezone: _timezone,
            legalName: _emptyToNull(_legalNameController.text),
            phone: _emptyToNull(_phoneController.text),
            email: _emptyToNull(_emailController.text),
            address: _emptyToNull(_addressController.text),
            taxNumber: _emptyToNull(_taxNumberController.text),
            commercialRegister: _emptyToNull(
              _commercialRegisterController.text,
            ),
          );

      if (!mounted) return;
      setState(() {
        _saved
          ..clear()
          ..addAll(_current);
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تم حفظ بيانات الشركة.')),
        );
    } on CompanyException catch (error) {
      if (!mounted) return;
      // The banner under the form carries the reason; a snackbar on top of it
      // only repeats it, and used to print the raw exception for debugging.
      setState(() => _saveFailure = error.type);
    } on Object catch (_) {
      if (!mounted) return;
      setState(() => _saveFailure = CompanyFailureType.unknown);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  static String? _emptyToNull(String value) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  // ---------------------------------------------------------------------------
  // Validators
  // ---------------------------------------------------------------------------

  String? _validateName(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'الرجاء إدخال اسم الشركة';
    }
    if (trimmed.length > 200) {
      return 'الاسم طويل جدًا (الحد الأقصى 200 حرف)';
    }
    return null;
  }

  String? _validateOptional(
    String? value,
    int maxLength,
    String label,
  ) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxLength) {
      return '$label طويل جدًا (الحد الأقصى $maxLength حرف)';
    }
    return null;
  }

  String? _validateTaxNumber(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 50) {
      return 'الرقم الضريبي طويل جدًا (الحد الأقصى 50 حرف)';
    }
    if (!RegExp(r'^[0-9A-Za-z\-\/]+$').hasMatch(trimmed)) {
      return 'الرقم الضريبي يحتوي على رموز غير مسموحة';
    }
    return null;
  }

  String? _validateCommercialRegister(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 50) {
      return 'السجل التجاري طويل جدًا (الحد الأقصى 50 حرف)';
    }
    if (!RegExp(r'^[0-9A-Za-z\-\/]+$').hasMatch(trimmed)) {
      return 'السجل التجاري يحتوي على رموز غير مسموحة';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 200) {
      return 'البريد الإلكتروني طويل جدًا';
    }
    final RegExp pattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!pattern.hasMatch(trimmed)) {
      return 'صيغة البريد الإلكتروني غير صحيحة';
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final CompanyContextState contextState = ref.watch(companyContextProvider);
    final Company? company = contextState.currentCompany;
    final bool desk = isDeskLayout(context);

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? Theme.of(context).scaffoldBackgroundColor : null,
      // «حفظ التعديلات» إجراء الصفحة الأساسي زي شاشة الصلاحيات والملف
      // الشخصي: زرار ظاهر في الهيدر، وبيتعطّل لما مفيش تغييرات. على
      // الويندوز الشريط مخفي فبنحط نفس الزرار في سطر العنوان.
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.save_outlined,
          label: _isSaving ? 'جارٍ الحفظ' : 'حفظ التعديلات',
          isPrimary: true,
          isEnabled: _hasChanges && !_isSaving,
          onSelected: _save,
        ),
      ],
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => context.goNamed(AppRouter.settingsName),
        ),
        title: const Text('بيانات الشركة')),
      body: _buildBody(contextState, company),
    );
  }

  Widget _buildBody(
    CompanyContextState contextState,
    Company? company,
  ) {
    if (company != null) {
      _hydrate(company);
      return _buildForm();
    }

    if (contextState.isLoadingCompanies) {
      return const AppLoader();
    }

    if (contextState.companiesFailure != null) {
      return AppErrorView(
        title: 'تعذّر تحميل بيانات الشركة',
        message: _failureMessage(contextState.companiesFailure!),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.read(companyContextProvider.notifier).refresh(),
      );
    }

    return const AppEmptyView(
      icon: Icons.business_outlined,
      title: 'لا توجد شركة محددة',
      message: 'اختر شركة من الصفحة الرئيسية ثم عد إلى هنا.',
    );
  }

  Widget _buildForm() {
    final bool desk = isDeskLayout(context);
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: desk ? _buildDeskForm(context) : _buildPhoneForm(),
    );
  }

  // ---------------------------------------------------------------------------
  // Phone layout (unchanged)
  // ---------------------------------------------------------------------------

  Widget _buildPhoneForm() {
    return ListView(
      padding: const EdgeInsets.only(top: 12, bottom: 24),
      children: <Widget>[
        ..._subscriptionAndBasic(),
        ..._taxSection(),
        ..._contactSection(),
        ..._regionalSection(),
        ..._failureBanner(),
        const SizedBox(height: AppSpacing.s24),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Desktop layout
  // ---------------------------------------------------------------------------

  /// الويندوز: العنوان و«حفظ التعديلات» في سطر واحد فوق، والبيانات في
  /// عمودين (الأساسية والضريبية يمين، الاتصال والإقليمية شمال) بدل قايمة
  /// طويلة في نص شاشة عريضة.
  Widget _buildDeskForm(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              onPressed: _isSaving
                  ? null
                  : () {
                      if (context.mounted) {
                        Navigator.of(context).maybePop();
                      }
                    },
              icon: const Icon(Icons.arrow_forward),
              tooltip: 'رجوع',
            ),
            const SizedBox(width: AppSpacing.s4),
            Text(
              'بيانات الشركة',
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Text(
                'البيانات اللي بتظهر على الفواتير والتقارير.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(
              width: 190,
              child: AppButton(
                label: _isSaving ? 'جارٍ الحفظ' : 'حفظ التعديلات',
                icon: Icons.save_outlined,
                isLoading: _isSaving,
                onPressed: _hasChanges && !_isSaving ? _save : null,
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
                      ..._subscriptionAndBasic(),
                      ..._taxSection(),
                    ],
                  ),
                ),
                SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      ..._contactSection(),
                      ..._regionalSection(),
                      ..._failureBanner(),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  List<Widget> _failureBanner() {
    if (_saveFailure == null) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: AppSpacing.s16),
      _ErrorBanner(message: _failureMessage(_saveFailure!)),
    ];
  }

  // ---------------------------------------------------------------------------
  // Sections (shared by the phone and the desktop layout)
  // ---------------------------------------------------------------------------

  List<Widget> _subscriptionAndBasic() {
    return <Widget>[
      const _SubscriptionContextCard(),
      const _SectionHeader(
        title: 'البيانات الأساسية',
        icon: Icons.badge_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        children: <Widget>[
          AppTextField(
            controller: _nameController,
            label: 'اسم الشركة *',
            hint: 'مثال: مؤسسة النور',
            enabled: !_isSaving,
            validator: _validateName,
          ),
          const SizedBox(height: AppSpacing.s14),
          AppTextField(
            controller: _legalNameController,
            label: 'الاسم القانوني',
            hint: 'الاسم كما يظهر في الأوراق الرسمية',
            enabled: !_isSaving,
            validator: (String? v) => _validateOptional(v, 300, 'الاسم القانوني'),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
    ];
  }

  List<Widget> _taxSection() {
    return <Widget>[
      const _SectionHeader(
        title: 'البيانات الضريبية',
        icon: Icons.receipt_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        children: <Widget>[
          AppTextField(
            controller: _taxNumberController,
            label: 'الرقم الضريبي',
            hint: 'مثال: 123-456-789',
            enabled: !_isSaving,
            validator: _validateTaxNumber,
          ),
          const SizedBox(height: AppSpacing.s6),
          const _HelperText(
            'يُطبع على الفواتير عند تفعيله من إعدادات الشركة.',
          ),
          const SizedBox(height: AppSpacing.s14),
          AppTextField(
            controller: _commercialRegisterController,
            label: 'السجل التجاري',
            hint: 'مثال: 12345',
            enabled: !_isSaving,
            validator: _validateCommercialRegister,
          ),
          const SizedBox(height: AppSpacing.s6),
          const _HelperText(
            'يُطبع على الفواتير عند تفعيله من إعدادات الشركة.',
          ),
        ],
      ),
    ];
  }

  List<Widget> _contactSection() {
    return <Widget>[
      const _SectionHeader(
        title: 'معلومات الاتصال',
        icon: Icons.contact_phone_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        children: <Widget>[
          AppTextField(
            controller: _phoneController,
            label: 'رقم الهاتف',
            hint: 'مثال: 0223456789',
            enabled: !_isSaving,
            keyboardType: TextInputType.phone,
            validator: (String? v) => _validateOptional(v, 30, 'رقم الهاتف'),
          ),
          const SizedBox(height: AppSpacing.s14),
          AppTextField(
            controller: _emailController,
            label: 'البريد الإلكتروني',
            hint: 'example@company.com',
            enabled: !_isSaving,
            keyboardType: TextInputType.emailAddress,
            validator: _validateEmail,
          ),
          const SizedBox(height: AppSpacing.s14),
          AppTextField(
            controller: _addressController,
            label: 'العنوان',
            hint: 'العنوان الكامل',
            enabled: !_isSaving,
            maxLines: 3,
            validator: (String? v) => _validateOptional(v, 500, 'العنوان'),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
    ];
  }

  List<Widget> _regionalSection() {
    return <Widget>[
      const _SectionHeader(
        title: 'الإعدادات الإقليمية',
        icon: Icons.public_outlined,
      ),
      const SizedBox(height: AppSpacing.s10),
      _Card(
        children: <Widget>[
          _DropdownField<String>(
            label: 'العملة',
            value: _currency,
            items: _currencies,
            enabled: !_isSaving,
            labelBuilder: (String value) => value,
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _currency = value);
              }
            },
          ),
          const SizedBox(height: AppSpacing.s14),
          _DropdownField<String>(
            label: 'المنطقة الزمنية',
            value: _timezone,
            items: _timezones,
            enabled: !_isSaving,
            labelBuilder: (String value) => value,
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _timezone = value);
              }
            },
          ),
          const SizedBox(height: AppSpacing.s8),
          const _HelperText(
            'تُستخدم العملة في الفواتير والتقارير، والمنطقة الزمنية في تواريخ الفواتير.',
          ),
        ],
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Localization
  // ---------------------------------------------------------------------------

  static String _failureMessage(CompanyFailureType type) {
    switch (type) {
      case CompanyFailureType.network:
        return 'تعذّر الاتصال بالخادم. تحقق من اتصالك بالإنترنت.';
      case CompanyFailureType.unauthorized:
        return 'ليس لديك صلاحية لتعديل بيانات الشركة. '
            'تواصل مع المالك أو المدير.';
      case CompanyFailureType.noCompanies:
        return 'لم يتم العثور على شركات مرتبطة بحسابك.';
      case CompanyFailureType.companyNotAccessible:
        return 'لا يمكن الوصول إلى هذه الشركة.';
      case CompanyFailureType.noBranches:
        return 'لا توجد فروع متاحة لهذه الشركة.';
      case CompanyFailureType.invalidResponse:
        return 'تعذّر قراءة البيانات من الخادم.';
      case CompanyFailureType.unknown:
        return 'تعذّر حفظ البيانات. حاول مرة أخرى.';
    }
  }
}

// ============================================================================
// Subscription contextual card
// ============================================================================

class _SubscriptionContextCard extends ConsumerWidget {
  const _SubscriptionContextCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanySubscription? sub = ref.watch(subscriptionProvider);
    if (sub == null) return const SizedBox.shrink();

    if (sub.isActive && !sub.isExpiringSoon) {
      return const SizedBox.shrink();
    }

    final _CardStyle style = _resolveStyle(sub);

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        color: style.background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.pushNamed(AppRouter.subscriptionName),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: style.iconBackground,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    style.icon,
                    color: style.foreground,
                    size: 22,
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        style.title,
                        style: TextStyle(
                          color: style.foreground,
                          fontWeight: FontWeight.w800,
                          fontSize: AppFontSize.f14,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        style.subtitle,
                        style: TextStyle(
                          color: style.foreground.withValues(alpha: 0.85),
                          fontSize: AppFontSize.f12,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s6),
                Icon(
                  Icons.chevron_left,
                  color: style.foreground,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static _CardStyle _resolveStyle(CompanySubscription sub) {
    if (sub.isExpired) {
      return const _CardStyle(
        background: AppColors.dangerBgSoft,
        iconBackground: Color(0xFFFFCDD2),
        foreground: AppColors.dangerDeep,
        icon: Icons.error_outline,
        title: 'اشتراكك منتهي — الحساب للقراءة فقط',
        subtitle: 'اضغط للاطلاع على طرق التجديد',
      );
    }

    if (sub.isTrial) {
      final int? days = sub.daysRemaining;
      if (days != null && days <= 3) {
        return _CardStyle(
          background: AppColors.warningBgWarm,
          iconBackground: AppColors.warningBorder,
          foreground: AppColors.warningFgStrong,
          icon: Icons.hourglass_bottom_outlined,
          title: days == 0
              ? 'تجربتك تنتهي اليوم'
              : 'تجربتك تنتهي بعد $days ${days == 1 ? "يوم" : "أيام"}',
          subtitle: 'ارفع باقتك لتفادي التوقف',
        );
      }
      return _CardStyle(
        background: AppColors.warningBgCream,
        iconBackground: const Color(0xFFFFECB3),
        foreground: AppColors.warningFgMuted,
        icon: Icons.card_giftcard_outlined,
        title: days == null
            ? 'أنت في الفترة التجريبية'
            : 'تجربة مجانية — $days ${days == 1 ? "يوم" : "أيام"} متبقية',
        subtitle: 'اختر باقتك قبل انتهاء التجربة',
      );
    }

    final int? days = sub.daysRemaining;
    return _CardStyle(
      background: AppColors.warningBgCream,
      iconBackground: const Color(0xFFFFECB3),
      foreground: AppColors.warningFgMuted,
      icon: Icons.event_available_outlined,
      title: days == null
          ? 'اشتراكك يقترب من الانتهاء'
          : 'اشتراكك ينتهي بعد $days ${days == 1 ? "يوم" : "أيام"}',
      subtitle: 'جدّد الآن لتجنب التوقف',
    );
  }
}

class _CardStyle {
  const _CardStyle({
    required this.background,
    required this.iconBackground,
    required this.foreground,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final Color background;
  final Color iconBackground;
  final Color foreground;
  final IconData icon;
  final String title;
  final String subtitle;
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
  const _Card({required this.children});

  final List<Widget> children;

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
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

// ============================================================================
// Dropdown field
// ============================================================================

class _DropdownField<T> extends StatelessWidget {
  const _DropdownField({
    required this.label,
    required this.value,
    required this.items,
    required this.enabled,
    required this.labelBuilder,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final bool enabled;
  final String Function(T value) labelBuilder;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 4,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          items: <DropdownMenuItem<T>>[
            for (final T item in items)
              DropdownMenuItem<T>(
                value: item,
                child: Text(
                  labelBuilder(item),
                  style: theme.textTheme.bodyLarge,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: enabled ? onChanged : null,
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
      padding: const EdgeInsets.symmetric(horizontal: 4),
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
          horizontal: 14,
          vertical: 12,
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
