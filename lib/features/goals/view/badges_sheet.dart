import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui.dart';
import '../../../data/providers.dart';
import '../providers/goal_progress.dart';
import '../widgets/goal_summary_card.dart';

String badgeName(BuildContext context, String id) {
  switch (id) {
    case 'first-focus':
      return context.l10n.copyfdd29e41eb;
    case 'daily-goal':
      return context.l10n.copy9a94715afb;
    case 'deep-hour':
      return context.l10n.copyef2e785735;
    case 'ten-pomodoros':
      return context.l10n.copy55089fb534;
    case 'seven-days':
      return context.l10n.copy0b5e2c8f28;
    case 'hundred-pomodoros':
      return context.l10n.copy143271fd8e;
    case 'early-bird':
      return context.l10n.copy8edca1229c;
    case 'night-owl':
      return context.l10n.copy9ddcb5c6d8;
    default:
      return id;
  }
}

String badgeDescription(BuildContext context, String id) {
  switch (id) {
    case 'first-focus':
      return context.l10n.copy69b8e1cbc0;
    case 'daily-goal':
      return context.l10n.copy7f4001d282;
    case 'deep-hour':
      return context.l10n.copy4b6c3f88e6;
    case 'ten-pomodoros':
      return context.l10n.copyd5a6787da8;
    case 'seven-days':
      return context.l10n.copy245cbd4c08;
    case 'hundred-pomodoros':
      return context.l10n.copy3506eae67e;
    case 'early-bird':
      return context.l10n.copy8f39972987;
    case 'night-owl':
      return context.l10n.copyec74e9dc79;
    default:
      return '';
  }
}

IconData badgeIcon(String id) {
  switch (id) {
    case 'first-focus':
      return Icons.wb_twilight_rounded;
    case 'daily-goal':
      return Icons.track_changes_rounded;
    case 'deep-hour':
      return Icons.water_drop_outlined;
    case 'ten-pomodoros':
      return Icons.spa_outlined;
    case 'seven-days':
      return Icons.local_fire_department_rounded;
    case 'hundred-pomodoros':
      return Icons.landscape_outlined;
    case 'early-bird':
      return Icons.wb_sunny_outlined;
    case 'night-owl':
      return Icons.nightlight_round;
    default:
      return Icons.workspace_premium_rounded;
  }
}

class BadgeMedallion extends StatelessWidget {
  const BadgeMedallion({
    super.key,
    required this.id,
    required this.earned,
    this.size = 72,
  });
  final String id;
  final bool earned;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = earned
        ? const Color(0xFFD8BB83)
        : context.muted.withValues(alpha: .4);
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: .25)),
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: earned
              ? const Color(0xFFD8BB83).withValues(alpha: .09)
              : context.fg.withValues(alpha: .025),
          border: Border.all(color: color.withValues(alpha: .5), width: 1.2),
        ),
        child: Icon(badgeIcon(id), color: color, size: size * .4),
      ),
    );
  }
}

Future<void> showBadgesSheet(BuildContext context) =>
    showGlassSheet<void>(context, builder: (_) => const BadgesSheet());

class BadgesSheet extends ConsumerWidget {
  const BadgesSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earned = ref.watch(earnedBadgesProvider);
    final dates =
        ref.watch(preferencesProvider).getStringList('goal_badge_dates') ??
        <String>[];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.copy886ecc6942,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 7),
                      Text(
                        context.l10n.message90d63288((earned.length).toString(), (badgeIds.length).toString()),
                        style: TextStyle(color: context.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.copyfbd8cee012,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 30),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                mainAxisExtent: 205,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: badgeIds.length,
              itemBuilder: (context, index) {
                final id = badgeIds[index];
                final unlocked = earned.contains(id);
                return GlassCard(
                  padding: const EdgeInsets.all(12),
                  onTap: () => showGlassSheet<void>(
                    context,
                    builder: (sheetContext) {
                      final storedDate = dates
                          .where((value) => value.startsWith('$id|'))
                          .firstOrNull;
                      final date = storedDate == null
                          ? null
                          : DateTime.tryParse(
                              storedDate.substring(id.length + 1),
                            );
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(28, 12, 28, 30),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            BadgeMedallion(id: id, earned: unlocked, size: 112),
                            const SizedBox(height: 22),
                            Text(
                              badgeName(context, id),
                              style: Theme.of(context).textTheme.headlineSmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              badgeDescription(context, id),
                              style: TextStyle(
                                color: context.muted,
                                height: 1.6,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              unlocked
                                  ? date == null
                                        ? context.l10n.copybea64a3bcb
                                        : context.l10n.message4a4809f3((date.year).toString(), (date.month).toString(), (date.day).toString())
                                  : context.l10n.copy04dd60ae0a,
                              style: TextStyle(
                                color: unlocked
                                    ? const Color(0xFFD8BB83)
                                    : context.muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: () => Navigator.pop(sheetContext),
                                child: Text(context.l10n.copy008f981397),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BadgeMedallion(id: id, earned: unlocked),
                      const SizedBox(height: 14),
                      Text(
                        badgeName(context, id),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 13,
                          color: unlocked ? context.fg : context.muted,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        unlocked
                            ? context.l10n.copybea64a3bcb
                            : context.l10n.copy612859beb2,
                        style: TextStyle(
                          fontSize: 10,
                          color: unlocked
                              ? const Color(0xFFD8BB83)
                              : context.muted.withValues(alpha: .7),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
