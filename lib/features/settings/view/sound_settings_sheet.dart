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
  String? _previewing;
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
    if (state == AppLifecycleState.resumed && !_requesting && !_checking) {
      _refreshPermissions();
    }
  }

  Future<void> _refreshPermissions() async {
    if (!_checking) setState(() => _checking = true);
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
    if (_requesting || _checking) return;
    setState(() => _requesting = true);
    try {
      final gateway = ref.read(remindersProvider);
      if (exact) {
        await gateway.requestExactAlarms();
      } else {
        await gateway.requestPermissions();
      }
      if (mounted) await _refreshPermissions();
    } catch (_) {
      if (mounted) {
        setState(() => _permissionError = context.l10n.copy3c62e29800);
      }
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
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

  Future<void> _preview(String sound) async {
    if (_previewing != null) return;
    setState(() => _previewing = sound);
    try {
      await ref.read(soundProvider.notifier).playAlert(sound);
      if (!mounted) return;
      _error = ref.read(soundProvider).error == null
          ? null
          : context.l10n.copy1b0a96d3d0;
    } catch (_) {
      if (mounted) _error = context.l10n.copy1b0a96d3d0;
    } finally {
      if (mounted) setState(() => _previewing = null);
    }
  }

  Widget _alertChoice(String id, String label, {required bool selected}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        selected: selected,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                checked: selected,
                inMutuallyExclusiveGroup: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: selected
                      ? null
                      : () {
                          context.haptics.selectionClick();
                          _update((s) => s.copyWith(alertSound: id));
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          size: 21,
                          color: selected ? context.accentText : context.muted,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              color: selected ? context.accentText : context.fg,
                              fontWeight: selected ? FontWeight.w600 : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: context.l10n.messagefdf42f3c(label),
              onPressed: _previewing == null ? () => _preview(id) : null,
              color: context.accentText,
              icon: _previewing == id
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _permissionRow(
    BuildContext context,
    String title,
    bool? status, {
    required bool supported,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Icon(
          status == true
              ? Icons.check_circle_outline_rounded
              : Icons.notifications_none_rounded,
          color: status == true ? context.accentText : context.muted,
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
              color: status == true ? context.accentText : context.muted,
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
    final permissionsBusy = _checking || _requesting;
    final alerts = <String, String>{
      'bell': context.l10n.copy836a2e3008,
      'chime': context.l10n.copy7544e05d30,
      'bowl': context.l10n.copy660b629e13,
    };
    return SettingsSheetLayout(
      title: context.l10n.copyf480cc991d,
      error: _error,
      subtitle: context.l10n.copy938b32d355,
      children: [
        SettingsGroupLabel(context.l10n.copy37429cd9f6),
        for (final alert in alerts.entries)
          _alertChoice(
            alert.key,
            alert.value,
            selected: settings.alertSound == alert.key,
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
            if (!_checking &&
                _notificationsSupported &&
                _notifications == false)
              FilledButton.tonal(
                onPressed: permissionsBusy ? null : () => _request(),
                child: Text(context.l10n.copy9016edf1e5),
              ),
            if (!_checking && _exactAlarmsSupported && _exactAlarms == false)
              OutlinedButton(
                onPressed: permissionsBusy ? null : () => _request(exact: true),
                child: Text(context.l10n.copy6a0e19b7e1),
              ),
            TextButton.icon(
              onPressed: permissionsBusy || !_notificationsSupported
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
            if (_permissionError != null && _notifications == null)
              TextButton.icon(
                onPressed: permissionsBusy ? null : _refreshPermissions,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(context.l10n.copy2cd6945de5),
              ),
          ],
        ),
        if (_permissionError != null)
          SettingsMessage(_permissionError!, error: true),
      ],
    );
  }
}
