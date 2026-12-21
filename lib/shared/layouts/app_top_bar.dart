// lib/shared/layouts/app_top_bar.dart

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/config/app_constants.dart';
import 'page_action.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/cash/domain/entities/cash_entities.dart';
import '../../features/cash/presentation/providers/cash_providers.dart';
import '../../features/companies/presentation/providers/company_context_provider.dart';
import '../../features/companies/presentation/providers/company_context_state.dart';
import '../../features/notifications/presentation/widgets/notifications_bell.dart';
import '../widgets/shift_status_refresher.dart';
import 'nav_glyph.dart';

/// شريط التطبيق الموحّد (من الموك أب المعتمد).
///
/// كل الشاشات بتستخدمه من خلال [AppShell]، اللي بيحوّل أي `AppBar` عادية ليه.
/// الشاشات اللي عندها شريط مخصص (بحث/فلاتر بـ`bottom` أو `flexibleSpace`)
/// بتفضل زي ما هي — [AppTopBar.fromAppBar] بيرجّعها من غير تغيير.
///
/// المقاسات من الموك أب: ارتفاع 56، خلفية بيضاء، خط سفلي #E2E8E7، زرار منيو
/// 34×34 radius 10، عنوان 16/800 + سطر فرعي 10، جرس إشعارات وأفاتار 30.
class AppTopBar extends ConsumerWidget implements PreferredSizeWidget {
  const AppTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const <Widget>[],
    this.pageActions = const <PageAction>[],
    this.bottom,
    this.centerTitle = false,
    this.toolbarHeight = AppColors.sizeHeader,
    this.showMenuButton = true,
    this.foregroundColor,
  });

  /// عنوان الشاشة (نص أو widget).
  final Widget title;

  /// السطر اللي تحت العنوان: «الفرع · وردية مفتوحة».
  final String? subtitle;

  final Widget? leading;
  final List<Widget> actions;

  /// إجراءات الصفحة كداتا. بتتحوّل لزرار واحد أو قايمة «إجراءات».
  final List<PageAction> pageActions;
  final PreferredSizeWidget? bottom;
  final bool centerTitle;
  final double toolbarHeight;

  /// زرار فتح القايمة — بيتشال على سطح المكتب لأن السايد بار ظاهر.
  final bool showMenuButton;

  final Color? foregroundColor;

  static const double _barHeight = AppColors.sizeHeader;

  /// نسخة للمقارنة: هيدر فاتح بدل الكحلي.
  ///
  /// `true` = خلفية سطح فاتح، نص وأيقونات `onSurface`، وخط فاصل رفيع تحت
  /// الهيدر. `false` = الهيدر الكحلي المعتمد. العلم ده هو المكان الوحيد اللي
  /// بيتحكم في النسختين، فإرجاع الكحلي = قيمة واحدة.
  static const bool lightHeader = true;

  @override
  Size get preferredSize =>
      Size.fromHeight(toolbarHeight + (bottom?.preferredSize.height ?? 0));

  /// بيحوّل `AppBar` عادية لشريط موحّد، وبيرجّعها زي ما هي لو الشاشة عندها
  /// شريط مخصص (بحث/فلاتر) عشان ما نكسرش حاجة.
  static PreferredSizeWidget? fromAppBar(
    AppBar bar, {
    String? subtitle,
    bool showMenuButton = true,
    Widget? leading,
    List<Widget> extraActions = const <Widget>[],
    List<PageAction> pageActions = const <PageAction>[],
  }) {
    // شريط فيه بحث/فلاتر مخصص (bottom) بيفضل زي ما هو — إلا لو الشاشة بعتت
    // إجراءات كداتا، ساعتها بنبنيه من المكوّن المشترك مع الحفاظ على الـbottom،
    // وإلا الإجراءات كانت هتضيع على شاشات التابات.
    if (bar.flexibleSpace != null) return bar;
    if (bar.bottom != null && pageActions.isEmpty) return bar;

    final Widget title = bar.title ?? const SizedBox.shrink();
    final String? subtitleForBar = subtitle;
    final bool hasBell =
        bar.actions?.any((Widget a) => a is NotificationsBell) ?? false;
    // جرس افتراضي بس للشاشات البسيطة: شاشة عندها أكشنين أو أكتر مش ناقصة
    // جرس كمان، والأكشنز هتزحم العنوان على 360.
    final bool addBell = !hasBell && (bar.actions?.isEmpty ?? true);

    return AppTopBar(
      title: title,
      subtitle: subtitleForBar,
      leading: leading ?? bar.leading,
      actions: <Widget>[
        ...?bar.actions,
        if (addBell) const NotificationsBell(),
        ...extraActions,
      ],
      bottom: bar.bottom,
      centerTitle: bar.centerTitle ?? false,
      // سطرين (عنوان + فرع/وردية) محتاجين 64، وإلا الفرع بيتداخل مع العنوان.
      toolbarHeight: subtitleForBar == null ? 56 : 64,
      showMenuButton: showMenuButton,
      foregroundColor: bar.foregroundColor,
      pageActions: pageActions,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final String? branch = ctx.currentBranch?.name;
    // سلسلة فاضية معناها «مفيش سطر تحت العنوان» (مش «استخدم الفرع»).
    final String? effectiveSubtitle = subtitle != null
        ? (subtitle!.trim().isEmpty ? null : subtitle)
        : branch;
    // سطرين (عنوان + فرع) محتاجين ارتفاع أكبر من 56، وإلا الفرع بيتداخل
    // مع العنوان. الارتفاع بيزيد بس لما فيه سطر تاني فعلاً.
    final double barHeight = effectiveSubtitle == null
        ? toolbarHeight
        : (toolbarHeight < 64 ? 64 : toolbarHeight);

    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color barBackground =
        lightHeader ? scheme.surface : AppColors.navy;
    final Color barForeground =
        foregroundColor ?? (lightHeader ? scheme.onSurface : AppColors.onBrand);

    // على الشاشات العريضة السايد بار ظاهر، فزرار القايمة مالوش لازمة —
    // بيتشال من الشريط نهائيًا فوق 1024، وعلى الموبايل بيفضل زي ما هو.
    final bool showMenu =
        showMenuButton &&
        MediaQuery.sizeOf(context).width < AppConstants.breakpointTablet;

    return AppBar(
      toolbarHeight: barHeight,
      // الهيدر الفاتح: سطح الصفحة نفسه، بلا ظل، وبخط فاصل رفيع واحد تحته.
      // الكحلي: زي ما هو (خلفية navy وظل خفيف).
      backgroundColor: barBackground,
      surfaceTintColor: barBackground,
      foregroundColor: barForeground,
      elevation: lightHeader ? 0 : 3,
      shadowColor: const Color(0x2E172B66),
      scrolledUnderElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(AppColors.radiusHeader),
        ),
        side: lightHeader
            ? BorderSide(color: scheme.outlineVariant)
            : BorderSide.none,
      ),
      titleSpacing: showMenu || leading != null
          ? 0
          : AppColors.spacePagePadding,
      centerTitle: centerTitle,
      // صفحة فرعية (فيها زرار رجوع) لازم يبقى فيها زرار القايمة كمان.
      // قبل كده `leading ?? menuButton` كان بيخلي الرجوع ياخد مكان القايمة
      // خالص، فالصفحات الفرعية كانت من غير قايمة — عكس صفحة زي طلبات
      // التوريد اللي فيها قايمة. الاتنين مع بعض دلوقتي.
      leadingWidth: leading != null && showMenu
          ? AppColors.sizeActionButton * 2 + 12
          : (leading != null
              ? AppColors.sizeActionButton + 8
              : (showMenu ? AppColors.sizeActionButton + 4 : 0)),
      leading: leading != null && showMenu
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                leading!,
                _DrawerMenuButton(light: lightHeader),
              ],
            )
          : (leading ??
              (showMenu ? _DrawerMenuButton(light: lightHeader) : null)),
      automaticallyImplyLeading: false,
      title: _BarTitle(
        title: title,
        subtitle: effectiveSubtitle,
        light: lightHeader,
      ),
      actions: <Widget>[
        ...actions,
        if (pageActions.isNotEmpty)
          PageActionsMenu(actions: pageActions, onDark: !lightHeader),
        const SizedBox(width: AppColors.spacePagePadding),
      ],
      bottom: bottom,
    );
  }
}

