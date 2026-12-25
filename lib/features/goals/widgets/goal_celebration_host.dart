import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../stats/providers/stats_calculations.dart';
import '../../settings/providers/backup_service.dart';
import '../providers/goal_progress.dart';
import '../view/badges_sheet.dart';
import 'goal_summary_card.dart';

/// Place once around the app's routed shell, below MaterialApp/ProviderScope.
/// Awards persist locally. Reopening tabs cannot replay today's celebration.
class GoalCelebrationHost extends ConsumerStatefulWidget {
  const GoalCelebrationHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<GoalCelebrationHost> createState() =>
      _GoalCelebrationHostState();
}

class _GoalCelebrationHostState extends ConsumerState<GoalCelebrationHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation;
  bool _scheduled = false;
  bool _checking = false;
  bool _checkAgain = false;
  bool _celebrating = false;
  int _minutes = 0;
  String _badge = 'daily-goal';

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _scheduleCheck();
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  void _scheduleCheck() {
    if (_scheduled || !mounted) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _check();
    });
  }

  Future<void> _check() async {
    if (!mounted || ref.read(backupMutationInProgressProvider)) return;
    if (_checking) {
      _checkAgain = true;
      return;
    }
    _checking = true;
    try {
      await ref.read(backupServiceProvider).withStableData(() async {
        if (!mounted || ref.read(backupMutationInProgressProvider)) return;
        final latest = await ref.read(repositoryProvider).readGoalState();
        if (!mounted || ref.read(backupMutationInProgressProvider)) return;
        final now = DateTime.now();
        final statistics = FocusStatistics(latest.sessions);
        final goals = latest.goals;
        final preferences = ref.read(preferencesProvider);
        final oldBadges =
            preferences.getStringList('goal_badges') ?? <String>[];
        final eligible = eligibleBadges(statistics, goals, now);
        final newBadges = eligible.difference(oldBadges.toSet());
        if (newBadges.isNotEmpty) {
          final saved = await preferences.setStringList(
            'goal_badges',
            {...oldBadges, ...eligible}.toList(),
          );
          if (saved) {
            final dates =
                preferences.getStringList('goal_badge_dates') ?? <String>[];
            await preferences.setStringList('goal_badge_dates', [
              ...dates,
              ...newBadges.map((id) => '$id|${now.toIso8601String()}'),
            ]);
            if (mounted) ref.invalidate(earnedBadgesProvider);
          }
        }
        final daily = goalProgress(goals, statistics, now)
            .where(
              (progress) =>
                  progress.goal.kind == GoalKind.dailyPomodoros ||
                  progress.goal.kind == GoalKind.dailyMinutes,
            )
            .toList();
        final key = 'goal_celebrated_${dateKey(now)}';
        if (daily.isNotEmpty &&
            daily.every((progress) => progress.achieved) &&
            preferences.getBool(key) != true) {
          // Persist before displaying, including when the app is interrupted.
          final saved = await preferences.setBool(key, true);
          if (saved && mounted) {
            setState(() {
              _minutes =
                  statistics
                      .totals(range: periodRange(StatsPeriod.day, now))
                      .seconds ~/
                  60;
              _badge = newBadges.contains('daily-goal')
                  ? 'daily-goal'
                  : newBadges.firstOrNull ?? 'daily-goal';
              _celebrating = true;
            });
            if (!MediaQuery.disableAnimationsOf(context)) {
              _animation.forward(from: 0);
            }
            context.haptics.heavyImpact();
          }
        }
      });
    } catch (_) {
      // A preference write failure must not interrupt the running timer.
      // Nothing is marked celebrated, so a later repository update can retry.
    } finally {
      _checking = false;
      if (_checkAgain) {
        _checkAgain = false;
        _scheduleCheck();
      }
    }
  }

  void _dismiss() {
    _animation.stop();
    context.haptics.lightImpact();
    setState(() => _celebrating = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionsProvider, (_, _) => _scheduleCheck());
    ref.listen(goalsProvider, (_, _) => _scheduleCheck());
    ref.listen(backupMutationInProgressProvider, (_, active) {
      if (!active) _scheduleCheck();
    });
    return PopScope(
      canPop: !_celebrating,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _celebrating) _dismiss();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_celebrating)
            Positioned.fill(
              child: Material(
                color: const Color(0xFF111A21).withValues(alpha: .96),
                child: Stack(
                  children: [
                    if (!MediaQuery.disableAnimationsOf(context))
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _animation,
                            builder: (_, _) => CustomPaint(
                              painter: _ConfettiPainter(_animation.value),
                            ),
                          ),
                        ),
                      ),
                    SafeArea(
                      child: Column(
                        children: [
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) =>
                                  SingleChildScrollView(
                                    padding: const EdgeInsets.fromLTRB(
                                      32,
                                      32,
                                      32,
                                      20,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: math.max(
                                          0,
                                          constraints.maxHeight - 52,
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            context.l10n.copyf37da3b6c3,
                                            style: const TextStyle(
                                              color: Color(0xFFD8BB83),
                                              fontSize: 10,
                                              letterSpacing: 3,
                                            ),
                                          ),
                                          const SizedBox(height: 32),
                                          BadgeMedallion(
                                            id: _badge,
                                            earned: true,
                                            earnedColor: const Color(
                                              0xFFD8BB83,
                                            ),
                                            size: 118,
                                          ),
                                          const SizedBox(height: 28),
                                          Text(
                                            context.l10n.copyc24523e9cb,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Color(0xFFF3EDE6),
                                              fontSize: 30,
                                              height: 1.3,
                                              fontWeight: FontWeight.w300,
                                              letterSpacing: -.5,
                                            ),
                                          ),
                                          const SizedBox(height: 20),
                                          Text(
                                            context.l10n.messageaabde282(
                                              (_minutes).toString(),
                                            ),
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Color(0xFFB7BEC2),
                                              fontSize: 14,
                                              height: 1.8,
                                            ),
                                          ),
                                          const SizedBox(height: 20),
                                          Text(
                                            context.l10n.messagec45282fd(
                                              (badgeName(
                                                context,
                                                _badge,
                                              )).toString(),
                                            ),
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Color(0xFFD8BB83),
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                            child: SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _dismiss,
                                child: Text(
                                  context.l10n.copy84b2724753,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(37);
    const colors = [
      Color(0xFFD8BB83),
      Color(0xFFE9A18C),
      Color(0xFF91C7B5),
      Color(0xFFCBD8E0),
    ];
    for (var i = 0; i < 64; i++) {
      final startX = random.nextDouble() * size.width;
      final drift = (random.nextDouble() - .5) * 140;
      final delay = random.nextDouble() * .25;
      final t = ((progress - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (t == 0) continue;
      final x = startX + math.sin(t * math.pi * 2 + i) * 20 + drift * t;
      final y = -30 + (size.height + 80) * t;
      final angle = t * (i.isEven ? 8 : -8);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: 3 + random.nextDouble() * 4,
            height: 7 + random.nextDouble() * 5,
          ),
          const Radius.circular(1),
        ),
        Paint()
          ..color = colors[i % colors.length].withValues(
            alpha: (1 - t * .7) * .85,
          ),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
