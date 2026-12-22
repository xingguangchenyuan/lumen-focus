import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../app/lumen_tokens.dart';
import '../../../core/android_timer_display.dart';
import '../../../core/reminders.dart';
import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../settings/view/android_timer_display_settings.dart';
import '../../settings/widgets/settings_controls.dart';
import '../../wallpaper/view/wallpaper_layer.dart' show MonetBackground;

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
  // A quick second tap during the step animation would skip a configuration step.
  bool _transitioning = false;
  final _scroll = ScrollController();
  bool? _notifications;
  String? _error;
  late ThemeMode _themeMode;
  late AndroidTimerDisplayMode _display;

  bool get _canAdvance => !_busy && !_transitioning;

  /// Keeps the switch animation from swallowing another tap, which would move
  /// two steps at once and skip the wallpaper choice.
  void _lock() {
    _transitioning = true;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    Future<void>.delayed(
      reducedMotion ? Duration.zero : const Duration(milliseconds: 280),
    ).then((_) {
      if (mounted) setState(() => _transitioning = false);
    });
  }

  /// A new step always starts at the top, never at the previous step's offset.
  void _resetScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _themeMode = settings.themeMode;
    _display = settings.androidTimerDisplay;
    _readPermission();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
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
    if (_busy || _transitioning) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_step == 1 && !skip) {
        await ref
            .read(settingsProvider.notifier)
            .update((s) => s.copyWith(themeMode: _themeMode));
      }
      if (_step == 2) {
        await ref
            .read(settingsProvider.notifier)
            .update(
              (s) => s.copyWith(
                androidTimerDisplay: _display,
                androidTimerDisplayChosen: true,
              ),
            );
      }
      if (_step < 2) {
        if (mounted) {
          context.haptics.selectionClick();
        }
        if (mounted) {
          setState(() {
            _step++;
            _lock();
          });
          _resetScroll();
        }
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
        if (mounted) {
          context.haptics.mediumImpact();
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copy0c0fd32789);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _back() {
    if (_busy || _transitioning || _step == 0) return;
    context.haptics.selectionClick();
    setState(() {
      _step--;
      _error = null;
      _lock();
    });
    _resetScroll();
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

  Widget _chooseAppearance(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        context.t('选择外观', 'Choose an appearance'),
        style: TextStyle(
          color: context.fg,
          fontSize: 30,
          fontWeight: FontWeight.w300,
          height: 1.3,
        ),
      ),
      const SizedBox(height: 14),
      Text(
        context.t(
          '莫奈柔光会陪伴每个页面。之后可在设置中切换浅色、深色或跟随系统。',
          'Soft Monet light stays behind your pages. You can change the light or dark mode, or follow your system, in Settings.',
        ),
        style: TextStyle(color: context.muted, height: 1.7, fontSize: 14),
      ),
      const SizedBox(height: 26),
      ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: 190,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const MonetBackground(flow: false),
              Center(
                child: Container(
                  width: 126,
                  height: 126,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        Theme.of(context).colorScheme.surface,
                        context.lumen.accent.withValues(alpha: .28),
                      ],
                    ),
                    border: Border.all(color: context.lumen.glassBorder),
                    boxShadow: [
                      BoxShadow(
                        color: context.accent.withValues(alpha: .16),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      '25:00',
                      style: TextStyle(
                        color: context.fg,
                        fontFamily: 'LumenDial',
                        fontSize: 33,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
      LumenSegmentedControl<ThemeMode>(
        segments: [
          ButtonSegment(
            value: ThemeMode.light,
            label: Text(context.l10n.copyedd20386ac),
          ),
          ButtonSegment(
            value: ThemeMode.dark,
            label: Text(context.l10n.copy15d090811c),
          ),
          ButtonSegment(
            value: ThemeMode.system,
            label: Text(context.l10n.copy0f2b6402a6),
          ),
        ],
        value: _themeMode,
        onChanged: (value) {
          context.haptics.selectionClick();
          setState(() => _themeMode = value);
        },
      ),
    ],
  );

  Widget _chooseGoal(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        context.t('设定每日目标', 'Set a daily goal'),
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
                          context.haptics.selectionClick();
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
                          context.haptics.selectionClick();
                          setState(() => _goal++);
                        },
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.messageddcf6470(
                (_goal * ref.watch(settingsProvider).focusMinutes).toString(),
              ),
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
      if (AndroidTimerDisplay.supported) ...[
        const SizedBox(height: 22),
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.picture_in_picture_alt_outlined,
                    color: context.accent,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.t('退出后继续看得到计时', 'Keep the timer visible'),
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
                context.t(
                  '默认在状态栏下方显示顶部胶囊，退出应用后也能看到剩余时间。'
                      '需要授权「显示在其他应用上层」，两种样式共用这一个权限。',
                  'The top capsule shows under the status bar by default, so the '
                      'remaining time stays visible after you leave the app. It '
                      'needs the "display over other apps" permission, shared '
                      'with the floating window.',
                ),
                style: TextStyle(
                  color: context.muted,
                  fontSize: 12,
                  height: 1.7,
                ),
              ),
              const SizedBox(height: 14),
              // Requests and re-checks the same permission the settings use.
              AndroidTimerDisplaySettings(
                value: _display,
                embedded: true,
                onChanged: (value) {
                  context.haptics.selectionClick();
                  setState(() => _display = value);
                },
              ),
            ],
          ),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return PopScope<Object?>(
      // The system back gesture walks the steps backwards before leaving.
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: SafeArea(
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
                        onPressed: _canAdvance
                            ? () => _advance(skip: true)
                            : null,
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
                    controller: _scroll,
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
                          1 => _chooseAppearance(context),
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
                        onPressed: _canAdvance ? () => _advance() : null,
                        child: Text(
                          _busy
                              ? context.l10n.copy4c8592ba9a
                              : _step == 2
                              ? context.t('进入刻光', 'Enter Lumen')
                              : context.l10n.copya4bd825580,
                        ),
                      ),
                      if (_step > 0)
                        TextButton(
                          onPressed: _canAdvance ? _back : null,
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
      ),
    );
  }
}
