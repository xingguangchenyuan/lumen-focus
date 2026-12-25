import 'package:material_ui/material_ui.dart';

import '../../../app/settings.dart';
import '../../../core/android_timer_display.dart';
import '../../../core/ui.dart';
import '../widgets/settings_controls.dart';

/// Android overlay preferences. Reading capabilities never requests permission.
class AndroidTimerDisplaySettings extends StatefulWidget {
  const AndroidTimerDisplaySettings({
    super.key,
    required this.value,
    required this.onChanged,
    this.embedded = false,
  });

  final AndroidTimerDisplayMode value;
  final ValueChanged<AndroidTimerDisplayMode> onChanged;

  /// Onboarding supplies its own heading and copy around this control.
  final bool embedded;

  @override
  State<AndroidTimerDisplaySettings> createState() =>
      _AndroidTimerDisplaySettingsState();
}

class _AndroidTimerDisplaySettingsState
    extends State<AndroidTimerDisplaySettings>
    with WidgetsBindingObserver {
  bool? _overlayAllowed;
  bool _checking = true;
  bool _openingSettings = false;
  bool _settingsOpenFailed = false;
  int _refreshGeneration = 0;

  @override
  void initState() {
    super.initState();
    if (AndroidTimerDisplay.supported) {
      WidgetsBinding.instance.addObserver(this);
      _refreshPermission();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermission();
  }

  Future<void> _refreshPermission() async {
    final generation = ++_refreshGeneration;
    setState(() => _checking = true);
    bool? allowed;
    try {
      allowed = await AndroidTimerDisplay.canDrawOverlays();
    } catch (_) {
      // A missing platform implementation or read failure is not a denial.
    }
    if (!mounted || generation != _refreshGeneration) return;
    setState(() {
      _overlayAllowed = allowed;
      _checking = false;
    });
  }

  Future<void> _openOverlaySettings() async {
    if (_openingSettings) return;
    setState(() {
      _openingSettings = true;
      _settingsOpenFailed = false;
    });
    try {
      await AndroidTimerDisplay.openOverlaySettings();
      if (mounted) await _refreshPermission();
    } catch (_) {
      if (mounted) setState(() => _settingsOpenFailed = true);
    } finally {
      if (mounted) setState(() => _openingSettings = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AndroidTimerDisplay.supported) return const SizedBox.shrink();
    final l10n = context.l10n;
    final enabled = widget.value != AndroidTimerDisplayMode.off;
    final status = _checking
        ? l10n.androidTimerDisplayChecking
        : switch (_overlayAllowed) {
            true => l10n.androidTimerDisplayAllowed,
            false => l10n.androidTimerDisplayPermissionNeeded,
            null => l10n.androidTimerDisplayUnknown,
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.embedded) ...[
          SettingsGroupLabel(l10n.androidTimerDisplayTitle),
        ],
        SettingsChoices<AndroidTimerDisplayMode>(
          value: widget.value,
          choices: {
            AndroidTimerDisplayMode.off: l10n.androidTimerDisplayOff,
            AndroidTimerDisplayMode.floating: l10n.androidTimerDisplayFloating,
            AndroidTimerDisplayMode.capsule: l10n.androidTimerDisplayCapsule,
          },
          onChanged: widget.onChanged,
        ),
        if (!widget.embedded)
          SettingsMessage(switch (widget.value) {
            AndroidTimerDisplayMode.off =>
              l10n.androidTimerDisplayOffDescription,
            AndroidTimerDisplayMode.floating =>
              l10n.androidTimerDisplayFloatingDescription,
            AndroidTimerDisplayMode.capsule =>
              l10n.androidTimerDisplayCapsuleDescription,
          }),
        if (enabled) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(
                  !_checking && _overlayAllowed == true
                      ? Icons.check_circle_outline_rounded
                      : Icons.layers_outlined,
                  color: !_checking && _overlayAllowed == true
                      ? context.accentText
                      : context.muted,
                  size: 21,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.androidTimerDisplayOverlayPermission,
                    style: TextStyle(color: context.fg),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    status,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: !_checking && _overlayAllowed == true
                          ? context.accentText
                          : context.muted,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!_checking && _overlayAllowed != true)
            SettingsMessage(
              _overlayAllowed == null
                  ? l10n.androidTimerDisplayPermissionReadError
                  : l10n.androidTimerDisplayPermissionHint,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _openingSettings ? null : _openOverlaySettings,
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(
                _overlayAllowed == true
                    ? l10n.androidTimerDisplayOpenSettings
                    : l10n.androidTimerDisplayGrantPermission,
              ),
            ),
          ),
          if (_settingsOpenFailed)
            SettingsMessage(
              l10n.androidTimerDisplaySettingsOpenError,
              error: true,
            ),
        ],
      ],
    );
  }
}
