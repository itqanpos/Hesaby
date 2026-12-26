// lib/features/pos/presentation/pages/pos_page.dart

import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_feedback.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/responsive/responsive_helper.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../cash/domain/entities/cash_entities.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../cash/presentation/widgets/auto_shift_notice.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../companies/presentation/widgets/subscription_guard.dart';
import '../../domain/entities/pos_cart.dart';
import '../dialogs/pos_payment_dialog.dart';
import '../state/pos_focus_providers.dart';
import '../state/pos_input_issues.dart';
import '../state/pos_providers.dart';
import '../widgets/pos_customer_bar.dart';
import '../widgets/pos_header.dart';
import '../widgets/pos_keyboard_dismiss.dart';
import '../widgets/pos_stock_refresh_on_show.dart';
import 'pos_desktop_layout.dart';
import 'pos_mobile_layout.dart';
import 'pos_tablet_layout.dart';

/// بيوري تنبيه «وردية من يوم سابق» مرة واحدة أول ما نقطة البيع تتفتح،
/// وبعدها يختفي لوحده. مفيش شريط ثابت واخد مساحة من الشاشة.
class _ShiftToastOnOpen extends ConsumerStatefulWidget {
  const _ShiftToastOnOpen({required this.child});

  final Widget child;

  @override
  ConsumerState<_ShiftToastOnOpen> createState() => _ShiftToastOnOpenState();
}

class _ShiftToastOnOpenState extends ConsumerState<_ShiftToastOnOpen> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShow());
  }

  Future<void> _maybeShow() async {
    if (_shown || !mounted) return;
    if (ref.read(requireShiftCloseProvider)) return;
    Shift? shift = ref.read(activeShiftProvider).valueOrNull;
    shift ??= await ref.read(activeShiftProvider.future);
    if (!mounted || shift == null) return;
    if (!shift.isFromPreviousDay(DateTime.now())) return;
    _shown = true;
    showShiftPreviousDayToast(
      ScaffoldMessenger.of(context),
      context,
      shift,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// POS main page — responsive shell + keyboard shortcuts.
///
/// Keyboard shortcuts (desktop / web):
/// * **F2**  — focus the search field.
/// * **F9**  — open the payment dialog (no-op on an empty cart).
/// * **F3**  — pick the customer for the cart.
/// * **F4**  — jump to the quantity box of the first cart line.
/// * **F5**  — jump to the discount box.
/// * **F6**  — jump to the price box of the first cart line.
/// * **Esc** — clear the search query.
class PosPage extends ConsumerWidget {
  const PosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // على الديسكتوب الشاشة بتاخد العرض كله: الكروت والجدول بيكسبوا أعمدة
    // على الشاشات العريضة بدل ما يقعدوا في نص الشاشة.
    final bool isDesktop = MediaQuery.sizeOf(context).width >= 1024;

    // شارة الكمية بتتجدّد كل مرة الشاشة تظهر (رجوع من شاشة تانية أو من
    // الخلفية) — الشراء ممكن يكون اتعمل من جهاز تاني.
    return PosStockRefreshOnShow(
      child: AppShell(
      resizeToAvoidBottomInset: false,
      constrainContentWidth: !isDesktop,
      appBar: const PosHeader(),
      body: PosKeyboardDismissOnTap(
        child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.f2): () =>
              _focusSearch(ref),
          const SingleActivator(LogicalKeyboardKey.f9): () =>
              _handlePay(context, ref),
          const SingleActivator(LogicalKeyboardKey.f3): () =>
              showPosCustomerPicker(context, ref),
          const SingleActivator(LogicalKeyboardKey.f4): () =>
              _focusLineField(ref, quantity: true),
          const SingleActivator(LogicalKeyboardKey.f5): () =>
              ref.read(posDiscountFocusProvider).requestFocus(),
          const SingleActivator(LogicalKeyboardKey.f6): () =>
              _focusLineField(ref, quantity: false),
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              _clearSearch(ref),
        },
        child: Focus(
          autofocus: true,
          // تنبيه الوردية القديمة بقى toast بيظهر ويختفي (قرار محمد)،
          // والزرار الدائم بقى شيب صغير جوه شريط الوردية نفسه.
          child: AutoShiftNotice(
            child: _ShiftToastOnOpen(
            child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double width = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : ResponsiveHelper.contentMaxWidth;
              final DeviceType deviceType =
                  ResponsiveHelper.deviceTypeOf(width);

              return switch (deviceType) {
                DeviceType.mobile => const PosMobileLayout(),
                DeviceType.tablet => const PosTabletLayout(),
                DeviceType.desktop ||
                DeviceType.wideDesktop =>
                  const PosDesktopLayout(),
              };
            },
            ),
          ),
          ),
        ),
      ),
      ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Shortcut handlers
  // ---------------------------------------------------------------------------

  void _focusSearch(WidgetRef ref) {
    ref.read(posSearchFocusNodeProvider).requestFocus();
  }

  void _clearSearch(WidgetRef ref) {
    ref.read(posSearchProvider.notifier).clear();
  }

  /// F4/F6: put the caret in the quantity or the price box of the first cart
  /// line. The tile listens for its own key and takes the focus.
  void _focusLineField(WidgetRef ref, {required bool quantity}) {
    final PosCart cart = ref.read(posCartProvider);
    if (cart.isEmpty) return;
    final String key = cart.lines.first.key;
    if (quantity) {
      ref.read(posQuantityFocusProvider.notifier).state = key;
    } else {
      ref.read(posPriceFocusProvider.notifier).state = key;
    }
  }

  /// Opens the payment dialog when the cart is non-empty and the current
  /// account is allowed to write.
  Future<void> _handlePay(BuildContext context, WidgetRef ref) async {
    final PosCart cart = ref.read(posCartProvider);
    if (cart.isEmpty) {
      return;
    }

    // A price or quantity box that holds something the cart could not read must
    // stop the payment here. Tapping Pay without pressing done has to run the
    // same check, so the gate unfocuses first and then reads the line issues.
    // The messenger and the colour are taken before the await, so nothing
    // touches the context afterwards.
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String? blocked = await PosPaymentGate.blockedReason(
      unfocus: () => FocusScope.of(context).unfocus(),
      readIssues: () => ref.read(posLineInputIssuesProvider),
    );
    if (blocked != null) {
      showAppMessageWith(
        messenger,
        scheme,
        blocked,
        kind: AppMessageKind.error,
      );
      return;
    }

    if (!context.mounted) return;
    final bool allowed = await SubscriptionGuard.ensureCanWrite(
      context: context,
      ref: ref,
    );
    if (!allowed || !context.mounted) return;

    await showPosPaymentDialog(context: context);
  }
}
