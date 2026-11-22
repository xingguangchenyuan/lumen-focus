import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/reminders.dart';
import '../../../core/ui.dart';
import '../../sounds/providers/sound_provider.dart';
import '../../sounds/view/sound_sheet.dart';
import '../widgets/settings_controls.dart';

class SoundSettingsSheet extends ConsumerStatefulWidget {
  const SoundSettingsSheet({super.key});

  @override
  ConsumerState<SoundSettingsSheet> createState() => _SoundSettingsSheetState();
}

class _SoundSettingsSheetState extends ConsumerState<SoundSettingsSheet>
    with WidgetsBindingObserver {
  bool? _notifications;
  bool? _exactAlarms;
  bool _notificationsSupported = false;
  bool _exactAlarmsSupported = false;
  bool _checking = true;
  bool _requesting = false;
  String? _error;
  String? _permissionError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final reminders = ref.read(remindersProvider);
    _notificationsSupported = reminders.notificationsSupported;
    _exactAlarmsSupported = reminders.exactAlarmsSupported;
    _refreshPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    try {
      final permissions = await ref.read(remindersProvider).permissions();
      if (!mounted) return;
      setState(() {
        _notifications = permissions.notifications;
        _exactAlarms = permissions.exactAlarms;
        _permissionError = null;
        _checking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _notifications = null;
        _exactAlarms = null;
        _checking = false;
        _permissionError = context.l10n.copyafb24be9de;
      });
    }
  }

  Future<void> _request({bool exact = false}) async {
    if (_requesting) return;
    setState(() => _requesting = true);
    try {
      final gateway = ref.read(remindersProvider);
      if (exact) {
        await gateway.requestExactAlarms();
      } else {
        await gateway.requestPermissions();
      }
      await _refreshPermissions();
    } catch (_) {
      if (mounted) {
        setState(() => _permissionError = context.l10n.copy3c62e29800);
      }
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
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

  Future<void> _preview(String sound) async {
    try {
      await ref.read(soundProvider.notifier).playAlert(sound);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.copy1b0a96d3d0);
      }
    }
  }

  Widget _permissionRow(
    BuildContext context,
    String title,
    bool? status, {
    required bool supported,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(
              status == true
                  ? Icons.check_circle_outline_rounded
                  : Icons.notifications_none_rounded,
              color: status == true ? context.accent : context.muted,
              size: 21,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title, style: TextStyle(color: context.fg)),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                _checking
                    ? context.l10n.copy101fad399c
                    : !supported
                    ? context.l10n.copy049b837b6b
                    : status == null
                    ? context.l10n.permissionStatusUnknown
                    : status
                    ? context.l10n.copydc6b5060e8
                    : context.l10n.copyd65f371dd2,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: status == true ? context.accent : context.muted,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final alerts = <String, String>{
      'bell': context.l10n.copy836a2e3008,
      'chime': context.l10n.copy7544e05d30,
      'bowl': context.l10n.copy660b629e13,
    };
    return SettingsSheetLayout(
      title: context.l10n.copyf480cc991d,
      subtitle: context.l10n.copy938b32d355,
      children: [
        SettingsGroupLabel(context.l10n.copy37429cd9f6),
        for (final alert in alerts.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () =>
                          _update((s) => s.copyWith(alertSound: alert.key)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          children: [
                            Icon(
                              settings.alertSound == alert.key
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              size: 21,
                              color: settings.alertSound == alert.key
                                  ? context.accent
                                  : context.muted,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              alert.value,
                              style: TextStyle(color: context.fg),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.l10n.messagefdf42f3c((alert.value).toString()),
                    onPressed: () => _preview(alert.key),
                    icon: Icon(Icons.play_arrow_rounded, color: context.accent),
                  ),
                ],
              ),
            ),
          ),
        SettingsSlider(
          title: context.l10n.copyd9a31a45e0,
          value: settings.noiseVolume,
          min: 0,
          max: 1,
          divisions: 20,
          valueLabel: (value) => '${(value * 100).round()}%',
          onChanged: (value) => _update((s) => s.copyWith(noiseVolume: value)),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => showSoundSheet(context),
            icon: const Icon(Icons.graphic_eq_rounded, size: 18),
            label: Text(context.l10n.copy99fd45468a),
          ),
        ),
        SettingsToggle(
          title: context.l10n.copy43ff3c8c6c,
          value: settings.vibration,
          onChanged: (value) => _update((s) => s.copyWith(vibration: value)),
        ),
        SettingsToggle(
          title: context.l10n.copy6943971c22,
          subtitle: context.l10n.copyb4a4fc138e,
          value: settings.tickSound,
          onChanged: (value) => _update((s) => s.copyWith(tickSound: value)),
        ),
        SettingsGroupLabel(context.l10n.copy91992f037f),
        _permissionRow(
          context,
          context.l10n.copye0d1fbb42c,
          _notifications,
          supported: _notificationsSupported,
        ),
        _permissionRow(
          context,
          context.l10n.copyf4d4b5f5a7,
          _exactAlarms,
          supported: _exactAlarmsSupported,
        ),
        SettingsMessage(context.l10n.copy8d8f4e36ab),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!_checking && _notificationsSupported && _notifications == false)
              FilledButton.tonal(
                onPressed: _requesting ? null : () => _request(),
                child: Text(context.l10n.copy9016edf1e5),
              ),
            if (!_checking && _exactAlarmsSupported && _exactAlarms == false)
              OutlinedButton(
                onPressed: _requesting ? null : () => _request(exact: true),
                child: Text(context.l10n.copy6a0e19b7e1),
              ),
            TextButton.icon(
              onPressed: _requesting
                  ? null
                  : () async {
                      try {
                        await ref.read(remindersProvider).openSettings();
                      } catch (_) {
                        if (mounted) {
                          setState(
                            () =>
                                _permissionError = context.l10n.copybb29fcf4a1,
                          );
                        }
                      }
                    },
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(context.l10n.copy2d4e182e29),
            ),
          ],
        ),
        if (_permissionError != null)
          SettingsMessage(_permissionError!, error: true),
        if (_error != null) SettingsMessage(_error!, error: true),
      ],
    );
  }
}
