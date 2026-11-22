import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/onboarding/view/onboarding_page.dart';
import '../features/settings/view/settings_page.dart';
import '../features/stats/view/stats_page.dart';
import '../features/tasks/view/tasks_page.dart';
import '../features/timer/view/focus_page.dart';
import 'settings.dart';
import 'shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final onboarded = ValueNotifier(ref.read(settingsProvider).onboarded);
  ref.listen(
    settingsProvider.select((settings) => settings.onboarded),
    (_, next) => onboarded.value = next,
  );
  final router = GoRouter(
    initialLocation: '/focus',
    refreshListenable: onboarded,
    redirect: (_, state) {
      final welcome = state.matchedLocation == '/welcome';
      if (!onboarded.value && !welcome) return '/welcome';
      if (onboarded.value && welcome) return '/focus';
      return state.matchedLocation == '/' ? '/focus' : null;
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/focus'),
      GoRoute(path: '/welcome', builder: (_, _) => const OnboardingPage()),
      StatefulShellRoute(
        builder: (_, _, navigation) => LumenShell(navigation: navigation),
        navigatorContainerBuilder: (_, navigation, children) =>
            BranchDeck(index: navigation.currentIndex, children: children),
        branches: [
          _branch('/focus', const FocusPage()),
          _branch('/tasks', const TasksPage()),
          _branch('/stats', const StatsPage()),
          _branch('/settings', const SettingsPage()),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    onboarded.dispose();
  });
  return router;
});

StatefulShellBranch _branch(String path, Widget page) => StatefulShellBranch(
  routes: [
    GoRoute(
      path: path,
      pageBuilder: (_, state) =>
          NoTransitionPage(key: state.pageKey, child: page),
    ),
  ],
);

class BranchDeck extends StatelessWidget {
  const BranchDeck({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (final (i, child) in children.indexed)
        Offstage(
          offstage: i != index,
          child: TickerMode(
            enabled: i == index,
            child: _BranchTransition(active: i == index, child: child),
          ),
        ),
    ],
  );
}

class _BranchTransition extends StatefulWidget {
  const _BranchTransition({required this.active, required this.child});
  final bool active;
  final Widget child;
  @override
  State<_BranchTransition> createState() => _BranchTransitionState();
}

class _BranchTransitionState extends State<_BranchTransition>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  @override
  void didUpdateWidget(_BranchTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active &&
        !oldWidget.active &&
        !MediaQuery.disableAnimationsOf(context)) {
      _progress.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final veil = Theme.of(context).colorScheme.surface;
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (_, child) {
        final progress = Curves.easeOutCubic.transform(_progress.value);
        // A saved layer over the page would force every frosted card to
        // re-resolve its backdrop, which is what made the wallpaper visibly pop
        // from sharp to blurred. Fading a plain veil keeps the page's layers
        // stable, so the first frames of a newly visible branch stay smooth.
        if (progress >= 1) return child!;
        return Stack(
          fit: StackFit.expand,
          children: [
            child!,
            IgnorePointer(
              child: ColoredBox(
                color: veil.withValues(alpha: .94 * (1 - progress)),
              ),
            ),
          ],
        );
      },
    );
  }
}
