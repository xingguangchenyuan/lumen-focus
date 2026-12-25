import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

abstract final class LumenLayout {
  static const double sectionGap = 20;
  static const double headerGap = 16;
  static const double cardGap = 12;
  static const double rowGap = 8;
  static const double titleGap = 8;
  static const double subtitleGap = 4;
  static const double cardPadding = 16;
  static const double cardRadius = 22;
  static const double compactRadius = 18;

  /// Insets inside the safe area of a main page, including the wide-screen cap.
  static EdgeInsets pagePadding(BuildContext context) {
    final width =
        MediaQuery.sizeOf(context).width -
        MediaQuery.paddingOf(context).horizontal;
    final gutter = switch (width) {
      < 360 => 16.0,
      < 600 => 20.0,
      _ => math.max(24.0, (width - 1000) / 2),
    };
    return EdgeInsets.fromLTRB(gutter, width < 600 ? 16 : 24, gutter, 32);
  }

  static TextStyle sectionTitle(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium!
          .copyWith(fontWeight: FontWeight.w600);
}

class LumenPageHeader extends StatelessWidget {
  const LumenPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions,
  });

  final String title;
  final String subtitle;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: FittedBox(
                  alignment: AlignmentDirectional.centerStart,
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    maxLines: 1,
                    softWrap: false,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
              ),
              if (actions != null) ...[
                const SizedBox(width: LumenLayout.titleGap),
                actions!,
              ],
            ],
          ),
        ),
        const SizedBox(height: LumenLayout.subtitleGap),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: LumenLayout.headerGap),
      ],
    );
  }
}
