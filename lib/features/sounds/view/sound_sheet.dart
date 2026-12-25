import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/ui.dart';
import '../../settings/widgets/settings_controls.dart';
import '../providers/sound_provider.dart';

Future<void> showSoundSheet(BuildContext context) async {
  await showGlassSheet<void>(context, builder: (_) => const SoundSheet());
}

class SoundSheet extends ConsumerStatefulWidget {
  const SoundSheet({super.key});

  @override
  ConsumerState<SoundSheet> createState() => _SoundSheetState();
}

class _SoundSheetState extends ConsumerState<SoundSheet> {
  SoundMixPreset? _deleted;
  bool _saveFailed = false;
  bool _changingScene = false;

  bool _canRestore(SoundMixPreset preset, List<SoundMixPreset> presets) =>
      presets.length < 6 &&
      !presets.any(
        (item) =>
            item.id == preset.id ||
            item.name.toLowerCase() == preset.name.toLowerCase(),
      );

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final playback = ref.watch(soundProvider);
    final selectedCount = settings.noiseMix.values.where((v) => v > 0).length;
    final deleted = _deleted;
    final canUndo =
        deleted != null && _canRestore(deleted, settings.soundMixPresets);
    return SettingsSheetLayout(
      title: context.l10n.copyc91ab97d98,
      busy: _changingScene,
      error: _saveFailed ? context.l10n.copye51b5449e5 : null,
      subtitle: context.l10n.copye3acd139ca,
      children: [
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              _SoundMark(active: playback.isPlaying),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playback.loading
                          ? context.l10n.copy868dab5560
                          : playback.isPlaying
                          ? context.l10n.copy0d71142956
                          : context.l10n.copyd65d2fcf09,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$selectedCount ${context.t('种声音', selectedCount == 1 ? 'sound selected' : 'sounds selected')}',
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                  ],
                ),
              ),
              if (playback.loading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        if (playback.error != null)
          Row(
            children: [
              Expanded(
                child: SettingsMessage(
                  context.l10n.copyaedaa152e2,
                  error: true,
                ),
              ),
              TextButton(
                onPressed: () =>
                    ref.read(soundProvider.notifier).syncPlayback(false),
                child: Text(context.l10n.copy2cd6945de5),
              ),
            ],
          ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 2,
          children: [
            Text(
              context.t('声音场景', 'Sound scenes'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            TextButton.icon(
              onPressed: _changingScene || selectedCount == 0
                  ? null
                  : () => showGlassSheet<void>(
                      context,
                      builder: (_) => const _SoundMixNameSheet(),
                    ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(context.t('保存当前混音', 'Save current mix')),
            ),
          ],
        ),
        if (settings.soundMixPresets.isEmpty && !canUndo)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              selectedCount == 0
                  ? context.t(
                      '先选几种声音，就能保存成一键切换的场景。',
                      'Select sounds to save a one-tap scene.',
                    )
                  : context.t(
                      '保存后可随时一键切换这组声音。',
                      'Save this mix to switch back to it anytime.',
                    ),
              style: TextStyle(color: context.muted, fontSize: 12),
            ),
          ),
        if (settings.soundMixPresets.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final preset in settings.soundMixPresets)
                  InputChip(
                    label: Text(
                      preset.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    showCheckmark: true,
                    selected: _sameMix(settings.noiseMix, preset.mix),
                    onPressed: () => _applyScene(preset),
                    onDeleted: _changingScene
                        ? null
                        : () => _changeScene(preset),
                    deleteButtonTooltipMessage: context.t(
                      '删除声音场景',
                      'Delete sound scene',
                    ),
                  ),
              ],
            ),
          ),
        if (canUndo)
          SettingsUndo(
            message: context.t(
              '已删除“${deleted.name}”',
              'Deleted “${deleted.name}”',
            ),
            onUndo: _changingScene
                ? null
                : () => _changeScene(deleted, restore: true),
          ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            final textSize = MediaQuery.textScalerOf(context).scale(14);
            final columns =
                ((constraints.maxWidth + 10) / (textSize * 7.5 + 20))
                    .floor()
                    .clamp(1, 3);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: soundscapes.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisExtent: 108 + 3.2 * textSize,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemBuilder: (context, index) {
                final sound = soundscapes[index];
                final volume = settings.noiseMix[sound.id] ?? 0;
                final active = volume > 0;
                final label = context.t(sound.titleZh, sound.titleEn);
                return Semantics(
                  selected: active,
                  child: GlassCard(
                    selected: active,
                    padding: const EdgeInsets.fromLTRB(13, 10, 13, 6),
                    onTap: () =>
                        _setMix(sound.id, active ? 0 : .55, enable: !active),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              sound.icon,
                              size: 24,
                              color: active
                                  ? context.accentText
                                  : context.muted,
                            ),
                            const Spacer(),
                            if (active)
                              Icon(
                                Icons.check_circle_rounded,
                                color: context.accentText,
                                size: 18,
                              ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: active ? context.accentText : context.fg,
                          ),
                        ),
                        const SizedBox(height: 3),
                        SizedBox(
                          height: 33,
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 2,
                              showValueIndicator: ShowValueIndicator.onDrag,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 5,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 14,
                              ),
                            ),
                            child: Slider(
                              value: volume,
                              label: '${(volume * 100).round()}%',
                              semanticFormatterCallback: (v) =>
                                  '$label ${(v * 100).round()}%',
                              onChanged: active
                                  ? (v) => _setMix(sound.id, v.clamp(.01, 1))
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
        const SizedBox(height: 18),
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
          child: Column(
            children: [
              SettingsToggle(
                title: context.l10n.copycbd9a0d2be,
                subtitle: context.l10n.copy6e10536ea2,
                value: settings.whiteNoiseEnabled,
                onChanged: (enabled) => _update(
                  (s) => s.copyWith(
                    whiteNoiseEnabled: enabled,
                    noiseMix: enabled && s.noiseMix.values.every((v) => v <= 0)
                        ? {'rain': .55}
                        : s.noiseMix,
                  ),
                ),
              ),
              Row(
                children: [
                  Icon(
                    Icons.volume_down_rounded,
                    color: context.muted,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(context.l10n.copy3d0a4c2039)),
                  Text(
                    '${(settings.noiseVolume * 100).round()}%',
                    style: TextStyle(
                      color: context.accentText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Slider(
                value: settings.noiseVolume,
                semanticFormatterCallback: (v) =>
                    '${context.l10n.copy3d0a4c2039} ${(v * 100).round()}%',
                onChanged: (value) =>
                    _update((s) => s.copyWith(noiseVolume: value)),
              ),
              SettingsToggle(
                title: context.l10n.copyad6c984911,
                value: settings.noisePauseOnBreak,
                onChanged: (value) =>
                    _update((s) => s.copyWith(noisePauseOnBreak: value)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          context.l10n.copy0d5cc9f847,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final alert in soundAlerts)
              InputChip(
                label: Text(context.t(alert.titleZh, alert.titleEn)),
                selected: settings.alertSound == alert.id,
                showCheckmark: true,
                avatar: settings.alertSound == alert.id
                    ? null
                    : const Icon(Icons.play_arrow_rounded, size: 17),
                onPressed: () {
                  if (settings.alertSound != alert.id) {
                    context.haptics.selectionClick();
                    _update((s) => s.copyWith(alertSound: alert.id));
                  }
                  ref.read(soundProvider.notifier).playAlert(alert.id);
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        SettingsToggle(
          title: context.l10n.copy5c6ec670d7,
          value: settings.tickSound,
          onChanged: (value) => _update((s) => s.copyWith(tickSound: value)),
        ),
      ],
    );
  }

  Future<bool> _update(AppSettings Function(AppSettings) change) async {
    if (_saveFailed) setState(() => _saveFailed = false);
    try {
      await ref.read(settingsProvider.notifier).update(change);
      return true;
    } catch (_) {
      if (mounted) setState(() => _saveFailed = true);
      return false;
    }
  }

  void _setMix(String id, double level, {bool enable = false}) {
    _update(
      (s) => s.copyWith(
        noiseMix: {...s.noiseMix, id: level},
        whiteNoiseEnabled: enable || s.whiteNoiseEnabled,
      ),
    );
  }

  void _applyScene(SoundMixPreset preset) {
    context.haptics.selectionClick();
    _update(
      (s) => s.copyWith(
        noiseMix: preset.mix,
        whiteNoiseEnabled: preset.mix.values.any((value) => value > 0),
      ),
    );
  }

  Future<void> _changeScene(
    SoundMixPreset preset, {
    bool restore = false,
  }) async {
    if (_changingScene) return;
    setState(() => _changingScene = true);
    final saved = await _update((s) {
      if (restore && !_canRestore(preset, s.soundMixPresets)) {
        throw StateError('This scene can no longer be restored');
      }
      return s.copyWith(
        soundMixPresets: restore
            ? [...s.soundMixPresets, preset]
            : s.soundMixPresets.where((item) => item.id != preset.id).toList(),
      );
    });
    if (!mounted) return;
    setState(() {
      _changingScene = false;
      if (saved) _deleted = restore ? null : preset;
    });
  }

  bool _sameMix(Map<String, double> current, Map<String, double> saved) =>
      soundscapes.every(
        (sound) =>
            ((current[sound.id] ?? 0) - (saved[sound.id] ?? 0)).abs() < .005,
      );
}

class _SoundMixNameSheet extends ConsumerStatefulWidget {
  const _SoundMixNameSheet();

  @override
  ConsumerState<_SoundMixNameSheet> createState() => _SoundMixNameSheetState();
}

class _SoundMixNameSheetState extends ConsumerState<_SoundMixNameSheet>
    with LumenSaveState<_SoundMixNameSheet> {
  String _name = '';

  bool get _tooLong => _name.runes.length > SoundMixPreset.maxNameLength;

  int _sceneIndex(AppSettings settings, String name) => settings.soundMixPresets
      .indexWhere((preset) => preset.name.toLowerCase() == name.toLowerCase());

  void _submit() {
    final settings = ref.read(settingsProvider);
    final previous = _sceneIndex(settings, _name);
    final atLimit = previous < 0 && settings.soundMixPresets.length >= 6;
    if (_name.isEmpty ||
        _tooLong ||
        atLimit ||
        !settings.noiseMix.values.any((v) => v > 0)) {
      return;
    }
    final name = _name;
    final previousId = previous < 0
        ? null
        : settings.soundMixPresets[previous].id;
    final preset = SoundMixPreset(
      id: previousId ?? DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      name: name,
      mix: Map<String, double>.unmodifiable({
        for (final entry in settings.noiseMix.entries)
          if (entry.value > 0) entry.key: entry.value,
      }),
    );
    saveAndClose(
      () => ref.read(settingsProvider.notifier).update((current) {
        final presets = [...current.soundMixPresets];
        final index = _sceneIndex(current, name);
        final currentId = index < 0 ? null : presets[index].id;
        if (currentId != previousId || (index < 0 && presets.length >= 6)) {
          throw StateError('The available scenes changed');
        }
        if (index < 0) {
          presets.add(preset);
        } else {
          presets[index] = preset;
        }
        return current.copyWith(soundMixPresets: presets);
      }),
      errorMessage: context.l10n.copyf683661b87,
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final previous = _sceneIndex(settings, _name);
    final atLimit = previous < 0 && settings.soundMixPresets.length >= 6;
    final hasSounds = settings.noiseMix.values.any((v) => v > 0);
    final canSave = _name.isNotEmpty && !_tooLong && !atLimit && hasSounds;

    return SettingsSheetLayout(
      title: context.t('给这组声音起个名字', 'Name this sound scene'),
      busy: saving,
      children: [
        TextField(
          autofocus: true,
          enabled: !saving,
          maxLength: SoundMixPreset.maxNameLength,
          textInputAction: TextInputAction.done,
          onChanged: (value) {
            clearSaveError();
            setState(() => _name = value.trim());
          },
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: context.t('例如：雨夜阅读', 'For example: Rainy reading'),
            counterText:
                '${_name.runes.length}/${SoundMixPreset.maxNameLength}',
            errorText: _tooLong
                ? context.t('场景名称过长，请缩短。', 'Shorten the scene name.')
                : null,
          ),
        ),
        if (atLimit)
          SettingsMessage(
            context.t(
              '已保存 6 个场景。输入已有名称可更新场景，或先删除一个场景。',
              'Six scenes saved. Enter an existing name to update a scene or delete one first.',
            ),
            error: true,
          ),
        if (!hasSounds)
          SettingsMessage(
            context.t('请先选择声音。', 'Select sounds first.'),
            error: true,
          ),
        if (saveError != null) SettingsMessage(saveError!, error: true),
        const SizedBox(height: 12),
        LumenSaveButton(
          label: previous < 0
              ? context.t('保存场景', 'Save scene')
              : context.t('更新场景', 'Update scene'),
          saving: saving,
          onPressed: canSave ? _submit : null,
        ),
      ],
    );
  }
}

class _SoundMark extends StatelessWidget {
  const _SoundMark({required this.active});
  final bool active;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 33,
    height: 32,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final height in [10.0, 22.0, 30.0, 18.0, 10.0])
          Container(
            width: 3,
            height: active ? height : 4,
            decoration: BoxDecoration(
              color: active ? context.accentText : context.muted,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    ),
  );
}
