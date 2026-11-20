import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../providers/timer_provider.dart';

Future<void> showSettlementSheet(BuildContext context) =>
    showGlassSheet<void>(context, builder: (_) => const SettlementSheet());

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

  Future<void> _finish(bool rest) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final controller = ref.read(timerProvider.notifier);
    final saved = await controller.saveReview(
      note: _note.text,
      rating: _rating,
    );
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _saving = false;
        _error = context.l10n.copy12a0d407a8;
      });
      return;
    }
    final started = rest
        ? await controller.startBreak()
        : await controller.startAnother();
    if (!mounted) return;
    if (started) {
      Navigator.of(context).pop();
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
    final sessions = ref.watch(sessionsProvider).value ?? <FocusSession>[];
    final now = DateTime.now();
    final todaySeconds = sessions
        .where(
          (item) =>
              item.phase == TimerPhase.focus &&
              item.completed &&
              item.endedAt.year == now.year &&
              item.endedAt.month == now.month &&
              item.endedAt.day == now.day,
        )
        .fold<int>(0, (sum, item) => sum + item.actualSeconds);
    final duration = (session.actualSeconds / 60).round();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final activeBreak = timer.isActive && timer.phase != TimerPhase.focus;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!reducedMotion)
              SizedBox(
                height: 94,
                child: Lottie.memory(
                  _celebration,
                  repeat: false,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.auto_awesome_rounded,
                    color: context.accent,
                    size: 48,
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(20),
                child: Icon(
                  Icons.check_circle_outline_rounded,
                  size: 44,
                  color: context.accent,
                ),
              ),
            Text(
              context.l10n.copy5cb04c0c98,
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w600,
                color: context.fg,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              session.taskTitle ?? context.l10n.copy7eb94f2df2,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.muted, fontSize: 14),
            ),
            const SizedBox(height: 24),
            GlassCard(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: _SummaryNumber(
                      value: '$duration',
                      label: context.l10n.copyc4c2960985,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    color: context.fg.withValues(alpha: .12),
                  ),
                  Expanded(
                    child: _SummaryNumber(
                      value: '${(todaySeconds / 60).floor()}',
                      label: context.l10n.copy341c2f61b8,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              context.l10n.copyca31fd77fc,
              style: TextStyle(color: context.muted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var star = 1; star <= 5; star++)
                  IconButton(
                    tooltip: context.l10n.message73557fc5((star).toString()),
                    onPressed: _saving
                        ? null
                        : () => setState(() => _rating = star),
                    iconSize: 30,
                    color: context.accent,
                    icon: Icon(
                      star <= (_rating ?? 0)
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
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
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xffffb4aa)),
                ),
              ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                key: const Key('start-break-button'),
                onPressed: _saving ? null : () => _finish(true),
                child: _saving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        activeBreak
                            ? context.l10n.copy72589def92
                            : context.l10n.copy295eb78e4b,
                      ),
              ),
            ),
            const SizedBox(height: 5),
            TextButton(
              key: const Key('start-another-button'),
              onPressed: _saving ? null : () => _finish(false),
              child: Text(context.l10n.copyabdae3c9ee),
            ),
          ],
        ),
      ),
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
      Text(
        value,
        style: TextStyle(
          fontFamily: 'LumenDial',
          fontSize: 36,
          color: context.fg,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 1.1,
          color: context.muted,
        ),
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
