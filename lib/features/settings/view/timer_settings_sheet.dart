import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/timer_limits.dart';
import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../widgets/settings_controls.dart';

class TimerSettingsSheet extends ConsumerStatefulWidget {
  const TimerSettingsSheet({super.key});

  @override
  ConsumerState<TimerSettingsSheet> createState() => _TimerSettingsSheetState();
}

class _TimerSettingsSheetState extends ConsumerState<TimerSettingsSheet> {
  final _name = TextEditingController();
  bool _naming = false;
  bool _saving = false;
  bool _changingPreset = false;
  TimerPreset? _deleted;
  String? _draftId;

  bool get _busy => _saving || _changingPreset;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _update(AppSettings Function(AppSettings) change) async {
    if (_error != null) setState(() => _error = null);
    try {
      await ref.read(settingsProvider.notifier).update(change);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copye51b5449e5);
      }
    }
  }

  Future<void> _savePreset() async {
    if (_name.text.trim().isEmpty || _busy) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final settings = ref.read(settingsProvider);
    try {
      await ref
          .read(repositoryProvider)
          .savePreset(
            TimerPreset(
              id: _draftId ??= newId(),
              name: _name.text.trim(),
              focusMinutes: settings.focusMinutes,
              shortBreakMinutes: settings.shortBreakMinutes,
              longBreakMinutes: settings.longBreakMinutes,
              longBreakEvery: settings.longBreakEvery,
            ),
          );
      if (!mounted) return;
      context.haptics.mediumImpact();
      _draftId = null;
      _name.clear();
      setState(() {
        _naming = false;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copy9509694696);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePreset(TimerPreset preset, {bool restore = false}) async {
    if (_busy) return;
    setState(() {
      _changingPreset = true;
      _error = null;
    });
    final repository = ref.read(repositoryProvider);
    try {
      if (restore) {
        await repository.savePreset(preset);
      } else {
        await repository.deletePreset(preset.id);
      }
      if (!mounted) return;
      if (!restore) context.haptics.vibrate();
      setState(() => _deleted = restore ? null : preset);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = restore
              ? context.l10n.copy58315e59ab
              : context.l10n.copy2e1cf41c1c,
        );
      }
    } finally {
      if (mounted) setState(() => _changingPreset = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final presets = ref.watch(presetsProvider);
    final rhythm = (
      settings.focusMinutes,
      settings.shortBreakMinutes,
      settings.longBreakMinutes,
      settings.longBreakEvery,
    );
    (int, int, int, int) presetRhythm(TimerPreset preset) => (
      preset.focusMinutes,
      preset.shortBreakMinutes,
      preset.longBreakMinutes,
      preset.longBreakEvery,
    );
    void applyRhythm((int, int, int, int) value) {
      final (focus, shortBreak, longBreak, rounds) = value;
      _update(
        (s) => s.copyWith(
          focusMinutes: focus,
          shortBreakMinutes: shortBreak,
          longBreakMinutes: longBreak,
          longBreakEvery: rounds,
        ),
      );
    }

    return SettingsSheetLayout(
      busy: _busy,
      error: _naming ? null : _error,
      title: context.l10n.copy0ad5b990e9,
      subtitle: context.l10n.copy9ca27ae3f2,
      children: [
        FocusRhythm(
          focusMinutes: settings.focusMinutes,
          breakMinutes: settings.shortBreakMinutes,
          rounds: settings.longBreakEvery,
        ),
        SettingsGroupLabel(context.l10n.copy708c99b3ef),
        SettingsChoices<(int, int, int, int)>(
          choices: {
            (25, 5, 15, 4): '25 / 5',
            (50, 10, 20, 4): '50 / 10',
            (90, 20, 30, 2): '90 / 20',
          },
          value: rhythm,
          onChanged: _saving ? null : applyRhythm,
        ),
        SettingsSlider(
          title: context.l10n.copy6cadcf1b63,
          value: settings.focusMinutes.toDouble(),
          min: minTimerMinutes.toDouble(),
          max: maxFocusMinutes.toDouble(),
          divisions: maxFocusMinutes - minTimerMinutes,
          valueLabel: (value) =>
              context.l10n.messagea2451258((value.round()).toString()),
          onChanged: _saving
              ? null
              : (value) =>
                    _update((s) => s.copyWith(focusMinutes: value.round())),
        ),
        SettingsSlider(
          title: context.l10n.copya2de87bb3b,
          value: settings.shortBreakMinutes.toDouble(),
          min: 1,
          max: 60,
          divisions: 59,
          valueLabel: (value) =>
              context.l10n.messagea2451258((value.round()).toString()),
          onChanged: _saving
              ? null
              : (value) => _update(
                  (s) => s.copyWith(shortBreakMinutes: value.round()),
                ),
        ),
        SettingsSlider(
          title: context.l10n.copyc8fd541c14,
          value: settings.longBreakMinutes.toDouble(),
          min: 1,
          max: 120,
          divisions: 119,
          valueLabel: (value) =>
              context.l10n.messagea2451258((value.round()).toString()),
          onChanged: _saving
              ? null
              : (value) =>
                    _update((s) => s.copyWith(longBreakMinutes: value.round())),
        ),
        SettingsSlider(
          title: context.l10n.copy21c8e9a81c,
          value: settings.longBreakEvery.toDouble(),
          min: 1,
          max: 12,
          divisions: 11,
          valueLabel: (value) =>
              context.l10n.messageb73698fd((value.round()).toString()),
          onChanged: _saving
              ? null
              : (value) =>
                    _update((s) => s.copyWith(longBreakEvery: value.round())),
        ),
        if (presets.value?.isNotEmpty ?? false) ...[
          SettingsGroupLabel(context.l10n.copyb27e86fbb8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in presets.value!)
                InputChip(
                  label: Text(
                    '${preset.name}  ${preset.focusMinutes}/${preset.shortBreakMinutes}',
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 8,
                  ),
                  deleteButtonTooltipMessage: context.l10n.copy2b6330939f,
                  selected: rhythm == presetRhythm(preset),
                  onPressed: _saving
                      ? null
                      : () {
                          context.haptics.selectionClick();
                          applyRhythm(presetRhythm(preset));
                        },
                  onDeleted: _busy ? null : () => _changePreset(preset),
                ),
            ],
          ),
        ],
        if (_deleted case final deleted?)
          SettingsUndo(
            message: context.l10n.message75e9afaa(deleted.name),
            onUndo: _busy ? null : () => _changePreset(deleted, restore: true),
          ),
        if (presets.hasError)
          SettingsMessage(context.l10n.copycf5204e80a, error: true),
        if (_naming) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            enabled: !_saving,
            autofocus: true,
            maxLength: 32,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: context.l10n.copyd220332704,
              hintText: context.l10n.copy6299928dd9,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _savePreset(),
          ),
          if (_error != null) SettingsMessage(_error!, error: true),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _naming = false;
                        _draftId = null;
                        _name.clear();
                        _error = null;
                      }),
                child: Text(context.l10n.copyd94a8eaf28),
              ),
              LumenSaveButton(
                onPressed: _changingPreset || _name.text.trim().isEmpty
                    ? null
                    : _savePreset,
                saving: _saving,
                label: context.t('保存预设', 'Save preset'),
              ),
            ],
          ),
        ] else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _naming = true),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(context.l10n.copy6ca89dcf76),
            ),
          ),
        SettingsGroupLabel(context.l10n.copy3b97659d6d),
        SettingsToggle(
          title: context.l10n.copy2ed325863d,
          value: settings.autoStartBreak,
          onChanged: (value) =>
              _update((s) => s.copyWith(autoStartBreak: value)),
        ),
        SettingsToggle(
          title: context.l10n.copya94f6630ef,
          value: settings.autoStartFocus,
          onChanged: (value) =>
              _update((s) => s.copyWith(autoStartFocus: value)),
        ),
        SettingsToggle(
          title: context.l10n.copyf622a15fcb,
          subtitle: context.l10n.copyadbafc5f8c,
          value: settings.strictMode,
          onChanged: (value) => _update((s) => s.copyWith(strictMode: value)),
        ),
      ],
    );
  }
}

