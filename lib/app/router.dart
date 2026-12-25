import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:prism_ui/liquid_glass.dart' show LiquidGlassFade;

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
          _branch('/tasks', const ScaffoldMessenger(child: TasksPage())),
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

class BranchDeck extends StatefulWidget {
  const BranchDeck({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<BranchDeck> createState() => _BranchDeckState();
}

class _BranchDeckState extends State<BranchDeck>
    with SingleTickerProviderStateMixin {
  late final _progress =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 220),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) setState(_settle);
      });
  late final _curve = _progress.drive(CurveTween(curve: Curves.easeOutCubic));
  late List<Animation<double>> _opacities;

  @override
  void initState() {
    super.initState();
    _settle();
  }

  void _settle() {
    _progress.stop();
    _opacities = [
      for (var i = 0; i < widget.children.length; i++)
        i == widget.index
            ? kAlwaysCompleteAnimation
            : kAlwaysDismissedAnimation,
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _settle();
  }

  @override
  void didUpdateWidget(BranchDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.children.length != oldWidget.children.length ||
        MediaQuery.disableAnimationsOf(context)) {
      _settle();
      return;
    }
    if (widget.index == oldWidget.index) return;

    // Sample all visible branches before restarting the shared clock. A new
    // selection can interrupt a fade without snapping either page to full opacity.
    _opacities = [
      for (final (i, opacity) in _opacities.indexed)
        if (i != widget.index && opacity.value == 0)
          kAlwaysDismissedAnimation
        else
          Tween<double>(
            begin: opacity.value,
            end: i == widget.index ? 1 : 0,
          ).animate(_curve),
    ];
    _progress.forward(from: 0);
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (final (i, child) in widget.children.indexed)
        _branchView(child, _opacities[i], active: i == widget.index),
    ],
  );

  Widget _branchView(
    Widget child,
    Animation<double> opacity, {
    required bool active,
  }) {
    return Offstage(
      offstage: !active && opacity.value == 0,
      child: LiquidGlassFade(
        opacity: opacity,
        child: TickerMode(
          enabled: active,
          child: ExcludeFocus(
            excluding: !active,
            child: ExcludeSemantics(
              excluding: !active,
              child: IgnorePointer(ignoring: !active, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
