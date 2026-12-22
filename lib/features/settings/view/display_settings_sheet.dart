import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/ui.dart';
import '../widgets/settings_controls.dart';
import 'android_timer_display_settings.dart';

class DisplaySettingsSheet extends ConsumerStatefulWidget {
  const DisplaySettingsSheet({super.key});

  @override
  ConsumerState<DisplaySettingsSheet> createState() =>
      _DisplaySettingsSheetState();
}

class _DisplaySettingsSheetState extends ConsumerState<DisplaySettingsSheet> {
  String? _error;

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

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final glassEnabled = settings.glassQuality != GlassQuality.off;
    return SettingsSheetLayout(
      title: context.l10n.copy07b7d7a07a,
      subtitle: context.l10n.copya5cdd9b1f6,
      children: [
        GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  settings.showSeconds ? '24:58' : '25',
                  style: TextStyle(
                    color: context.fg,
                    fontSize: 68,
                    height: 1.1,
                    fontWeight: settings.fontStyle == 'dial'
                        ? FontWeight.w200
                        : FontWeight.w400,
                    fontFamily: switch (settings.fontStyle) {
                      'mono' => 'monospace',
                      'serif' => 'LumenSerif',
                      _ => null,
                    },
                    fontFamilyFallback: settings.fontStyle == 'serif'
                        ? const [
                            'Noto Serif CJK SC',
                            'Noto Serif SC',
                            'Source Han Serif SC',
                            'SimSun',
                            'serif',
                          ]
                        : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.copyb17c71d5e1,
                style: TextStyle(
                  color: context.muted,
                  fontSize: 10,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ),
        AndroidTimerDisplaySettings(
          value: settings.androidTimerDisplay,
          onChanged: (value) => _update(
            (s) => s.copyWith(
              androidTimerDisplay: value,
              androidTimerDisplayChosen: true,
            ),
          ),
        ),
        SettingsGroupLabel(context.l10n.copy28c51c9844),
        SettingsChoices<String>(
          value: settings.fontStyle,
          choices: {
            'system': context.l10n.copy5b103db0e0,
            'dial': context.l10n.copy713f4d9fa1,
            'mono': context.l10n.copyfdf1e0b02b,
            'serif': context.l10n.copy0962f24fd7,
          },
          onChanged: (value) => _update((s) => s.copyWith(fontStyle: value)),
        ),
        SettingsGroupLabel(context.l10n.copyc67e561fed),
        SettingsChoices<String>(
          value: settings.ringStyle,
          choices: {
            'thin': context.l10n.copyc7da8bd1b0,
            'thick': context.l10n.copy2a00ccc0d6,
            'digits': context.l10n.copy93225cb570,
            'flip': context.l10n.copya5efd0d8d0,
          },
          onChanged: (value) => _update((s) => s.copyWith(ringStyle: value)),
        ),
        const SizedBox(height: 12),
        SettingsToggle(
          title: context.l10n.copy57cb6d1bf5,
          value: settings.showSeconds,
          onChanged: (value) => _update((s) => s.copyWith(showSeconds: value)),
        ),
        SettingsToggle(
          title: context.l10n.copy1e447cde37,
          subtitle: context.l10n.copy2595ead835,
          value: settings.immersiveWakelock,
          onChanged: (value) =>
              _update((s) => s.copyWith(immersiveWakelock: value)),
        ),
        SettingsGroupLabel(context.t('主题模式', 'Theme mode')),
        SettingsChoices<ThemeMode>(
          value: settings.themeMode,
          choices: {
            ThemeMode.system: context.l10n.copy1f436457c6,
            ThemeMode.light: context.l10n.copyedd20386ac,
            ThemeMode.dark: context.l10n.copy15d090811c,
          },
          onChanged: (value) => _update((s) => s.copyWith(themeMode: value)),
        ),
        SettingsGroupLabel(context.t('液态玻璃质量', 'Liquid glass quality')),
        SettingsChoices<GlassQuality>(
          value: settings.glassQuality,
          choices: {
            GlassQuality.off: context.t('关闭', 'Off'),
            GlassQuality.standard: context.t('标准', 'Standard'),
            GlassQuality.ultra: context.t('超高', 'Ultra'),
          },
          onChanged: (value) => _update((s) => s.copyWith(glassQuality: value)),
        ),
        SettingsGroupLabel(context.t('液态玻璃强度', 'Liquid glass strength')),
        Row(
          children: [
            Expanded(
              child: Slider(
                value: settings.glassStrength,
                min: .2,
                max: 1,
                divisions: 16,
                label: '${(settings.glassStrength * 100).round()}%',
                onChanged: glassEnabled
                    ? (value) =>
                          _update((s) => s.copyWith(glassStrength: value))
                    : null,
              ),
            ),
            SizedBox(
              width: 46,
              child: Text(
                '${(settings.glassStrength * 100).round()}%',
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: glassEnabled
                      ? context.muted
                      : Theme.of(context).disabledColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        SettingsGroupLabel(context.l10n.copy310f459270),
        SettingsChoices<String?>(
          value: settings.locale,
          choices: {
            null: context.l10n.copy1f436457c6,
            'zh': '简体中文',
            'en': 'English',
          },
          onChanged: (value) => _update((s) => s.copyWith(locale: value)),
        ),
        if (_error != null) SettingsMessage(_error!, error: true),
      ],
    );
  }
}
