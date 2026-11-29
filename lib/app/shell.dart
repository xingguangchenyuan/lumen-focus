import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/ui.dart';
import '../data/models.dart';
import '../features/goals/widgets/goal_celebration_host.dart';
import '../features/timer/providers/timer_provider.dart';
import '../features/wallpaper/view/wallpaper_layer.dart';
import '../l10n/generated/app_localizations.dart';
import 'settings.dart';

class LumenShell extends ConsumerStatefulWidget {
  const LumenShell({super.key, required this.navigation});
  final StatefulNavigationShell navigation;

  @override
  ConsumerState<LumenShell> createState() => _LumenShellState();
}

class _LumenShellState extends ConsumerState<LumenShell> {
  bool _showingExit = false;

  Future<void> _explainBack() async {
    if (_showingExit) return;
    _showingExit = true;
    try {
      final leave = await showGlassSheet<bool>(
        context,
        builder: (context) {
          final copy = AppLocalizations.of(context);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Icons.timer_outlined, size: 36, color: context.accent),
                const SizedBox(height: 16),
                Text(
                  copy.backgroundTimerTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  copy.backgroundTimerDescription,
                  style: TextStyle(color: context.muted, height: 1.5),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(copy.stayInApp),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(copy.leaveApp),
                ),
              ],
            ),
          );
        },
      );
      if (leave == true) await SystemNavigator.pop();
    } finally {
      _showingExit = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final timer = ref.watch(
      timerProvider.select(
        (value) => (
          phase: value.phase,
          status: value.status,
          immersive: value.immersive,
        ),
      ),
    );
    final navigation = widget.navigation;
    final atFocus = navigation.currentIndex == 0;
    final immersive = atFocus && timer.immersive;
    final active =
        timer.status == TimerStatus.running ||
        timer.status == TimerStatus.paused;
    final hideNav =
        immersive ||
        (atFocus &&
            timer.phase == TimerPhase.focus &&
            timer.status == TimerStatus.running);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final vibration = ref.watch(
      settingsProvider.select((value) => value.vibration),
    );
    final media = MediaQuery.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
          ),
      child: PopScope<Object?>(
        canPop: !active && !immersive && atFocus,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (active) {
            _explainBack();
          } else if (immersive) {
            ref.read(timerProvider.notifier).setImmersive(false);
          } else if (!atFocus) {
            navigation.goBranch(0);
          }
        },
        child: Material(
          color: nightFallback(isDark),
          child: Stack(
            fit: StackFit.expand,
            children: [
              WallpaperLayer(isBreak: timer.phase != TimerPhase.focus),
              GoalCelebrationHost(
                child: BackdropGroup(
                  child: Scaffold(
                    backgroundColor: Colors.transparent,
                    body: navigation,
                    bottomNavigationBar: AnimatedSize(
                      duration: media.disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: hideNav
                          ? const SizedBox(width: double.infinity)
                          : _NavigationCapsule(
                              index: navigation.currentIndex,
                              onSelect: (index) {
                                if (index == navigation.currentIndex) return;
                                if (vibration) context.haptics.selectionClick();
                                navigation.goBranch(index);
                              },
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Color nightFallback(bool isDark) =>
    isDark ? const Color(0xff10182b) : const Color(0xffe9eaf3);

class _NavigationCapsule extends StatelessWidget {
  const _NavigationCapsule({required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context);
    final entries = [
      (Icons.timer_outlined, Icons.timer_rounded, copy.tabFocus),
      (Icons.checklist_rounded, Icons.checklist_rtl_rounded, copy.tabTasks),
      (Icons.bar_chart_outlined, Icons.bar_chart_rounded, copy.tabStats),
      (Icons.person_outline_rounded, Icons.person_rounded, copy.tabSettings),
    ];
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(15, 0, 15, 9),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: GlassCard(
            borderRadius: 31,
            padding: const EdgeInsets.all(5),
            child: Row(
              children: [
                for (final (i, entry) in entries.indexed)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == index,
                      label: entry.$3,
                      onTap: () => onSelect(i),
                      child: InkWell(
                        onTap: () => onSelect(i),
                        borderRadius: BorderRadius.circular(25),
                        excludeFromSemantics: true,
                        child: ExcludeSemantics(
                          child: AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 3,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(25),
                              color: i == index
                                  ? colors.primaryContainer.withValues(
                                      alpha: .85,
                                    )
                                  : Colors.transparent,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  i == index ? entry.$2 : entry.$1,
                                  size: 22,
                                  color: i == index
                                      ? colors.onPrimaryContainer
                                      : context.fg,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  entry.$3,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    height: 1.20,
                                    fontWeight: i == index
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: i == index
                                        ? colors.onPrimaryContainer
                                        : context.fg,
                                  ),
                                ),
                              ],
                            ),
                          ),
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
}
