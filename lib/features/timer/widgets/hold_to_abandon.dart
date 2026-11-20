import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/ui.dart';

/// Deliberate one-second hold, with progress from the initial pointer down.
class HoldToAbandon extends StatefulWidget {
  const HoldToAbandon({
    super.key,
    required this.onConfirmed,
    this.enabled = true,
    this.vibration = true,
  });
  final VoidCallback onConfirmed;
  final bool enabled;
  final bool vibration;

  @override
  State<HoldToAbandon> createState() => _HoldToAbandonState();
}

class _HoldToAbandonState extends State<HoldToAbandon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold;
  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    _hold =
        AnimationController(vsync: this, duration: const Duration(seconds: 1))
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed && !_confirmed) {
              _confirmed = true;
              if (widget.vibration) HapticFeedback.vibrate();
              widget.onConfirmed();
            }
          });
  }

  void _cancel() {
    _hold.reset();
    _confirmed = false;
  }

  @override
  void didUpdateWidget(HoldToAbandon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _cancel();
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.enabled,
    label: context.l10n.copy988a9a8a8f,
    onLongPress: widget.enabled ? widget.onConfirmed : null,
    child: Tooltip(
      message: context.l10n.copyc5ac8e7481,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: widget.enabled
            ? (_) {
                _confirmed = false;
                _hold.forward(from: 0);
              }
            : null,
        onPointerUp: (_) => _cancel(),
        onPointerCancel: (_) => _cancel(),
        child: SizedBox(
          key: const Key('abandon-button'),
          width: 64,
          height: 76,
          child: AnimatedBuilder(
            animation: _hold,
            builder: (context, _) => Column(
              children: [
                SizedBox.square(
                  dimension: 48,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (_hold.value > 0)
                        Positioned.fill(
                          child: CircularProgressIndicator(
                            value: _hold.value,
                            strokeWidth: 2,
                            color: const Color(0xffffb4aa),
                            backgroundColor: context.fg.withValues(alpha: .1),
                          ),
                        ),
                      Icon(
                        Icons.close_rounded,
                        size: 22,
                        color: context.muted.withValues(
                          alpha: widget.enabled ? 1 : .35,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  context.l10n.copy99fddc203b,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: context.muted.withValues(
                      alpha: widget.enabled ? 1 : .35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
