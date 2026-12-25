import 'package:material_ui/material_ui.dart';

import '../../../core/ui.dart';

/// Shared, adaptive controls for the settings bottom sheets.
class SettingsSheetLayout extends StatelessWidget {
  const SettingsSheetLayout({
    super.key,
    required this.title,
    this.subtitle,
    this.busy = false,
    this.error,
    required this.children,
  });

  final String title;
  final String? subtitle;
  final bool busy;
  final String? error;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 16, 6),
      child: LumenSheetHeader(title: title, busy: busy),
    );
    final message = error == null
        ? null
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: SettingsMessage(error!, error: true),
          );
    final body = Padding(
      key: const ValueKey('settings-sheet-body'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (subtitle != null)
            Text(
              subtitle!,
              style: TextStyle(color: context.muted, height: 1.5),
            ),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    );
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
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Scroll the header with the form when the keyboard leaves little room.
              final pinHeader =
                  constraints.maxHeight >=
                  MediaQuery.textScalerOf(context)
                      .scale(error == null ? 170 : 290);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pinHeader) ...[header, ?message],
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!pinHeader) ...[header, ?message],
                          body,
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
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
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile.adaptive(
    contentPadding: EdgeInsets.zero,
    enableFeedback: false,
    value: value,
    title: Text(
      title,
      style: TextStyle(
        color: onChanged == null ? context.muted : context.fg,
        fontSize: 15,
      ),
    ),
    subtitle: subtitle == null
        ? null
        : Text(
            subtitle!,
            style: TextStyle(color: context.muted, fontSize: 12, height: 1.4),
          ),
    onChanged: onChanged == null
        ? null
        : (next) {
            onChanged!(next);
            context.haptics.selectionClick();
          },
  );
}

/// Commits once per gesture, unless the value drives a live draft preview.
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
    this.livePreview = false,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double) valueLabel;
  final ValueChanged<double>? onChanged;
  final bool livePreview;

  @override
  State<SettingsSlider> createState() => _SettingsSliderState();
}

class _SettingsSliderState extends State<SettingsSlider> {
  double? _dragValue;

  @override
  void didUpdateWidget(SettingsSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onChanged == null) _dragValue = null;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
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
                  style: TextStyle(
                    color: enabled ? context.fg : context.muted,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                widget.valueLabel(value),
                style: TextStyle(
                  color: enabled ? context.accentText : context.muted,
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
            semanticFormatterCallback: widget.valueLabel,
            activeColor: context.accent,
            inactiveColor: context.muted.withValues(alpha: .2),
            onChanged: !enabled
                ? null
                : (next) {
                    if ((_dragValue ?? widget.value) != next) {
                      context.haptics.selectionClick();
                    }
                    if (widget.livePreview) {
                      widget.onChanged!(next);
                    } else {
                      setState(() => _dragValue = next);
                    }
                  },
            onChangeEnd: !enabled || widget.livePreview
                ? null
                : (next) {
                    widget.onChanged!(next);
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
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      void choose(T next) {
        context.haptics.selectionClick();
        onChanged!(next);
      }

      // A translated option can be longer than its equal-width segment.
      final style = Theme.of(context).textTheme.labelLarge!
          .copyWith(fontWeight: FontWeight.w600);
      final width = (constraints.maxWidth - 6) / choices.length - 16;
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      );
      final wrap = choices.values.any((label) {
        painter.text = TextSpan(text: label, style: style);
        painter.layout();
        return painter.width > width;
      });
      painter.dispose();
      if (wrap) {
        return Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final option in choices.entries)
              ChoiceChip(
                selected: option.key == value,
                label: Text(option.value),
                onSelected: onChanged == null
                    ? null
                    : (_) => choose(option.key),
              ),
          ],
        );
      }
      return LumenSegmentedControl<T>(
        segments: [
          for (final option in choices.entries)
            ButtonSegment(value: option.key, label: Text(option.value)),
        ],
        value: value,
        onChanged: onChanged == null ? null : choose,
      );
    },
  );
}

class SettingsUndo extends StatelessWidget {
  const SettingsUndo({super.key, required this.message, required this.onUndo});

  final String message;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          liveRegion: true,
          child: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ),
      TextButton(onPressed: onUndo, child: Text(context.l10n.copy414c2063d5)),
    ],
  );
}

class SettingsMessage extends StatelessWidget {
  const SettingsMessage(this.message, {super.key, this.error = false});

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: error,
    child: Padding(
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
    ),
  );
}
