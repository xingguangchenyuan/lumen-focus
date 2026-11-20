import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/reminders.dart';
import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../settings/widgets/settings_controls.dart';
import '../../wallpaper/widgets/builtin_wallpaper_grid.dart';

/// A three-step introduction. Finishing only sets `onboarded`; routing is owned
/// by the app shell. Every individual step can be skipped.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  int _step = 0;
  int _goal = 8;
  bool _busy = false;
  bool _permissionBusy = false;
  bool? _notifications;
  String? _error;
  late WallpaperChoice _wallpaper;

  @override
  void initState() {
    super.initState();
    _wallpaper = ref.read(settingsProvider).focusWallpaper;
    _readPermission();
  }

  Future<void> _readPermission() async {
    try {
      final permissions = await ref.read(remindersProvider).permissions();
      if (mounted) setState(() => _notifications = permissions.notifications);
    } catch (_) {
      // A denied or unsupported permission never prevents onboarding.
    }
  }

  Future<void> _advance({bool skip = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_step == 1 && !skip) {
        await ref
            .read(settingsProvider.notifier)
            .update(
              (s) => s.copyWith(
                focusWallpaper: _wallpaper,
                restWallpaper: _wallpaper,
              ),
            );
      }
      if (_step < 2) {
        HapticFeedback.selectionClick();
        if (mounted) setState(() => _step++);
      } else {
        if (!skip) {
          final goals = ref.read(goalsProvider).value ?? <FocusGoal>[];
          final existing = goals
              .where((goal) => goal.kind == GoalKind.dailyPomodoros)
              .firstOrNull;
          await ref
              .read(repositoryProvider)
              .saveGoal(
                FocusGoal(
                  id: existing?.id ?? 'daily-pomodoros',
                  kind: GoalKind.dailyPomodoros,
                  target: _goal,
                ),
              );
        }
        await ref
            .read(settingsProvider.notifier)
            .update((s) => s.copyWith(onboarded: true));
        HapticFeedback.mediumImpact();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copy0c0fd32789);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _permission() async {
    final accepted = await showGlassSheet<bool>(
      context,
      builder: (context) => SettingsSheetLayout(
        title: context.l10n.copy310f51354e,
        subtitle: context.l10n.copy8096e2c1ae,
        children: [
          Icon(
            Icons.notifications_active_outlined,
            color: context.accent,
            size: 48,
          ),
          const SizedBox(height: 20),
          Text(
            context.l10n.copy506149bf84,
            style: TextStyle(color: context.fg, height: 1.7),
          ),
          const SizedBox(height: 14),
          Text(
            context.l10n.copyb73959e9ea,
            style: TextStyle(color: context.muted, fontSize: 13, height: 1.6),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.copy604a94ba20),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.copy6dc2fb6c11),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => _permissionBusy = true);
    try {
      final result = await ref.read(remindersProvider).requestPermissions();
      if (mounted) setState(() => _notifications = result.notifications);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copy25a2fa17c9);
      }
    } finally {
      if (mounted) setState(() => _permissionBusy = false);
    }
  }

  Widget _intro(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 14),
      Semantics(
        label: context.l10n.copyb326e56b27,
        child: ExcludeSemantics(
          child: Center(
            child: SizedBox(
              height: 234,
              width: 234,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: .84,
                      strokeWidth: 2,
                      strokeCap: StrokeCap.round,
                      color: context.accent,
                      backgroundColor: context.fg.withValues(alpha: .08),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(26),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '25',
                            style: TextStyle(
                              color: context.fg,
                              fontSize: 92,
                              fontWeight: FontWeight.w200,
                              height: 1.05,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            context.l10n.copy45002b7ca2,
                            style: TextStyle(
                              color: context.muted,
                              fontSize: 10,
                              letterSpacing: 1.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 30),
      Text(
        context.l10n.copyd4fb767418,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: context.fg,
          fontSize: 31,
          fontWeight: FontWeight.w300,
          height: 1.35,
          letterSpacing: -.5,
        ),
      ),
      const SizedBox(height: 18),
      Text(
        context.l10n.copy936cbfb8b0,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.muted, fontSize: 14, height: 1.8),
      ),
      const SizedBox(height: 26),
      Center(
        child: Wrap(
          spacing: 10,
          children: List.generate(
            4,
            (index) => Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: context.accent.withValues(alpha: index == 3 ? 1 : .35),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _chooseWallpaper(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        context.l10n.copy971dbda3af,
        style: TextStyle(
          color: context.fg,
          fontSize: 30,
          fontWeight: FontWeight.w300,
          height: 1.3,
        ),
      ),
      const SizedBox(height: 14),
      Text(
        context.l10n.copy142b53f2d0,
        style: TextStyle(color: context.muted, height: 1.7, fontSize: 14),
      ),
      const SizedBox(height: 26),
      BuiltinWallpaperGrid(
        selected: _wallpaper,
        compact: true,
        onSelected: (choice) {
          HapticFeedback.selectionClick();
          setState(() => _wallpaper = choice);
        },
      ),
    ],
  );

  Widget _chooseGoal(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        context.l10n.copy3831feecfe,
        style: TextStyle(
          color: context.fg,
          fontSize: 30,
          fontWeight: FontWeight.w300,
          height: 1.3,
        ),
      ),
      const SizedBox(height: 14),
      Text(
        context.l10n.copydb83291ce8,
        style: TextStyle(color: context.muted, height: 1.7, fontSize: 14),
      ),
      const SizedBox(height: 28),
      GlassCard(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Text(
              context.l10n.copy737860138c,
              style: TextStyle(
                color: context.muted,
                fontSize: 11,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  tooltip: context.l10n.copydc69365215,
                  onPressed: _goal <= 1
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          setState(() => _goal--);
                        },
                  icon: const Icon(Icons.remove_rounded),
                ),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    label: context.l10n.messageabfcd5c9((_goal).toString()),
                    child: ExcludeSemantics(
                      child: Text(
                        '$_goal',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.fg,
                          fontSize: 70,
                          fontWeight: FontWeight.w200,
                          height: 1.1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: context.l10n.copy3a6bfe32a7,
                  onPressed: _goal >= 20
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          setState(() => _goal++);
                        },
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.messageddcf6470((_goal * ref.watch(settingsProvider).focusMinutes).toString()),
              style: TextStyle(color: context.muted, fontSize: 12),
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      GlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.notifications_none_rounded,
                  color: context.accent,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.l10n.copy5f5002b668,
                    style: TextStyle(
                      color: context.fg,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              context.l10n.copyb27471058f,
              style: TextStyle(color: context.muted, fontSize: 12, height: 1.7),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _permissionBusy || _notifications == true
                  ? null
                  : _permission,
              icon: Icon(
                _notifications == true
                    ? Icons.check_rounded
                    : Icons.notifications_outlined,
                size: 18,
              ),
              label: Text(
                _notifications == true
                    ? context.l10n.copy88a87b1828
                    : _permissionBusy
                    ? context.l10n.copy4ca735f883
                    : context.l10n.copyda2ee26a2f,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'LUMEN FOCUS',
                        style: TextStyle(
                          color: context.fg,
                          fontSize: 11,
                          letterSpacing: 2.5,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => _advance(skip: true),
                      child: Text(
                        context.l10n.copy114a0e5d88,
                        style: TextStyle(color: context.muted),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Semantics(
                  label: context.l10n.message93410f21((_step + 1).toString()),
                  child: Row(
                    children: List.generate(
                      3,
                      (index) => Expanded(
                        child: Container(
                          margin: EdgeInsets.only(right: index < 2 ? 6 : 0),
                          height: 2,
                          color: index <= _step
                              ? context.accent
                              : context.fg.withValues(alpha: .12),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
                  child: AnimatedSwitcher(
                    duration: reducedMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutCubic,
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: switch (_step) {
                        0 => _intro(context),
                        1 => _chooseWallpaper(context),
                        _ => _chooseGoal(context),
                      },
                    ),
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: SettingsMessage(_error!, error: true),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                      ),
                      onPressed: _busy ? null : () => _advance(),
                      child: Text(
                        _busy
                            ? context.l10n.copy4c8592ba9a
                            : _step == 2
                            ? context.l10n.copy414cb1fe73
                            : context.l10n.copya4bd825580,
                      ),
                    ),
                    if (_step > 0)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _step--;
                                _error = null;
                              }),
                        child: Text(
                          context.l10n.copy5bf6faaf7c,
                          style: TextStyle(color: context.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
