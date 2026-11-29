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
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _update(AppSettings Function(AppSettings) change) async {
    try {
      await ref.read(settingsProvider.notifier).update(change);
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copye51b5449e5);
      }
    }
  }

  Future<void> _savePreset() async {
    if (_name.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    final settings = ref.read(settingsProvider);
    try {
      await ref
          .read(repositoryProvider)
          .savePreset(
            TimerPreset(
              id: newId(),
              name: _name.text.trim(),
              focusMinutes: settings.focusMinutes,
              shortBreakMinutes: settings.shortBreakMinutes,
              longBreakMinutes: settings.longBreakMinutes,
              longBreakEvery: settings.longBreakEvery,
            ),
          );
      if (mounted) {
        context.haptics.mediumImpact();
      }
      if (!mounted) return;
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

  Future<void> _deletePreset(TimerPreset preset) async {
    final repository = ref.read(repositoryProvider);
    try {
      await repository.deletePreset(preset.id);
      if (mounted) {
        context.haptics.vibrate();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.message75e9afaa((preset.name).toString())),
          action: SnackBarAction(
            label: context.l10n.copy414c2063d5,
            onPressed: () async {
              try {
                await repository.savePreset(preset);
              } catch (_) {
                if (mounted) {
                  setState(() => _error = context.l10n.copy58315e59ab);
                }
              }
            },
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copy2e1cf41c1c);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final presets = ref.watch(presetsProvider);
    final builtins = <(String, int, int, int, int)>[
      ('25 / 5', 25, 5, 15, 4),
      ('50 / 10', 50, 10, 20, 4),
      ('90 / 20', 90, 20, 30, 2),
    ];
    return SettingsSheetLayout(
      title: context.l10n.copy0ad5b990e9,
      subtitle: context.l10n.copy9ca27ae3f2,
      children: [
        FocusRhythm(
          focusMinutes: settings.focusMinutes,
          breakMinutes: settings.shortBreakMinutes,
          rounds: settings.longBreakEvery,
        ),
        SettingsGroupLabel(context.l10n.copy708c99b3ef),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in builtins)
              ChoiceChip(
                label: Text(preset.$1),
                showCheckmark: false,
                selected:
                    settings.focusMinutes == preset.$2 &&
                    settings.shortBreakMinutes == preset.$3 &&
                    settings.longBreakMinutes == preset.$4 &&
                    settings.longBreakEvery == preset.$5,
                selectedColor: context.accent.withValues(alpha: .18),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onSelected: (_) {
                  context.haptics.selectionClick();
                  _update(
                    (s) => s.copyWith(
                      focusMinutes: preset.$2,
                      shortBreakMinutes: preset.$3,
                      longBreakMinutes: preset.$4,
                      longBreakEvery: preset.$5,
                    ),
                  );
                },
              ),
          ],
        ),
        SettingsSlider(
          title: context.l10n.copy6cadcf1b63,
          value: settings.focusMinutes.toDouble(),
          min: minTimerMinutes.toDouble(),
          max: maxFocusMinutes.toDouble(),
          divisions: maxFocusMinutes - minTimerMinutes,
          valueLabel: (value) =>
              context.l10n.messagea2451258((value.round()).toString()),
          onChanged: (value) =>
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
          onChanged: (value) =>
              _update((s) => s.copyWith(shortBreakMinutes: value.round())),
        ),
        SettingsSlider(
          title: context.l10n.copyc8fd541c14,
          value: settings.longBreakMinutes.toDouble(),
          min: 1,
          max: 120,
          divisions: 119,
          valueLabel: (value) =>
              context.l10n.messagea2451258((value.round()).toString()),
          onChanged: (value) =>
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
          onChanged: (value) =>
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
                  selected:
                      settings.focusMinutes == preset.focusMinutes &&
                      settings.shortBreakMinutes == preset.shortBreakMinutes &&
                      settings.longBreakMinutes == preset.longBreakMinutes &&
                      settings.longBreakEvery == preset.longBreakEvery,
                  onPressed: () {
                    context.haptics.selectionClick();
                    _update(
                      (s) => s.copyWith(
                        focusMinutes: preset.focusMinutes,
                        shortBreakMinutes: preset.shortBreakMinutes,
                        longBreakMinutes: preset.longBreakMinutes,
                        longBreakEvery: preset.longBreakEvery,
                      ),
                    );
                  },
                  onDeleted: () => _deletePreset(preset),
                ),
            ],
          ),
        ],
        if (presets.hasError)
          SettingsMessage(context.l10n.copycf5204e80a, error: true),
        if (_naming) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 32,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: context.l10n.copyd220332704,
              hintText: context.l10n.copy6299928dd9,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _savePreset(),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: _saving
                    ? null
                    : () => setState(() => _naming = false),
                child: Text(context.l10n.copyd94a8eaf28),
              ),
              FilledButton(
                onPressed: _saving || _name.text.trim().isEmpty
                    ? null
                    : _savePreset,
                child: Text(
                  context.t(
                    _saving ? '保存中…' : '保存预设',
                    _saving ? 'Saving…' : 'Save preset',
                  ),
                ),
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
        if (_error != null) SettingsMessage(_error!, error: true),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                padding: const EdgeInsets.fromLTRB(10, 0, 12, 7),
                child: Text(
                  '/ $breakMinutes',
                  style: TextStyle(color: context.muted, fontSize: 24),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Text(
                    context.l10n.copy4f210530eb,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: context.muted,
                      fontSize: 10,
                      letterSpacing: .4,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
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
          const SizedBox(height: 10),
          Text(
            context.l10n.message478966a0((rounds).toString()),
            style: TextStyle(color: context.muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}
