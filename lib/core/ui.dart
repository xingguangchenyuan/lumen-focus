import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../l10n/generated/app_localizations.dart';

extension LumenContext on BuildContext {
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
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.borderRadius = 24,
    this.blur = 14,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final double borderRadius, blur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(borderRadius);
    final surface = colors.surface.withValues(alpha: isDark ? .65 : .80);
    final outline = colors.onSurface.withValues(alpha: isDark ? .15 : .13);
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter.grouped(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Material(
            color: surface,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(color: outline),
            ),
            child: onTap == null
                ? Padding(padding: padding, child: child)
                : InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onTap!();
                    },
                    borderRadius: radius,
                    child: Padding(padding: padding, child: child),
                  ),
          ),
        ),
      ),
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
    showDragHandle: true,
    sheetAnimationStyle: reduceMotion
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 290),
            reverseDuration: Duration(milliseconds: 220),
          ),
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (context) => BackdropGroup(
      child: SafeArea(top: false, child: Builder(builder: builder)),
    ),
  );
}
