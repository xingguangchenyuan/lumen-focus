import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../providers/timer_state.dart';

class TimerDial extends StatefulWidget {
  const TimerDial({
    super.key,
    required this.state,
    required this.now,
    required this.onExpired,
    required this.onMinutesChanged,
    required this.onPhaseChanged,
    this.fontStyle = 'dial',
    this.ringStyle = 'thin',
    this.showSeconds = true,
    this.vibration = true,
    this.immersive = false,
    this.onSecond,
  });

  final TimerState state;
  final DateTime Function() now;
  final VoidCallback onExpired;
  final ValueChanged<int> onMinutesChanged;
  final ValueChanged<TimerPhase> onPhaseChanged;
  final VoidCallback? onSecond;
  final String fontStyle;
  final String ringStyle;
  final bool showSeconds;
  final bool vibration;
  final bool immersive;

  @override
  State<TimerDial> createState() => _TimerDialState();
}

class _TimerDialState extends State<TimerDial>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final ValueNotifier<DateTime> _frame;
  int _shownSecond = -1;
  String? _expiredSession;
  bool _draggingHandle = false;
  double _lastAngle = 0;
  double _dragMinutes = 0;
  double _horizontalDistance = 0;
  int? _previewMinutes;

  @override
  void initState() {
    super.initState();
    _frame = ValueNotifier(widget.now());
    _shownSecond =
        (widget.state.remainingAt(widget.now()).inMilliseconds / 1000).ceil();
    _ticker = createTicker(_tick);
    if (widget.state.status == TimerStatus.running) _ticker.start();
  }

  @override
  void didUpdateWidget(TimerDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.sessionId != widget.state.sessionId) {
      _expiredSession = null;
    }
    _frame.value = widget.now();
    _shownSecond =
        (widget.state.remainingAt(widget.now()).inMilliseconds / 1000).ceil();
    if (widget.state.status == TimerStatus.running) {
      if (!_ticker.isActive) _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  void _tick(Duration _) {
    final now = widget.now();
    final seconds = (widget.state.remainingAt(now).inMilliseconds / 1000)
        .ceil();
    if (widget.state.status == TimerStatus.running) {
      _frame.value = now;
      if (seconds == 0 && _expiredSession != widget.state.sessionId) {
        _expiredSession = widget.state.sessionId;
        widget.onExpired();
      }
    }
    if (seconds != _shownSecond) {
      final previous = _shownSecond;
      setState(() => _shownSecond = seconds);
      if (previous >= 0 && widget.state.status == TimerStatus.running) {
        widget.onSecond?.call();
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  double _angle(Offset point, Size size) =>
      math.atan2(point.dy - size.height / 2, point.dx - size.width / 2);

  void _panStart(DragStartDetails details, Size size) {
    _horizontalDistance = 0;
    final radius = size.shortestSide / 2 - 24;
    final center = Offset(size.width / 2, size.height / 2);
    final handle = center + Offset(0, -radius);
    _draggingHandle =
        widget.state.status == TimerStatus.idle &&
        widget.ringStyle != 'digits' &&
        (details.localPosition - handle).distance < 56;
    _lastAngle = _angle(details.localPosition, size);
    _dragMinutes = widget.state.plannedSeconds / 60;
  }

  void _panUpdate(DragUpdateDetails details, Size size) {
    if (!_draggingHandle) {
      _horizontalDistance += details.delta.dx;
      return;
    }
    final angle = _angle(details.localPosition, size);
    var delta = angle - _lastAngle;
    if (delta > math.pi) delta -= 2 * math.pi;
    if (delta < -math.pi) delta += 2 * math.pi;
    _lastAngle = angle;
    _dragMinutes = (_dragMinutes + delta / (2 * math.pi) * 60).clamp(
      1,
      maxMinutesForPhase(widget.state.phase).toDouble(),
    );
    final minute = _dragMinutes.round();
    if (minute != (_previewMinutes ?? widget.state.plannedSeconds ~/ 60)) {
      setState(() => _previewMinutes = minute);
      if (widget.vibration) HapticFeedback.selectionClick();
    }
  }

  void _panEnd() {
    if (_draggingHandle) {
      final minute = _previewMinutes;
      if (minute != null) widget.onMinutesChanged(minute);
      setState(() => _previewMinutes = null);
    } else if (_horizontalDistance.abs() > 44 &&
        widget.state.status == TimerStatus.idle) {
      final phases = TimerPhase.values;
      final direction = _horizontalDistance < 0 ? 1 : -1;
      widget.onPhaseChanged(phases[(widget.state.phase.index + direction) % 3]);
      if (widget.vibration) HapticFeedback.selectionClick();
    }
    _draggingHandle = false;
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final seconds = _previewMinutes != null
        ? _previewMinutes! * 60
        : (widget.state.remainingAt(widget.now()).inMilliseconds / 1000).ceil();
    final minutes = seconds ~/ 60;
    final time = widget.showSeconds
        ? '${minutes.toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}'
        : (seconds / 60).ceil().toString().padLeft(2, '0');
    final phase = switch (widget.state.phase) {
      TimerPhase.focus => context.l10n.tabFocus,
      TimerPhase.shortBreak => context.l10n.copya2de87bb3b,
      TimerPhase.longBreak => context.l10n.copyc8fd541c14,
    };
    final color = widget.state.phase == TimerPhase.focus
        ? context.accent
        : Color.lerp(context.accent, const Color(0xff96d8dc), .7)!;
    final family = switch (widget.fontStyle) {
      'serif' => 'Georgia',
      'mono' => 'monospace',
      'system' => null,
      _ => 'LumenDial',
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final size = Size.square(side);
        final digits = side * (widget.showSeconds ? .245 : .32);
        return Semantics(
          label: '$phase, ${context.l10n.copy397372f84c} $time',
          value: widget.state.status == TimerStatus.paused
              ? '${context.l10n.copy30dbdeeb99}, $time'
              : time,
          increasedValue: widget.state.status == TimerStatus.idle
              ? '${minutes + 1} ${context.l10n.copy5062d0dde2}'
              : null,
          decreasedValue: widget.state.status == TimerStatus.idle
              ? '${(minutes - 1).clamp(1, maxMinutesForPhase(widget.state.phase))} ${context.l10n.copy5062d0dde2}'
              : null,
          onIncrease: widget.state.status == TimerStatus.idle
              ? () => widget.onMinutesChanged(
                  (minutes + 1).clamp(
                    1,
                    maxMinutesForPhase(widget.state.phase),
                  ),
                )
              : null,
          onDecrease: widget.state.status == TimerStatus.idle
              ? () => widget.onMinutesChanged(
                  (minutes - 1).clamp(
                    1,
                    maxMinutesForPhase(widget.state.phase),
                  ),
                )
              : null,
          child: GestureDetector(
            key: const Key('timer-dial'),
            behavior: HitTestBehavior.opaque,
            onPanStart: widget.immersive
                ? null
                : (details) => _panStart(details, size),
            onPanUpdate: widget.immersive
                ? null
                : (details) => _panUpdate(details, size),
            onPanEnd: widget.immersive ? null : (_) => _panEnd(),
            onPanCancel: () => setState(() => _previewMinutes = null),
            child: SizedBox.square(
              dimension: side,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (widget.ringStyle != 'digits')
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: WatchDialPainter(
                            state: widget.state,
                            frame: _frame,
                            accent: color,
                            foreground: context.fg,
                            thick: widget.ringStyle == 'thick',
                            editing: _previewMinutes != null,
                          ),
                        ),
                      ),
                    ),
                  ExcludeSemantics(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!widget.immersive) ...[
                          Text(
                            widget.state.status == TimerStatus.paused
                                ? context.l10n.copyfe050e095d
                                : context.l10n.copy673b66adc4,
                            style: TextStyle(
                              color: context.muted,
                              fontSize: (side * .032).clamp(10, 13),
                              letterSpacing: 2.5,
                            ),
                          ),
                          const SizedBox(height: 13),
                        ],
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 34),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _ClockDigits(
                              value: time,
                              style: TextStyle(
                                fontFamily: family,
                                fontSize: digits,
                                fontWeight: FontWeight.w300,
                                height: 1,
                                letterSpacing: widget.fontStyle == 'mono'
                                    ? -5
                                    : -1,
                                color: context.fg,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                              animate: !reducedMotion,
                              flip: widget.ringStyle == 'flip',
                            ),
                          ),
                        ),
                        if (!widget.immersive) ...[
                          const SizedBox(height: 16),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                phase,
                                style: TextStyle(
                                  color: context.muted,
                                  fontSize: 13,
                                  letterSpacing: 2,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_previewMinutes != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            context.l10n.copycaf083fe67,
                            style: TextStyle(color: color, fontSize: 11),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ClockDigits extends StatelessWidget {
  const _ClockDigits({
    required this.value,
    required this.style,
    required this.animate,
    required this.flip,
  });
  final String value;
  final TextStyle style;
  final bool animate;
  final bool flip;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var index = 0; index < value.length; index++)
        ClipRect(
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: animate ? 150 : 0),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: Offset(0, flip ? .55 : .25),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: Text(
              value[index],
              key: ValueKey('$index-${value[index]}'),
              style: style,
            ),
          ),
        ),
    ],
  );
}

class WatchDialPainter extends CustomPainter {
  WatchDialPainter({
    required this.state,
    required this.frame,
    required this.accent,
    required this.foreground,
    this.thick = false,
    this.editing = false,
  }) : super(repaint: frame);

  final TimerState state;
  final ValueNotifier<DateTime> frame;
  final Color accent;
  final Color foreground;
  final bool thick;
  final bool editing;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 24;
    final ring = Rect.fromCircle(center: center, radius: radius);
    final progress = state.progressAt(frame.value);
    final track = Paint()
      ..color = foreground.withValues(alpha: .08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = thick ? 9 : 2;
    canvas.drawCircle(center, radius, track);
    for (var index = 0; index < 60; index++) {
      final angle = index * 2 * math.pi / 60 - math.pi / 2;
      final major = index % 5 == 0;
      final outside = radius + (major ? 15 : 12);
      final inside = radius + (major ? 7 : 9);
      final paint = Paint()
        ..color = foreground.withValues(alpha: major ? .42 : .18)
        ..strokeWidth = major ? 1.2 : .8;
      canvas.drawLine(
        center + Offset(math.cos(angle) * inside, math.sin(angle) * inside),
        center + Offset(math.cos(angle) * outside, math.sin(angle) * outside),
        paint,
      );
    }
    if (progress > 0) {
      final arc = Paint()
        ..color = accent.withValues(alpha: .95)
        ..strokeWidth = thick ? 9 : 3
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawArc(ring, -math.pi / 2, math.pi * 2 * progress, false, arc);
      final angle = -math.pi / 2 + math.pi * 2 * progress;
      final endpoint =
          center + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      canvas.drawCircle(
        endpoint,
        editing ? 11 : 8,
        Paint()..color = accent.withValues(alpha: .12),
      );
      canvas.drawCircle(endpoint, 4, Paint()..color = accent);
    }
    for (final entry in {0: '00', 15: '15', 30: '30', 45: '45'}.entries) {
      final angle = entry.key * math.pi * 2 / 60 - math.pi / 2;
      final text = TextPainter(
        text: TextSpan(
          text: entry.value,
          style: TextStyle(
            color: foreground.withValues(alpha: .36),
            fontSize: 9,
            fontFamily: 'LumenDial',
            letterSpacing: 1.2,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final position =
          center +
          Offset(
            math.cos(angle) * (radius - 21),
            math.sin(angle) * (radius - 21),
          );
      text.paint(canvas, position - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(WatchDialPainter oldDelegate) =>
      oldDelegate.state != state ||
      oldDelegate.accent != accent ||
      oldDelegate.foreground != foreground ||
      oldDelegate.thick != thick ||
      oldDelegate.editing != editing;
}
