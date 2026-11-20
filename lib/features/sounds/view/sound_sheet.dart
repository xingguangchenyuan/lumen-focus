import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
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
                      HapticFeedback.selectionClick();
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
                      HapticFeedback.selectionClick();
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