class FocusRhythm extends StatelessWidget {
  const FocusRhythm({
    super.key,
    required this.focusMinutes,
    required this.breakMinutes,
    required this.rounds,
  });

  final int focusMinutes;
  final int breakMinutes;
  final int rounds;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.messageb9bceb5b(
      (focusMinutes).toString(),
      (breakMinutes).toString(),
      (rounds).toString(),
    ),
    child: ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            runSpacing: LumenLayout.subtitleGap,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      focusMinutes.toString().padLeft(2, '0'),
                      style: TextStyle(
                        color: context.fg,
                        fontSize: 48,
                        height: 1.05,
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 10, bottom: 7),
                      child: Text(
                        '/ $breakMinutes',
                        style: TextStyle(color: context.muted, fontSize: 24),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Text(
                  context.l10n.copy4f210530eb,
                  style: TextStyle(
                    color: context.muted,
                    fontSize: 10,
                    letterSpacing: .4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: LumenLayout.cardGap),
          Row(
            children: [
              for (var i = 0; i < rounds.clamp(1, 12); i++) ...[
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        flex: focusMinutes.clamp(1, 180),
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: context.accent.withValues(
                              alpha: i == 0 ? 1 : .55,
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        flex: breakMinutes.clamp(1, 90),
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: context.fg.withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < rounds.clamp(1, 12) - 1) const SizedBox(width: 7),
              ],
            ],
          ),
          const SizedBox(height: LumenLayout.titleGap),
          Text(
            context.l10n.message478966a0((rounds).toString()),
            style: TextStyle(color: context.muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}
