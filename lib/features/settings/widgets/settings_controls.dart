import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/ui.dart';

/// Shared, adaptive controls for the settings bottom sheets.
class SettingsSheetLayout extends StatelessWidget {
  const SettingsSheetLayout({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .88,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: context.fg,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.l10n.copyfbd8cee012,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: context.muted),
                    ),
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    subtitle!,
                    style: TextStyle(color: context.muted, height: 1.5),
                  ),
                ],
                const SizedBox(height: 24),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsGroupLabel extends StatelessWidget {
  const SettingsGroupLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 12),
    child: Text(
      label,
      style: TextStyle(
        color: context.muted,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: .7,
      ),
    ),
  );
}

class SettingsToggle extends StatelessWidget {
  const SettingsToggle({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(color: context.fg, fontSize: 15)),
              if (subtitle != null) ...[
                const SizedBox(height: 5),
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: context.muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        Switch.adaptive(
          value: value,
          activeTrackColor: context.accent,
          onChanged: (next) {
            HapticFeedback.selectionClick();
            onChanged(next);
          },
        ),
      ],
    ),
  );
}

/// Keeps slider movement local and commits once when the gesture ends.
class SettingsSlider extends StatefulWidget {
  const SettingsSlider({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.valueLabel,
    required this.onChanged,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double) valueLabel;
  final ValueChanged<double> onChanged;

  @override
  State<SettingsSlider> createState() => _SettingsSliderState();
}

class _SettingsSliderState extends State<SettingsSlider> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final value = (_dragValue ?? widget.value).clamp(widget.min, widget.max);
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: TextStyle(color: context.fg, fontSize: 15),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                widget.valueLabel(value),
                style: TextStyle(
                  color: context.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Slider(
            value: value,
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            label: widget.valueLabel(value),
            activeColor: context.accent,
            inactiveColor: context.muted.withValues(alpha: .2),
            onChanged: (next) {
              if (_dragValue?.round() != next.round()) {
                HapticFeedback.selectionClick();
              }
              setState(() => _dragValue = next);
            },
            onChangeEnd: (next) {
              widget.onChanged(next);
              setState(() => _dragValue = null);
            },
          ),
        ],
      ),
    );
  }
}

class SettingsChoices<T> extends StatelessWidget {
  const SettingsChoices({
    super.key,
    required this.value,
    required this.choices,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> choices;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final entry in choices.entries)
        ChoiceChip(
          label: Text(entry.value),
          selected: value == entry.key,
          showCheckmark: false,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          labelStyle: TextStyle(
            color: value == entry.key ? context.accent : context.fg,
            fontWeight: value == entry.key ? FontWeight.w600 : FontWeight.w400,
          ),
          selectedColor: context.accent.withValues(alpha: .16),
          backgroundColor: context.fg.withValues(alpha: .04),
          side: BorderSide(
            color: value == entry.key
                ? context.accent.withValues(alpha: .5)
                : context.muted.withValues(alpha: .14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          onSelected: (selected) {
            if (selected) {
              HapticFeedback.selectionClick();
              onChanged(entry.key);
            }
          },
        ),
    ],
  );
}

class SettingsMessage extends StatelessWidget {
  const SettingsMessage(this.message, {super.key, this.error = false});

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
          size: 18,
          color: error ? Theme.of(context).colorScheme.error : context.muted,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              color: error
                  ? Theme.of(context).colorScheme.error
                  : context.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ),
      ],
    ),
  );
}
