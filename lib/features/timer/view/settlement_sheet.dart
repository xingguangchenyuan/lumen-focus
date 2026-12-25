import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';

import '../../../app/lumen_tokens.dart';
import '../../../core/lumen_icons.dart';
import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../../stats/providers/stats_calculations.dart';
import '../providers/timer_provider.dart';
import '../timer_labels.dart';

Future<void> showSettlementSheet(BuildContext context) =>
    showGlassSheet<void>(context, builder: (_) => const SettlementSheet());

enum _NextStep { startBreak, startFocus, returnToTimer }

class SettlementSheet extends ConsumerStatefulWidget {
  const SettlementSheet({super.key});

  @override
  ConsumerState<SettlementSheet> createState() => _SettlementSheetState();
}

class _SettlementSheetState extends ConsumerState<SettlementSheet> {
  final _note = TextEditingController();
  int? _rating;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final completion = ref.read(timerProvider).settlement;
    _note.text = completion?.note ?? '';
    _rating = completion?.rating;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _finish(_NextStep step, String sessionId) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final controller = ref.read(timerProvider.notifier);
    final saved = await controller.saveReview(
      sessionId: sessionId,
      note: _note.text,
      rating: _rating,
    );
    if (!mounted || ref.read(timerProvider).settlement?.id != sessionId) return;
    if (!saved) {
      setState(() {
        _saving = false;
        _error = context.l10n.copy12a0d407a8;
      });
      return;
    }
    final started = switch (step) {
      _NextStep.startBreak => await controller.startBreak(),
      _NextStep.startFocus => await controller.startAnother(),
      _NextStep.returnToTimer => true,
    };
    if (!mounted) return;
    if (started) {
      closeLumenSheet(context);
    } else {
      setState(() {
        _saving = false;
        _error = context.l10n.copy8a77d9bbd1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final timer = ref.watch(timerProvider);
    final session = timer.settlement;
    if (session == null) return const SizedBox.shrink();
    // Auto-start may complete another focus while this sheet is still open.
    ref.listen(timerProvider.select((state) => state.settlement?.id), (_, id) {
      if (id == null) return;
      final next = ref.read(timerProvider).settlement!;
      _note.text = next.note;
      _rating = next.rating;
      _saving = false;
      _error = null;
    });
    final configuration = ref.watch(timerConfigurationProvider);
    final sessions =
        ref.watch(sessionsProvider).value ?? const <FocusSession>[];
    final today = periodRange(
      StatsPeriod.day,
      ref.watch(activeCivilDayProvider),
    );
    // The stream can publish the result after the completion sheet opens.
    final todaySeconds = sessions
        .where(
          (item) => item.phase == TimerPhase.focus && item.id != session.id,
        )
        .fold<int>(
          FocusStatistics.secondsIn(session.toSession(), today),
          (sum, item) => sum + FocusStatistics.secondsIn(item, today),
        );
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final review = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 60,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (!reducedMotion)
                Lottie.memory(
                  _celebration,
                  repeat: false,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              Icon(
                Icons.check_circle_outline_rounded,
                size: 40,
                color: context.accent,
              ),
            ],
          ),
        ),
        Text(
          context.t('专注完成', 'Focus complete'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: LumenLayout.subtitleGap),
        Text(
          session.taskTitle ?? context.l10n.copy7eb94f2df2,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.muted, fontSize: 14),
        ),
        const SizedBox(height: LumenLayout.cardPadding),
        GlassCard.compact(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: _SummaryNumber(
                  value: '${(session.actualSeconds / 60).round()}',
                  label: context.l10n.copyc4c2960985,
                ),
              ),
              Container(width: 1, height: 36, color: context.lumen.line),
              Expanded(
                child: _SummaryNumber(
                  value: '${todaySeconds ~/ 60}',
                  label: context.l10n.copy341c2f61b8,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: LumenLayout.cardPadding),
        Text(
          context.l10n.copyca31fd77fc,
          style: TextStyle(color: context.muted, fontSize: 13),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (var star = 1; star <= 5; star++)
              IconButton(
                tooltip: context.l10n.message73557fc5(star.toString()),
                onPressed: _saving
                    ? null
                    : () => setState(() => _rating = star),
                iconSize: 26,
                color: context.accent,
                icon: Icon(
                  star <= (_rating ?? 0)
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                ),
              ),
          ],
        ),
        const SizedBox(height: LumenLayout.cardGap),
        TextField(
          controller: _note,
          maxLength: 500,
          maxLines: 2,
          enabled: !_saving,
          style: TextStyle(color: context.fg),
          decoration: InputDecoration(
            labelText: context.l10n.copy7189957a19,
            hintText: context.l10n.copyd5cf1a1d21,
            counterText: '',
          ),
        ),
      ],
    );
    final actions = PopScope<Object?>(
      canPop: !_saving,
      child: _actions(context, timer, configuration, session.id),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        12 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Keep the next step in reach, and let the whole form scroll with a keyboard.
          if (constraints.maxHeight <
              MediaQuery.textScalerOf(context).scale(270)) {
            return SingleChildScrollView(
              child: Column(children: [review, actions]),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: SingleChildScrollView(child: review)),
              actions,
            ],
          );
        },
      ),
    );
  }

  Widget _actions(
    BuildContext context,
    TimerState timer,
    TimerConfiguration configuration,
    String sessionId,
  ) {
    final activeFocus = timer.isActive && timer.phase == TimerPhase.focus;
    final activeBreak = timer.isActive && !activeFocus;
    final breakPhase = activeBreak
        ? timer.phase
        : configuration.breakAfter(timer.completedRounds);
    final restTime = context.l10n.messagea2451258(
      configuration.minutesFor(breakPhase).toString(),
    );
    final focusTime = context.l10n.messagea2451258(
      configuration.minutesFor(TimerPhase.focus).toString(),
    );
    final breakEnded =
        timer.status == TimerStatus.idle && timer.phase == TimerPhase.focus;
    final mainStep = timer.isActive
        ? _NextStep.returnToTimer
        : breakEnded
        ? _NextStep.startFocus
        : _NextStep.startBreak;
    final breakLabel = '${breakPhase.startLabel(context)} · $restTime';
    final focusLabel = '${TimerPhase.focus.startLabel(context)} · $focusTime';
    final primaryLabel = switch (mainStep) {
      _NextStep.startBreak => breakLabel,
      _NextStep.startFocus => focusLabel,
      _NextStep.returnToTimer =>
        activeFocus
            ? context.t('回到专注', 'Return to focus')
            : context.l10n.copy72589def92,
    };
    final secondaryLabel = breakEnded
        ? breakLabel
        : activeBreak
        ? context.t('跳过休息，开始专注', 'Skip break and start focus')
        : context.t('再专注 $focusTime', 'Focus again · $focusTime');
    final primaryIsBreak = !activeFocus && !breakEnded;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: LumenLayout.cardPadding),
        if (_error != null || timer.isActive) ...[
          Text(
            _error ??
                timer.phase.activeLabel(
                  context,
                  paused: timer.status == TimerStatus.paused,
                ),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _error != null ? context.danger : context.fg,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: LumenLayout.rowGap),
        ],
        FilledButton.icon(
          key: Key(
            primaryIsBreak ? 'start-break-button' : 'start-another-button',
          ),
          onPressed: _saving ? null : () => _finish(mainStep, sessionId),
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 56),
            backgroundColor: primaryIsBreak ? context.rest : context.accent,
            foregroundColor: primaryIsBreak
                ? context.lumen.onRest
                : context.lumen.onAccent,
          ),
          icon: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  timer.isActive
                      ? Icons.arrow_forward_rounded
                      : LumenIcons.play,
                ),
          label: Text(
            primaryLabel,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        if (!activeFocus)
          TextButton(
            key: Key(
              breakEnded ? 'start-break-button' : 'start-another-button',
            ),
            onPressed: _saving
                ? null
                : () => _finish(
                    breakEnded ? _NextStep.startBreak : _NextStep.startFocus,
                    sessionId,
                  ),
            style: TextButton.styleFrom(foregroundColor: context.fg),
            child: Text(secondaryLabel, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}

class _SummaryNumber extends StatelessWidget {
  const _SummaryNumber({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          style: TextStyle(
            fontFamily: 'LumenDial',
            fontSize: 32,
            color: context.fg,
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: context.muted),
      ),
    ],
  );
}

// A small vector celebration bundled with the feature, not a network asset.
final Uint8List _celebration = Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'v': '5.7.4',
      'fr': 30,
      'ip': 0,
      'op': 60,
      'w': 240,
      'h': 120,
      'nm': 'Focus complete',
      'ddd': 0,
      'assets': <Object>[],
      'layers': [
        for (var i = 0; i < 9; i++)
          {
            'ddd': 0,
            'ind': i + 1,
            'ty': 4,
            'nm': 'Spark $i',
            'sr': 1,
            'ip': i * 2,
            'op': 60,
            'st': 0,
            'bm': 0,
            'ks': {
              'o': {
                'a': 1,
                'k': [
                  {
                    't': 0,
                    's': [0],
                    'e': [100],
                    'o': {'x': .3, 'y': 0},
                    'i': {'x': .6, 'y': 1},
                  },
                  {
                    't': 9,
                    's': [100],
                    'e': [0],
                    'o': {'x': .3, 'y': 0},
                    'i': {'x': .6, 'y': 1},
                  },
                  {
                    't': 55,
                    's': [0],
                  },
                ],
              },
              'r': {'a': 0, 'k': i * 40},
              'p': {
                'a': 1,
                'k': [
                  {
                    't': 0,
                    's': [120, 85, 0],
                    'e': [30 + i * 22, 20 + (i % 3) * 12, 0],
                    'o': {'x': .1, 'y': .5},
                    'i': {'x': .2, 'y': 1},
                  },
                  {
                    't': 40,
                    's': [30 + i * 22, 20 + (i % 3) * 12, 0],
                  },
                ],
              },
              'a': {
                'a': 0,
                'k': [0, 0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100, 100],
              },
            },
            'shapes': [
              {
                'ty': 'el',
                'p': {
                  'a': 0,
                  'k': [0, 0],
                },
                's': {
                  'a': 0,
                  'k': [5, 5],
                },
                'nm': 'Particle',
              },
              {
                'ty': 'fl',
                'c': {
                  'a': 0,
                  'k': i.isEven ? [.72, .75, .98, 1] : [.59, .85, .86, 1],
                },
                'o': {'a': 0, 'k': 100},
                'r': 1,
                'nm': 'Color',
              },
            ],
          },
      ],
    }),
  ),
);
