// lib/shared/layouts/app_top_bar.dart

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import 'page_action.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/cash/presentation/providers/cash_providers.dart';
import '../../features/companies/presentation/providers/company_context_provider.dart';
import '../../features/companies/presentation/providers/company_context_state.dart';
import '../../features/companies/presentation/providers/members_providers.dart';
import '../../features/notifications/presentation/widgets/notifications_bell.dart';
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
  static const Color _ink = AppColors.ink;
  static const Color _muted = AppColors.meta;
  static const Color _line = AppColors.line;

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
      toolbarHeight: 56,
      showMenuButton: showMenuButton,
      foregroundColor: bar.foregroundColor,
      pageActions: pageActions,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final String? branch = ctx.currentBranch?.name;

    return AppBar(
      toolbarHeight: toolbarHeight,
      // نظام التصميم v2: هيدر كحلي مدوّر من تحت، بظله، بدون خط سفلي.
      backgroundColor: AppColors.navy,
      surfaceTintColor: AppColors.navy,
      foregroundColor: foregroundColor ?? Colors.white,
      elevation: 3,
      shadowColor: const Color(0x2E172B66),
      scrolledUnderElevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(AppColors.radiusHeader),
        ),
      ),
      titleSpacing: showMenuButton || leading != null
          ? 0
          : AppColors.spacePagePadding,
      centerTitle: centerTitle,
      leadingWidth: leading != null
          ? AppColors.sizeNavButton + 8
          : (showMenuButton ? AppColors.sizeNavButton + 4 : 0),
      leading: leading ?? (showMenuButton ? const _DrawerMenuButton() : null),
      automaticallyImplyLeading: false,
      title: _BarTitle(
        title: title,
        subtitle: subtitle ?? branch,
      ),
      actions: <Widget>[
        ...actions,
        if (pageActions.isNotEmpty) PageActionsMenu(actions: pageActions),
        const _BarAvatar(),
        const SizedBox(width: AppColors.spacePagePadding),
      ],
      bottom: bottom,
    );
  }
}

/// السطرين: العنوان + الفرع/الوردية.
class _BarTitle extends ConsumerWidget {
  const _BarTitle({required this.title, required this.subtitle});

  final Widget title;
  final String? subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // «وردية مفتوحة / مقفولة» من الوردية الفعّالة للمستخدم.
    final bool shiftOpen = ref.watch(activeShiftProvider).valueOrNull != null;
    final List<String> parts = <String>[
      if (subtitle != null && subtitle!.trim().isNotEmpty) subtitle!.trim(),
      shiftOpen ? 'وردية مفتوحة' : 'وردية مقفولة',
    ];
    final String sub = parts.join(' · ');

    final TextStyle titleStyle = const TextStyle(
      fontSize: AppColors.typeHeaderTitle, // 21
      fontWeight: FontWeight.w800,
      color: Colors.white,
      height: 1.15,
    );

    final Widget titleWidget = title is Text
        ? Text(
            (title as Text).data ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: titleStyle.copyWith(
              color: (title as Text).style?.color ?? Colors.white,
            ),
          )
        : title;

    // الارتفاع ثابت 56 والعمود في النص بالظبط، والـline-height مضبوط عشان
    // نازل الخط العربي (زي «مفتوحة») ما يتقطعش من تحت.
    return SizedBox(
      height: AppTopBar._barHeight,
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
          const SizedBox(height: 3),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: AppColors.typeHeaderSub, // 12
              fontWeight: FontWeight.w600,
              color: AppColors.navySub,
              height: 1.4,
            ),
            ),
          ],
        ),
      ),
    );
  }
}

/// زرار القايمة: 34×34، radius 10، أيقونة 20 بخط 1.8.
class _DrawerMenuButton extends StatelessWidget {
  const _DrawerMenuButton();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        button: true,
        label: 'القائمة',
        child: InkWell(
          borderRadius: BorderRadius.circular(AppColors.radiusActionButton),
          onTap: () => Scaffold.maybeOf(context)?.openDrawer(),
          child: Container(
            width: AppColors.sizeNavButton,
            height: AppColors.sizeNavButton,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.13),
              borderRadius:
                  BorderRadius.circular(AppColors.radiusActionButton),
            ),
            child: const Center(
              child: NavGlyph(
                shape: navGlyphMenu,
                color: Colors.white,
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
class _BarAvatar extends ConsumerWidget {
  const _BarAvatar();

  static const List<String> _diacritics = <String>[
    '\u064B', '\u064C', '\u064D', '\u064E', '\u064F', '\u0650', '\u0651',
    '\u0652', '\u0653', '\u0654', '\u0655', '\u0670', '\u0640',
  ];

  /// أول حرف مقروء من [source]: بيشيل التشكيل والتطويل، وبيوحّد الألف والياء.
  static String? initialOf(String source) {
    String cleaned = source.trim();
    for (final String mark in _diacritics) {
      cleaned = cleaned.replaceAll(mark, '');
    }
    cleaned = cleaned
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه');
    if (cleaned.isEmpty) return null;
    return cleaned.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? name = ref.watch(currentMemberProvider).valueOrNull?.displayName;
    final String? email = ref.watch(authProvider).session?.email;

    final String? initial =
        initialOf(name ?? '') ?? initialOf(email ?? '') ?? initialOf(email ?? '');

    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4),
      child: Center(
        child: Container(
          width: AppColors.sizeAvatar,
          height: AppColors.sizeAvatar,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: initial == null
                ? const Icon(Icons.person_outline, size: 19, color: Colors.white)
                : Text(
                    initial,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.0,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
