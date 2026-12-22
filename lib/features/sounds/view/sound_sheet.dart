import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/ui.dart';
import '../providers/sound_provider.dart';

Future<void> showSoundSheet(BuildContext context) async {
  await showGlassSheet<void>(context, builder: (_) => const SoundSheet());
}

class SoundSheet extends ConsumerWidget {
  const SoundSheet({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final playback = ref.watch(soundProvider);
    final selectedCount = settings.noiseMix.values.where((v) => v > 0).length;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.copyc91ab97d98,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.copyfbd8cee012,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text(
              context.l10n.copye3acd139ca,
              style: TextStyle(color: context.muted),
            ),
            const SizedBox(height: 20),
            // This little waveform is a status mark, not a decorative animation.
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
                  onPressed: selectedCount == 0
                      ? null
                      : () => unawaited(_saveScene(context, ref)),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(context.t('保存当前混音', 'Save current mix')),
                ),
              ],
            ),
            if (settings.soundMixPresets.isEmpty)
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
                        label: Text(preset.name),
                        selected: _sameMix(settings.noiseMix, preset.mix),
                        onPressed: () => unawaited(_applyScene(ref, preset)),
                        onDeleted: () => _deleteScene(context, ref, preset),
                        deleteButtonTooltipMessage: context.t(
                          '删除声音场景',
                          'Delete sound scene',
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: soundscapes.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: MediaQuery.sizeOf(context).width > 650 ? 3 : 2,
                mainAxisExtent:
                    152 +
                    24 *
                        (MediaQuery.textScalerOf(context).scale(1) - 1).clamp(
                          0,
                          2,
                        ),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemBuilder: (context, index) {
                final sound = soundscapes[index];
                final volume = settings.noiseMix[sound.id] ?? 0;
                final active = volume > 0;
                final label = context.t(sound.titleZh, sound.titleEn);
                return Semantics(
                  label: label,
                  selected: active,
                  child: GlassCard(
                    padding: const EdgeInsets.fromLTRB(13, 10, 13, 6),
                    onTap: () {
                      context.haptics.selectionClick();
                      _setMix(ref, sound.id, active ? 0 : .55, enable: !active);
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              sound.icon,
                              size: 24,
                              color: active ? context.accent : context.muted,
                            ),
                            const Spacer(),
                            if (active)
                              Icon(
                                Icons.check_circle_rounded,
                                color: context.accent,
                                size: 18,
                              ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: context.fg,
                          ),
                        ),
                        const SizedBox(height: 3),
                        SizedBox(
                          height: 33,
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 2,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 5,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 14,
                              ),
                            ),
                            child: Slider(
                              value: volume,
                              semanticFormatterCallback: (v) =>
                                  '$label ${(v * 100).round()}%',
                              onChanged: active
                                  ? (v) =>
                                        _setMix(ref, sound.id, v.clamp(.01, 1))
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.l10n.copycbd9a0d2be),
                    subtitle: Text(
                      context.l10n.copy6e10536ea2,
                      style: TextStyle(color: context.muted, fontSize: 12),
                    ),
                    value: settings.whiteNoiseEnabled,
                    onChanged: (enabled) {
                      context.haptics.selectionClick();
                      unawaited(
                        ref
                            .read(settingsProvider.notifier)
                            .update(
                              (s) => s.copyWith(
                                whiteNoiseEnabled: enabled,
                                noiseMix:
                                    enabled &&
                                        s.noiseMix.values.every((v) => v <= 0)
                                    ? {'rain': .55}
                                    : s.noiseMix,
                              ),
                            ),
                      );
                    },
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
                        style: TextStyle(color: context.muted),
                      ),
                    ],
                  ),
                  Slider(
                    value: settings.noiseVolume,
                    semanticFormatterCallback: (v) =>
                        '${context.l10n.copy3d0a4c2039} ${(v * 100).round()}%',
                    onChanged: (v) => unawaited(
                      ref
                          .read(settingsProvider.notifier)
                          .update((s) => s.copyWith(noiseVolume: v)),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.l10n.copyad6c984911),
                    value: settings.noisePauseOnBreak,
                    onChanged: (v) => unawaited(
                      ref
                          .read(settingsProvider.notifier)
                          .update((s) => s.copyWith(noisePauseOnBreak: v)),
                    ),
                  ),
                ],
              ),
            ),
            if (playback.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: context.muted, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.l10n.copyaedaa152e2,
                        style: TextStyle(color: context.muted, fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          ref.read(soundProvider.notifier).syncPlayback(false),
                      child: Text(context.l10n.copy2cd6945de5),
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
                    avatar: const Icon(Icons.play_arrow_rounded, size: 17),
                    onPressed: () {
                      unawaited(
                        ref
                            .read(settingsProvider.notifier)
                            .update((s) => s.copyWith(alertSound: alert.id)),
                      );
                      unawaited(
                        ref.read(soundProvider.notifier).playAlert(alert.id),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.copy5c6ec670d7),
              value: settings.tickSound,
              onChanged: (v) => unawaited(
                ref
                    .read(settingsProvider.notifier)
                    .update((s) => s.copyWith(tickSound: v)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _setMix(WidgetRef ref, String id, double level, {bool enable = false}) {
    unawaited(
      ref
          .read(settingsProvider.notifier)
          .update(
            (s) => s.copyWith(
              noiseMix: {...s.noiseMix, id: level},
              whiteNoiseEnabled: enable ? true : s.whiteNoiseEnabled,
            ),
          ),
    );
  }

  Future<void> _saveScene(BuildContext context, WidgetRef ref) async {
    final name = await showGlassSheet<String>(
      context,
      builder: (_) => const _SoundMixNameSheet(),
    );
    final cleanName = name?.trim();
    if (cleanName == null || cleanName.isEmpty || !context.mounted) return;
    final settings = ref.read(settingsProvider);
    final mix = Map<String, double>.unmodifiable({
      for (final entry in settings.noiseMix.entries)
        if (entry.value > 0) entry.key: entry.value,
    });
    final sameName = settings.soundMixPresets.indexWhere(
      (preset) => preset.name.toLowerCase() == cleanName.toLowerCase(),
    );
    if (sameName < 0 && settings.soundMixPresets.length >= 6) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            context.t(
              '最多保存 6 个声音场景；请先删除一个场景。',
              'Up to six sound scenes can be saved. Delete one to add another.',
            ),
          ),
        ),
      );
      return;
    }
    final preset = SoundMixPreset(
      id: sameName < 0
          ? DateTime.now().microsecondsSinceEpoch.toRadixString(36)
          : settings.soundMixPresets[sameName].id,
      name: cleanName,
      mix: mix,
    );
    final next = [...settings.soundMixPresets];
    if (sameName < 0) {
      next.add(preset);
    } else {
      next[sameName] = preset;
    }
    await ref
        .read(settingsProvider.notifier)
        .update((current) => current.copyWith(soundMixPresets: next));
  }

  Future<void> _applyScene(WidgetRef ref, SoundMixPreset preset) async {
    await ref
        .read(settingsProvider.notifier)
        .update(
          (current) => current.copyWith(
            noiseMix: preset.mix,
            whiteNoiseEnabled: preset.mix.values.any((value) => value > 0),
          ),
        );
  }

  void _deleteScene(
    BuildContext context,
    WidgetRef ref,
    SoundMixPreset preset,
  ) {
    final current = ref.read(settingsProvider);
    final next = current.soundMixPresets
        .where((item) => item.id != preset.id)
        .toList(growable: false);
    unawaited(
      ref
          .read(settingsProvider.notifier)
          .update((settings) => settings.copyWith(soundMixPresets: next)),
    );
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          context.t('已删除“${preset.name}”', 'Deleted “${preset.name}”'),
        ),
        action: SnackBarAction(
          label: context.t('撤销', 'Undo'),
          onPressed: () {
            final latest = ref.read(settingsProvider);
            if (latest.soundMixPresets.length >= 6 ||
                latest.soundMixPresets.any((item) => item.id == preset.id)) {
              return;
            }
            unawaited(
              ref
                  .read(settingsProvider.notifier)
                  .update(
                    (settings) => settings.copyWith(
                      soundMixPresets: [...latest.soundMixPresets, preset],
                    ),
                  ),
            );
          },
        ),
      ),
    );
  }

  bool _sameMix(Map<String, double> current, Map<String, double> saved) =>
      soundscapes.every(
        (sound) =>
            ((current[sound.id] ?? 0) - (saved[sound.id] ?? 0)).abs() < .005,
      );
}

class _SoundMixNameSheet extends StatefulWidget {
  const _SoundMixNameSheet();

  @override
  State<_SoundMixNameSheet> createState() => _SoundMixNameSheetState();
}

class _SoundMixNameSheetState extends State<_SoundMixNameSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.t('给这组声音起个名字', 'Name this sound scene'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 40,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: context.t('例如：雨夜阅读', 'For example: Rainy reading'),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.t('取消', 'Cancel')),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _controller.text.trim().isEmpty ? null : _submit,
                child: Text(context.t('保存场景', 'Save scene')),
              ),
            ],
          ),
        ],
      ),
    ),
  );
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
              color: (active ? context.accent : context.muted).withValues(
                alpha: .9,
              ),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    ),
  );
}