/// السطرين: العنوان + الفرع/الوردية.
class _BarTitle extends ConsumerWidget {
  const _BarTitle({
    required this.title,
    required this.subtitle,
    this.light = false,
  });

  final Widget title;
  final String? subtitle;
  final bool light;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ShiftStatusRefresher(child: _build(context, ref));
  }

  Widget _build(BuildContext context, WidgetRef ref) {
    // «وردية مفتوحة / مقفولة» من الوردية الفعّالة للمستخدم.
    //
    // `valueOrNull` بيرجع null وانت لسه بتحمّل، فالشريط كان بيكتب «وردية
    // مقفولة» أول ثانية ونص على كل شاشة — معلومة غلط بيشوفها المستخدم قبل
    // ما الداتا توصل. الحالة بقت ثلاثية: تحميل / مفتوحة / مقفولة، والتحميل
    // مش بيتقال عليه مقفولة.
    final AsyncValue<Shift?> shiftAsync = ref.watch(activeShiftProvider);
    final String? shiftText = shiftAsync.isLoading
        ? 'جارٍ تحميل الوردية'
        : shiftAsync.hasError
            ? null
            : (shiftAsync.valueOrNull != null
                ? 'وردية مفتوحة'
                : 'وردية مقفولة');
    final List<String> parts = <String>[
      if (subtitle != null && subtitle!.trim().isNotEmpty) subtitle!.trim(),
      if (shiftText != null) shiftText,
    ];
    final String sub = parts.join(' · ');

    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color titleColor = light ? scheme.onSurface : AppColors.onBrand;
    final TextStyle titleStyle = TextStyle(
      fontSize: AppColors.typeHeaderTitle, // 21
      fontWeight: FontWeight.w800,
      color: titleColor,
      height: 1.15,
    );

    final Widget titleWidget = title is Text
        ? Text(
            (title as Text).data ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: titleStyle.copyWith(
              color: (title as Text).style?.color ?? titleColor,
            ),
          )
        : title;

    // الارتفاع ثابت 56 والعمود في النص بالظبط، والـline-height مضبوط عشان
    // نازل الخط العربي (زي «مفتوحة») ما يتقطعش من تحت.
    // الارتفاع كان مثبّت على 56، فأي سطر تاني (الفرع/الوردية) كان بيتداخل
    // مع العنوان. بقى بياخد ارتفاعه من محتواه، والـAppBar هو اللي بيحدد
    // الارتفاع الكلي (64 لو فيه سطر تاني).
    return SizedBox(
      height: subtitle == null ? AppTopBar._barHeight : null,
      // 2px فوق و2px تحت: نزلة الخط العربي بتخلّي الحبر تحت المركز، فالدفعة
      // دي بتخلي الكتلة في نص الشريط بالظبط (11..44 جوه 56).
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.max,
        children: <Widget>[
          DefaultTextStyle.merge(style: titleStyle, child: titleWidget),
          const SizedBox(height: AppSpacing.s3),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppColors.typeHeaderSub, // 12
              fontWeight: FontWeight.w600,
              color: light ? scheme.onSurfaceVariant : AppColors.navySub,
              height: 1.4,
            ),
            ),
          ],
        ),
      ),
    );
  }
}

