import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/liquid_glass.dart';

import '../app/lumen_tokens.dart';
import '../l10n/generated/app_localizations.dart';
import 'glass_backdrop.dart';
import 'haptics.dart';
import 'lumen_layout.dart';

export 'lumen_layout.dart';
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
  Color get accentText => lumen.accentText;
  Color get rest => Theme.of(this).colorScheme.secondary;
  Color get restText => lumen.restText;
  Color get danger => Theme.of(this).colorScheme.error;
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(LumenLayout.cardPadding),
    this.margin,
    this.onTap,
    this.selected = false,
    this.borderRadius = LumenLayout.cardRadius,
    this.opacity,
    this.clipBehavior = Clip.none,
  }) : _compact = false;

  /// A flat surface for repeated list items and compact controls.
  const GlassCard.compact({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(LumenLayout.cardPadding),
    this.margin,
    this.onTap,
    this.selected = false,
  }) : _compact = true,
       borderRadius = LumenLayout.compactRadius,
       clipBehavior = Clip.antiAlias,
       opacity = null;

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final bool selected;
  final double borderRadius;
  final Clip clipBehavior;
  final bool _compact;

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
      color: selected ? tokens.accentSoft : surface,
      clipBehavior: clipBehavior,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: tokens.shadow,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: selected ? tokens.accentText : tokens.line),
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
    if (_compact) {
      return Padding(padding: margin ?? EdgeInsets.zero, child: card);
    }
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
          // Keep labels legible even at minimum strength over a photo.
          tint: tokens.glass.withValues(
            alpha: tokens.glass.a + (sheet ? .08 : .03) * strength,
          ),
          blur: sheet ? 8 + 6 * strength : 9 * strength,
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

class LumenSheetHeader extends StatelessWidget {
  const LumenSheetHeader({
    super.key,
    required this.title,
    this.trailing,
    this.busy = false,
  });

  final String title;
  final Widget? trailing;
  final bool busy;

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !busy,
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(color: context.fg, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        ?trailing,
        IconButton(
          tooltip: context.l10n.copyfbd8cee012,
          onPressed: busy ? null : () => Navigator.maybePop(context),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );
}

class LumenSaveButton extends StatelessWidget {
  const LumenSaveButton({
    super.key,
    required this.label,
    required this.saving,
    required this.onPressed,
  });

  final String label;
  final bool saving;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: saving ? null : onPressed,
    child: saving
        ? Semantics(
            liveRegion: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.muted,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(context.t('正在保存…', 'Saving…'))),
              ],
            ),
          )
        : Text(label, textAlign: TextAlign.center),
  );
}

/// Shared by editors that commit a draft before closing their own sheet.
mixin LumenSaveState<T extends StatefulWidget> on State<T> {
  bool _saving = false;
  String? _saveError;

  bool get saving => _saving;
  String? get saveError => _saveError;

  void clearSaveError() {
    if (_saveError != null) setState(() => _saveError = null);
  }

  Future<void> saveAndClose(
    Future<void> Function() save, {
    required String errorMessage,
  }) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await save();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = errorMessage;
      });
      return;
    }
    if (!mounted) return;
    context.haptics.mediumImpact();
    if (!closeLumenSheet(context)) setState(() => _saving = false);
  }
}

/// Async actions must only dismiss their own sheet, even if a timer finished
/// and presented a second modal while the write was pending.
bool closeLumenSheet(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route is! PopupRoute || !route.isActive) return false;
  if (route.isCurrent) {
    route.navigator!.pop();
  } else {
    route.navigator!.removeRoute(route);
  }
  return true;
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
    builder: (context) => _SheetDragGuard(
      child: GlassBackdrop.exclude(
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
                  onTap: () => Navigator.maybePop(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Container(
                      height: 4,
                      width: 36,
                      decoration: BoxDecoration(
                        color: context.muted,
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
    ),
  );
}

/// Material's drag-to-dismiss calls pop directly, bypassing PopScope. Claim
/// only blocked drags, leaving scroll views and normal sheet gestures native.
class _SheetDragGuard extends StatelessWidget {
  const _SheetDragGuard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context)!;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      gestures: {
        VerticalDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<VerticalDragGestureRecognizer>(
              () => VerticalDragGestureRecognizer(
                allowedButtonsFilter: (_) =>
                    route.popDisposition == RoutePopDisposition.doNotPop,
              ),
              (recognizer) => recognizer.onUpdate = (_) {},
            ),
      },
      child: child,
    );
  }
}
