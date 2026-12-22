// lib/features/auth/presentation/widgets/auth_scaffold.dart

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';

import '../../../../shared/layouts/app_shell.dart';

/// The shared frame for the two account screens (sign in / sign up).
///
/// Both screens used to draw their own background, card and header, so they
/// drifted apart: one had a circular logo and a card that ended with a link,
/// the other a square icon tile and different spacing. This widget owns the
/// frame once, so the pair stays consistent and a change lands on both.
///
/// Wide screens get a two-pane layout: the form on the reading side (right in
/// RTL) and the brand panel on the other. Narrow screens keep a single column
/// with a compact brand header above the card, so a phone never has to scroll
/// past decoration to reach the fields.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.child});

  /// The card contents for the current screen.
  final Widget child;

  /// Below this width the brand panel is dropped and the header is compact.
  static const double wideBreakpoint = 900;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return AppShell(
      backgroundColor: AppColors.transparent,
      applyHorizontalPadding: false,
      constrainContentWidth: false,
      // AppShell centres its body with loose constraints, so the frame has to
      // claim the full viewport itself; otherwise a short page floats in the
      // middle of the scaffold and the background shows through.
      body: SizedBox.expand(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                scheme.primaryContainer.withValues(alpha: 0.18),
                scheme.surface,
              ],
            ),
          ),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool wide = constraints.maxWidth >= wideBreakpoint;

              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(flex: 5, child: _FormPane(child: child)),
                    const Expanded(flex: 4, child: AuthBrandPanel()),
                  ],
                );
              }

              return SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 56,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const AuthBrandHeader(),
                          const SizedBox(height: 22),
                          child,
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Centres the card inside the form pane and keeps it scrollable, so the
/// keyboard on a phone never covers the submit button.
class _FormPane extends StatelessWidget {
  const _FormPane({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
          child: ConstrainedBox(
            // Fill the pane so the card sits in the middle of a tall window
            // but still scrolls when the content is taller than the viewport.
            constraints: BoxConstraints(
              minHeight: constraints.maxHeight - 64,
              maxWidth: 440,
            ),
            child: Center(child: child),
          ),
        );
      },
    );
  }
}

/// The card that holds a screen's fields. One radius, one border, one shadow
/// for both screens.
class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}

/// Screen title and one-line explanation, identical on both screens.
class AuthScreenHeader extends StatelessWidget {
  const AuthScreenHeader({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: AppSpacing.s6),
        Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

/// The link at the bottom of each card that switches to the other screen.
class AuthFooterLink extends StatelessWidget {
  const AuthFooterLink({
    super.key,
    required this.question,
    required this.actionLabel,
    required this.onPressed,
  });

  final String question;
  final String actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 22),
        Divider(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        const SizedBox(height: AppSpacing.s6),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: <Widget>[
            Text(
              question,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                actionLabel,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Compact brand block for narrow screens: logo, name, one line.
class AuthBrandHeader extends StatelessWidget {
  const AuthBrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      children: <Widget>[
        const AuthLogo(size: 112),
        const SizedBox(height: AppSpacing.s12),
        Text(
          'حسابي',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: scheme.primary,
          ),
        ),
        const SizedBox(height: AppSpacing.s4),
        Text(
          'إدارة نقاط البيع والمخزون والحسابات',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The product mark in a rounded tile. Same tile on both screens.
class AuthLogo extends StatefulWidget {
  const AuthLogo({super.key, required this.size, this.onBrandPanel = false});

  final double size;

  /// On the coloured brand panel the tile is translucent white instead of
  /// a raised surface.
  final bool onBrandPanel;

  @override
  State<AuthLogo> createState() => _AuthLogoState();
}

class _AuthLogoState extends State<AuthLogo> {
  /// العلامة بتتحمّل قبل أول فريم عشان التايل ما يبانش فاضي على نت ضعيف.
  static bool _precached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      precacheImage(const AssetImage('assets/images/mark.webp'), context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double size = widget.size;
    final bool onBrandPanel = widget.onBrandPanel;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: onBrandPanel ? AppColors.onBrand : scheme.surface,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: onBrandPanel
              ? AppColors.onBrand.withValues(alpha: 0.6)
              : scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      padding: EdgeInsets.all(size * 0.16),
      child: Image.asset(
        'assets/images/mark.webp',
        fit: BoxFit.contain,
      ),
    );
  }
}

/// Wide-screen brand panel: the product promise next to the form.
class AuthBrandPanel extends StatelessWidget {
  const AuthBrandPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return DecoratedBox(
      // من التوكنز: كان جراديانت تركواز متثبت في الكود، فالبانل فضل أخضر
      // بعد ما الباليت بقى أزرق ملكي.
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: <Color>[
            AppColors.brandGradientStart,
            AppColors.brandGradientEnd,
          ],
        ),
      ),
      child: Stack(
        children: <Widget>[
          Positioned(
            top: -60,
            left: -40,
            child: _Glow(size: 240, opacity: 0.08),
          ),
          Positioned(
            bottom: -80,
            right: -50,
            child: _Glow(size: 300, opacity: 0.06),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    AuthLogo(size: 64, onBrandPanel: true),
                    SizedBox(width: AppSpacing.s14),
                    Text(
                      'حسابي',
                      style: TextStyle(
                        color: AppColors.onBrand,
                        fontSize: AppFontSize.f26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 36),
                Text(
                  'كل حساباتك في مكان واحد',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: AppColors.onBrand,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
                Text(
                  'من أول فاتورة لآخر جرد: بيع، مخزون، مناديب، وتقارير أرباح.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.onBrand.withValues(alpha: 0.78),
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 34),
                const _Feature(
                  icon: Icons.point_of_sale_outlined,
                  text: 'بيع سريع يعمل حتى بدون إنترنت',
                ),
                const _Feature(
                  icon: Icons.inventory_2_outlined,
                  text: 'مخزون بتكلفة حقيقية لكل فرع',
                ),
                const _Feature(
                  icon: Icons.insights_outlined,
                  text: 'تقارير مبيعات وأرباح لحظية',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.onBrand.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: AppColors.onBrand),
          ),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: AppColors.onBrand.withValues(alpha: 0.92),
                fontSize: AppFontSize.f14_5,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.onBrand.withValues(alpha: opacity),
      ),
    );
  }
}

/// Shared error banner used by both screens.
class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                style: TextStyle(
                  color: scheme.onErrorContainer,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
