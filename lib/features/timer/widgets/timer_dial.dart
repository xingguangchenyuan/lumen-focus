import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../../../app/lumen_tokens.dart';
import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../providers/timer_state.dart';
import '../timer_labels.dart';

class TimerDial extends StatefulWidget {
  const TimerDial({
    super.key,
    required this.state,
    required this.now,
    required this.onExpired,
    required this.onMinutesChanged,
    required this.onPhaseChanged,
    this.fontStyle = 'dial',
    this.focusTitle = '',
    this.ringStyle = 'thin',
    this.showSeconds = true,
    this.vibration = true,
    this.immersive = false,
    this.overPhoto = false,
    this.onSecond,
    this.onDoubleTap,
  });

  final TimerState state;
  final DateTime Function() now;
  final VoidCallback onExpired;
  final ValueChanged<int> onMinutesChanged;
  final ValueChanged<TimerPhase> onPhaseChanged;
  final VoidCallback? onSecond;
  final VoidCallback? onDoubleTap;
  final String fontStyle;
  final String focusTitle;
  final String ringStyle;
  final bool showSeconds;
  final bool vibration;
  final bool immersive;
  final bool overPhoto;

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
      if (widget.vibration) context.haptics.selectionClick();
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
      if (widget.vibration) context.haptics.selectionClick();
    }
    _draggingHandle = false;
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final editable =
        !widget.immersive && widget.state.status == TimerStatus.idle;
    final seconds = _previewMinutes != null
        ? _previewMinutes! * 60
        : (widget.state.remainingAt(widget.now()).inMilliseconds / 1000).ceil();
    final minutes = seconds ~/ 60;
    final time = widget.showSeconds
        ? '${minutes.toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}'
        : (seconds / 60).ceil().toString().padLeft(2, '0');
    final phase = widget.state.phase.label(context);
    final title = switch (widget.state.status) {
      TimerStatus.paused => context.l10n.copyfe050e095d,
      TimerStatus.finished => context.t('计时结束', 'Time’s up'),
      _ when widget.state.phase != TimerPhase.focus => context.t(
        '放松一下',
        'Take a breather',
      ),
      _ =>
        widget.focusTitle.isEmpty
            ? context.l10n.copy673b66adc4
            : widget.focusTitle,
    };
    final color = widget.state.phase == TimerPhase.focus
        ? context.accent
        : context.rest;
    final labelColor = widget.state.phase == TimerPhase.focus
        ? context.accentText
        : context.restText;
    final family = switch (widget.fontStyle) {
      'serif' => 'Noto Serif CJK SC',
      'newsreader' => 'Newsreader',
      'mono' => 'monospace',
      'system' => null,
      _ => 'LumenDial',
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final size = Size.square(side);
        final digitOnly = widget.ringStyle == 'digits';
        final contentWidth = side * (digitOnly || widget.immersive ? .85 : .52);
        final digits = side * (widget.showSeconds ? .198 : .26);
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
            onDoubleTap: widget.onDoubleTap,
            onPanStart: editable ? (details) => _panStart(details, size) : null,
            onPanUpdate: editable
                ? (details) => _panUpdate(details, size)
                : null,
            onPanEnd: editable ? (_) => _panEnd() : null,
            onPanCancel: editable
                ? () => setState(() => _previewMinutes = null)
                : null,
            child: SizedBox.square(
              dimension: side,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (widget.overPhoto && !digitOnly)
                    Positioned.fill(
                      top: 3,
                      right: 3,
                      bottom: 3,
                      left: 3,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: context.lumen.glass,
                          border: Border.all(color: context.lumen.glassBorder),
                        ),
                      ),
                    ),
                  if (!digitOnly)
                    SizedBox.square(
                      dimension: side * .60,
                      child: LumenGlass(
                        circular: true,
                        padding: EdgeInsets.zero,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              center: const Alignment(-.34, -.42),
                              radius: 1.05,
                              colors: [
                                context.lumen.surface.withValues(alpha: .65),
                                context.lumen.surface.withValues(alpha: .30),
                                color.withValues(alpha: .18),
                              ],
                              stops: const [0, .62, 1],
                            ),
                            border: Border.all(
                              color: context.lumen.glassBorder.withValues(
                                alpha: .9,
                              ),
                              width: 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: color.withValues(alpha: .12),
                                blurRadius: side * .08,
                                spreadRadius: side * .008,
                              ),
                            ],
                          ),
                          child: CustomPaint(
                            size: Size.square(side * .60),
                            painter: _StarSandPainter(
                              accent: color,
                              sand: widget.state.phase == TimerPhase.focus
                                  ? context.lumen.ambientSand
                                  : context.lumen.ambientMist,
                              progress: widget.state.progressAt(widget.now()),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!digitOnly)
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: WatchDialPainter(
                            state: widget.state,
                            frame: _frame,
                            accent: color,
                            foreground: context.fg,
                            numeralColor: context.muted,
                            thick: widget.ringStyle == 'thick',
                            editing: _previewMinutes != null,
                          ),
                        ),
                      ),
                    ),
                  ExcludeSemantics(
                    child: SizedBox.square(
                      key: const ValueKey('timer-dial-center-content'),
                      dimension: contentWidth,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _digitBackdrop(
                          context,
                          side,
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!widget.immersive) ...[
                                SizedBox(
                                  width: side * (digitOnly ? .70 : .48),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      title,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall!
                                          .copyWith(
                                            color: context.muted,
                                            fontSize: (side * .044).clamp(
                                              12,
                                              16,
                                            ),
                                            fontWeight: FontWeight.w400,
                                            fontFamily: 'LumenSerif',
                                            fontFamilyFallback: const [
                                              'Noto Serif CJK SC',
                                              'Noto Serif SC',
                                              'Source Han Serif SC',
                                              'SimSun',
                                              'serif',
                                            ],
                                          ),
                                    ),
                                  ),
                                ),
                                SizedBox(height: side * .025),
                              ],
                              SizedBox(
                                width: contentWidth,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: _ClockDigits(
                                    value: time,
                                    style: TextStyle(
                                      fontFamily: family,
                                      fontSize: widget.immersive
                                          ? digits * 1.65
                                          : digits,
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
                                SizedBox(height: side * .03),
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
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall!
                                          .copyWith(
                                            color: context.muted,
                                            fontSize: (side * .044).clamp(
                                              12,
                                              14,
                                            ),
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
                                  style: TextStyle(
                                    color: labelColor,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ],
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
      },
    );
  }

  Widget _digitBackdrop(BuildContext context, double side, Widget child) {
    if (!widget.overPhoto || widget.ringStyle != 'digits') return child;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: side * .055,
        vertical: side * .045,
      ),
      decoration: BoxDecoration(
        color: context.lumen.glass,
        borderRadius: BorderRadius.circular(28),
      ),
      child: child,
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

class _StarSandPainter extends CustomPainter {
  const _StarSandPainter({
    required this.accent,
    required this.sand,
    required this.progress,
  });
  final Color accent;
  final Color sand;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final unit = size.shortestSide;
    final outline = Paint()
      ..color = accent.withValues(alpha: .24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.1, unit * .006)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final top = center.dy - unit * .16;
    final bottom = center.dy + unit * .16;
    final neckTop = center.dy - unit * .018;
    final neckBottom = center.dy + unit * .018;
    final half = unit * .10;
    final path = Path()
      ..moveTo(center.dx - half, top)
      ..lineTo(center.dx + half, top)
      ..lineTo(center.dx + unit * .022, neckTop)
      ..lineTo(center.dx - unit * .022, neckBottom)
      ..lineTo(center.dx + half, bottom)
      ..lineTo(center.dx - half, bottom)
      ..lineTo(center.dx - unit * .022, neckBottom)
      ..lineTo(center.dx + unit * .022, neckTop)
      ..close();
    canvas.drawPath(path, outline);
    final amount = progress.clamp(0.0, 1.0);
    if (amount > 0) {
      final sandPath = Path()
        ..moveTo(center.dx, bottom - unit * .015)
        ..lineTo(
          center.dx - unit * (.012 + .072 * amount),
          bottom - unit * .12 * amount,
        )
        ..quadraticBezierTo(
          center.dx,
          bottom - unit * (.10 * amount + .025),
          center.dx + unit * (.012 + .072 * amount),
          bottom - unit * .12 * amount,
        )
        ..close();
      canvas.drawPath(
        sandPath,
        Paint()..color = sand.withValues(alpha: .30 + .14 * amount),
      );
    }
    final grains = Paint()..color = sand.withValues(alpha: .42);
    final grainRows = (amount * 4).ceil();
    for (var row = 0; row < grainRows; row++) {
      final y = bottom - unit * (.03 + row * .018);
      final width = unit * (.014 + row * .014);
      for (var dot = 0; dot <= row; dot++) {
        final x = center.dx - width / 2 + width * dot / math.max(row, 1);
        canvas.drawCircle(Offset(x, y), unit * .006, grains);
      }
    }
    final dust = Paint()..color = accent.withValues(alpha: .22);
    for (final point in [
      Offset(center.dx - unit * .24, center.dy - unit * .12),
      Offset(center.dx + unit * .22, center.dy - unit * .20),
      Offset(center.dx + unit * .27, center.dy + unit * .08),
      Offset(center.dx - unit * .20, center.dy + unit * .22),
    ]) {
      canvas.drawCircle(point, unit * .008, dust);
    }
  }

  @override
  bool shouldRepaint(_StarSandPainter oldDelegate) =>
      accent != oldDelegate.accent ||
      sand != oldDelegate.sand ||
      progress != oldDelegate.progress;
}

class WatchDialPainter extends CustomPainter {
  WatchDialPainter({
    required this.state,
    required this.frame,
    required this.accent,
    required this.foreground,
    required this.numeralColor,
    this.thick = false,
    this.editing = false,
  }) : super(repaint: frame);

  final TimerState state;
  final ValueNotifier<DateTime> frame;
  final Color accent;
  final Color foreground;
  final Color numeralColor;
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
      ..strokeWidth = thick ? 9 : 5.5;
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
        ..strokeWidth = thick ? 9 : 5.5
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
    if (size.shortestSide < 270) return;
    for (final entry in {0: '00', 15: '15', 30: '30', 45: '45'}.entries) {
      final angle = entry.key * math.pi * 2 / 60 - math.pi / 2;
      final text = TextPainter(
        text: TextSpan(
          text: entry.value,
          style: TextStyle(
            color: numeralColor,
            fontSize: 10,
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
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(WatchDialPainter oldDelegate) =>
      oldDelegate.state != state ||
      oldDelegate.accent != accent ||
      oldDelegate.foreground != foreground ||
      oldDelegate.numeralColor != numeralColor ||
      oldDelegate.thick != thick ||
      oldDelegate.editing != editing;
}
