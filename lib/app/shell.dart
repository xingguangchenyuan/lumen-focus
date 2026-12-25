import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:prism_ui/navigation_dock.dart';

import '../core/ui.dart';
import '../core/lumen_icons.dart';
import 'lumen_tokens.dart';
import 'settings.dart';
import '../data/models.dart';
import '../features/goals/widgets/goal_celebration_host.dart';
import '../features/timer/providers/timer_provider.dart';
import '../features/wallpaper/view/wallpaper_layer.dart';
import '../l10n/generated/app_localizations.dart';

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
    final overPhoto =
        atFocus &&
        ref.watch(
          settingsProvider.select(
            (s) => s.showsPhoto(isBreak: timer.phase != TimerPhase.focus),
          ),
        );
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
          color: context.lumen.canvas,
          child: Stack(
            fit: StackFit.expand,
            children: [
              WallpaperLayer(
                isBreak: timer.phase != TimerPhase.focus,
                monetOnly: !atFocus,
              ),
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
                              navigation: navigation,
                              overPhoto: overPhoto,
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

class _NavigationCapsule extends StatelessWidget {
  const _NavigationCapsule({required this.navigation, required this.overPhoto});

  final StatefulNavigationShell navigation;
  final bool overPhoto;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      bottom: false,
      child: NavigationDock(
        glassTint: overPhoto ? context.lumen.glass : null,
        destinations: [
          NavigationDockDestination(
            icon: LumenIcons.timer,
            label: copy.tabFocus,
          ),
          NavigationDockDestination(
            icon: LumenIcons.listChecks,
            label: copy.tabTasks,
          ),
          NavigationDockDestination(
            icon: LumenIcons.chartBar,
            label: copy.tabStats,
          ),
          NavigationDockDestination(
            icon: LumenIcons.settings,
            label: copy.tabSettings,
          ),
        ],
        selectedIndex: navigation.currentIndex,
        onSelected: (index) {
          if (index != navigation.currentIndex) navigation.goBranch(index);
        },
      ),
    );
  }
}
