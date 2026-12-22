import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/liquid_glass.dart';

import '../app/lumen_tokens.dart';
import '../l10n/generated/app_localizations.dart';
import 'glass_backdrop.dart';
import 'haptics.dart';

export 'lumen_segmented_control.dart';

export 'haptics.dart' show AppHaptics, AppHapticsScope;

/// Legacy wrapper retained for callers outside the app shell.
///
/// Content cards no longer inherit glass opacity; use [LumenGlass] for
/// floating controls.
class GlassSurfaceScope extends InheritedWidget {
  const GlassSurfaceScope({
    super.key,
    required this.opacity,
    required super.child,
  });

  final double opacity;

  @override
  bool updateShouldNotify(GlassSurfaceScope oldWidget) =>
      oldWidget.opacity != opacity;
}

extension LumenContext on BuildContext {
  AppHaptics get haptics => AppHapticsScope.of(this);
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      lookupAppLocalizations(
        Localizations.maybeLocaleOf(this) ?? const Locale('en'),
      );
  bool get chinese => Localizations.maybeLocaleOf(this)?.languageCode == 'zh';
  String t(String zh, String en) => chinese ? zh : en;
  Color get fg => Theme.of(this).colorScheme.onSurface;
  Color get muted => Theme.of(this).colorScheme.onSurfaceVariant;
  Color get accent => Theme.of(this).colorScheme.primary;
  Color get rest => Theme.of(this).colorScheme.secondary;
  Color get danger => Theme.of(this).colorScheme.error;
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.borderRadius = 22,
    this.opacity,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final double borderRadius;

  /// Retained for older previews; content cards stay opaque by design.
  final double? opacity;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tokens = context.lumen;
    final radius = BorderRadius.circular(borderRadius);
    final surfaceOpacity = (opacity ?? 1).clamp(.2, 1.0);
    final preview = opacity != null;
    final surface = preview
        ? colors.surface.withValues(alpha: surfaceOpacity)
        : tokens.surface;
    final backdrop = preview ? GlassBackdrop.surface(context) : null;
    final card = Material(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: tokens.shadow,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: tokens.line),
      ),
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: () {
                context.haptics.selectionClick();
                onTap!();
              },
              borderRadius: radius,
              child: Padding(padding: padding, child: child),
            ),
    );
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: preview
          ? ClipRRect(
              borderRadius: radius,
              child: Stack(
                children: [
                  if (backdrop != null) Positioned.fill(child: backdrop),
                  card,
                ],
              ),
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: tokens.shadow,
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: card,
            ),
    );
  }
}

class LumenGlass extends StatelessWidget {
  const LumenGlass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(5),
    this.opacity,
    this.borderRadius = 28,
    this.circular = false,
    this.sheet = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? opacity;
  final double borderRadius;
  final bool circular;
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lumen;
    final colors = Theme.of(context).colorScheme;
    final strength = (opacity ?? LiquidGlassScope.strengthOf(context)).clamp(
      .2,
      1.0,
    );
    final corners = sheet
        ? BorderRadius.vertical(top: Radius.circular(borderRadius))
        : BorderRadius.circular(circular ? 1000 : borderRadius);
    final shadows = [
      if (!sheet)
        BoxShadow(
          color: tokens.shadow,
          blurRadius: 16,
          offset: const Offset(0, 5),
        ),
    ];
    final style = LiquidGlassStyle.regular(colors)
        .scale(strength)
        .copyWith(
          tint: tokens.surface.withValues(
            alpha: sheet ? .78 + .10 * strength : .38 + .24 * strength,
          ),
          blur: (sheet ? 14 : 9) * strength,
          refraction: (sheet ? 16 : 42) * strength,
          dispersion: .35 * strength,
        );
    // Keep controls and form state mounted when the user changes glass quality.
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: LiquidGlassScope.of(context)
                ? LiquidGlass(
                    style: style,
                    borderRadius: corners,
                    shadows: shadows,
                  )
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: corners,
                      border: Border.all(color: tokens.line),
                      boxShadow: shadows,
                    ),
                  ),
          ),
        ),
        Material(
          type: MaterialType.transparency,
          child: Padding(padding: padding, child: child),
        ),
      ],
    );
  }
}

Future<T?> showGlassSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    elevation: 0,
    sheetAnimationStyle: reduceMotion
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 290),
            reverseDuration: Duration(milliseconds: 220),
          ),
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (context) => GlassBackdrop.exclude(
      child: LumenGlass(
        sheet: true,
        padding: EdgeInsets.zero,
        child: SafeArea(
          top: false,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 36),
                child: Builder(builder: builder),
              ),
              Semantics(
                button: true,
                label: MaterialLocalizations.of(context)
                    .modalBarrierDismissLabel,
                onTap: () => Navigator.pop(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Container(
                    height: 4,
                    width: 36,
                    decoration: BoxDecoration(
                      color: context.fg.withValues(alpha: .26),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
