import 'package:material_ui/material_ui.dart';

import '../app/lumen_tokens.dart';

/// A compact, single-selection control with one moving selection surface.
///
/// The moving surface is kept separate from each label so changing the value
/// does not animate the layout of every option at the same time.
class LumenSegmentedControl<T> extends StatelessWidget {
  const LumenSegmentedControl({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.segmentKey,
    this.backgroundColor,
    this.indicatorColor,
    this.foregroundColor,
    this.selectedForegroundColor,
  });

  final List<ButtonSegment<T>> segments;
  final T? value;
  final ValueChanged<T>? onChanged;
  final Key Function(T value)? segmentKey;
  final Color? backgroundColor;
  final Color? indicatorColor;
  final Color? foregroundColor;
  final Color? selectedForegroundColor;

  @override
  Widget build(BuildContext context) {
    assert(segments.isNotEmpty);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final tokens = Theme.of(context).extension<LumenTokens>();
    final scheme = Theme.of(context).colorScheme;
    final background =
        backgroundColor ?? tokens?.glass ?? scheme.surfaceContainerHighest;
    final indicator = indicatorColor ?? scheme.primaryContainer;
    final regularForeground = foregroundColor ?? scheme.onSurfaceVariant;
    final selectedForeground =
        selectedForegroundColor ??
        tokens?.accentText ??
        scheme.onPrimaryContainer;
    final selectedIndex = segments.indexWhere(
      (segment) => segment.value == value,
    );
    final safeIndex = selectedIndex < 0 ? 0 : selectedIndex;
    final active = onChanged != null && segments[safeIndex].enabled;

    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = segments.length;
          final innerWidth = constraints.maxWidth.isFinite
              ? (constraints.maxWidth - 6).clamp(0.0, double.infinity)
              : 0.0;
          final width = innerWidth / count;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: scheme.onSurface.withValues(alpha: .06),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedPositioned(
                    duration: Duration(milliseconds: reduceMotion ? 0 : 190),
                    curve: Curves.easeOutCubic,
                    left: width * safeIndex,
                    top: 0,
                    bottom: 0,
                    width: width,
                    child: AnimatedOpacity(
                      duration: Duration(milliseconds: reduceMotion ? 0 : 140),
                      opacity: selectedIndex < 0 ? 0 : 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: active
                                ? indicator
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: active
                                  ? selectedForeground.withValues(alpha: .55)
                                  : scheme.outline,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: scheme.shadow.withValues(alpha: .08),
                                blurRadius: 7,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      for (final segment in segments)
                        Expanded(
                          child: _LumenSegment<T>(
                            segment: segment,
                            selected: segment.value == value,
                            foreground: regularForeground,
                            selectedForeground: selectedForeground,
                            duration: Duration(
                              milliseconds: reduceMotion ? 0 : 140,
                            ),
                            buttonKey: segmentKey?.call(segment.value),
                            onPressed: onChanged == null || !segment.enabled
                                ? null
                                : () => onChanged!(segment.value),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LumenSegment<T> extends StatelessWidget {
  const _LumenSegment({
    this.buttonKey,
    required this.segment,
    required this.selected,
    required this.foreground,
    required this.selectedForeground,
    required this.duration,
    required this.onPressed,
  });

  final Key? buttonKey;
  final ButtonSegment<T> segment;
  final bool selected;
  final Color foreground;
  final Color selectedForeground;
  final Duration duration;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = segment.label;
    final child = label == null
        ? segment.icon!
        : segment.icon == null
        ? label
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              segment.icon!,
              const SizedBox(width: 7),
              Flexible(
                child: FittedBox(fit: BoxFit.scaleDown, child: label),
              ),
            ],
          );
    final color = onPressed == null
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : selected
        ? selectedForeground
        : foreground;
    final textStyle = Theme.of(context).textTheme.labelLarge!.copyWith(
      color: color,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
    );
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: TextButton(
        key: buttonKey,
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: color,
          overlayColor: selectedForeground,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        child: AnimatedDefaultTextStyle(
          duration: duration,
          curve: Curves.easeOutCubic,
          style: textStyle,
          child: IconTheme.merge(
            data: IconThemeData(color: color, size: 18),
            child: child,
          ),
        ),
      ),
    );
  }
}