/// زرار القايمة: نفس مقاس زرار الإجراءات (40×40 · radius 14) — قرار محمد
/// إن الاتنين يبقوا واحد، والمواصفة كانت بتقول 44×44.
class _DrawerMenuButton extends StatelessWidget {
  const _DrawerMenuButton({this.light = false});

  final bool light;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color glyphColor = light ? scheme.onSurface : AppColors.onBrand;

    return Center(
      child: Semantics(
        button: true,
        label: 'القائمة',
        child: InkWell(
          borderRadius: BorderRadius.circular(AppColors.radiusActionButton),
          onTap: () => Scaffold.maybeOf(context)?.openDrawer(),
          child: Container(
            width: AppColors.sizeActionButton,
            height: AppColors.sizeActionButton,
            decoration: BoxDecoration(
              color: light
                  ? scheme.primary.withValues(alpha: 0.08)
                  : AppColors.onBrand.withValues(alpha: 0.13),
              borderRadius:
                  BorderRadius.circular(AppColors.radiusActionButton),
            ),
            child: Center(
              child: NavGlyph(
                shape: navGlyphMenu,
                color: glyphColor,
                size: 22,
                strokeWidth: 1.8,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// أفاتار 30px بحرف الاسم.
///
/// الحرف بيتطبّع (الهمزات والتشكيل بتتشال) عشان «أحمد» ما يطلعش شكل «i» على
/// 12px — بيبقى «ا». لو مفيش اسم، أول حرف من الإيميل؛ ولو مفيش، أيقونة شخص.
