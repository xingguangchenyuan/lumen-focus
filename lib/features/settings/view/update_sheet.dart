import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui.dart';
import '../providers/update_provider.dart';
import '../widgets/settings_controls.dart';

/// In-app update sheet. Every state is reachable without blocking the app: a
/// failed check only ever shows a quiet message inside this sheet.
class UpdateSheet extends ConsumerStatefulWidget {
  const UpdateSheet({super.key});

  @override
  ConsumerState<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends ConsumerState<UpdateSheet>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(updateProvider).installPermissionMissing) {
        unawaited(ref.read(updateProvider.notifier).refreshInstallPermission());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(updateProvider.notifier).refreshInstallPermission());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(updateProvider);
    final controller = ref.read(updateProvider.notifier);
    final manifest = state.manifest;

    return SettingsSheetLayout(
      title: context.l10n.updateSheetTitle,
      subtitle: context.l10n.updateSheetSubtitle,
      children: [
        switch (state.phase) {
          UpdatePhase.checking => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          ),
          UpdatePhase.upToDate => SettingsMessage(context.l10n.updateUpToDate),
          UpdatePhase.downloading => _Downloading(
            progress: state.progress,
            onCancel: controller.cancelDownload,
          ),
          UpdatePhase.ready => _Ready(
            onInstall: controller.install,
            permissionMissing: state.installPermissionMissing,
            errorText: state.errorCode == null
                ? null
                : _errorText(context, state.errorCode),
          ),
          _ => const SizedBox.shrink(),
        },
        if (manifest != null && !state.busy) ...[
          SettingsGroupLabel(
            context.l10n.updateVersionLabel(manifest.versionName),
          ),
          if (manifest.notes.isNotEmpty)
            for (final note in manifest.notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7, right: 10),
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: context.accent,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        note,
                        style: TextStyle(
                          color: context.fg,
                          fontSize: 13,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
        if (state.errorCode == 'update_cancelled')
          SettingsMessage(context.t('下载已取消', 'Download cancelled')),
        if (state.phase == UpdatePhase.available)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(
                  onPressed: controller.download,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(context.l10n.updateDownload),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: controller.reset,
                      child: Text(context.l10n.updateLater),
                    ),
                    if (!(manifest?.mandatory ?? false))
                      TextButton(
                        onPressed: controller.skip,
                        child: Text(context.l10n.updateSkipVersion),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (state.phase == UpdatePhase.failed) ...[
          SettingsMessage(_errorText(context, state.errorCode), error: true),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonal(
              onPressed: controller.retry,
              child: Text(context.l10n.updateRetry),
            ),
          ),
        ],
        if (state.phase == UpdatePhase.available &&
            (manifest?.mandatory ?? false))
          SettingsMessage(context.l10n.updateMandatoryHint),
      ],
    );
  }

  static String _errorText(BuildContext context, String? code) =>
      switch (code) {
        'update_not_configured' => context.l10n.updateErrorNotConfigured,
        'update_timeout' => context.l10n.updateErrorTimeout,
        'update_network' => context.l10n.updateErrorNetwork,
        'update_checksum' => context.l10n.updateErrorChecksum,
        'update_package_too_large' => context.l10n.updateErrorTooLarge,
        'update_install_permission' =>
          context.l10n.updateErrorInstallPermission,
        'update_install_failed' => context.l10n.updateErrorInstall,
        _ => context.l10n.updateErrorGeneric,
      };
}

class _Downloading extends StatelessWidget {
  const _Downloading({required this.progress, required this.onCancel});
  final double progress;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progress <= 0 ? null : progress,
            minHeight: 8,
            color: context.accent,
            backgroundColor: context.muted.withValues(alpha: .2),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${(progress * 100).round()}%',
          style: TextStyle(color: context.muted, fontSize: 12),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: onCancel,
          child: Text(context.t('取消下载', 'Cancel download')),
        ),
      ],
    ),
  );
}

class _Ready extends StatelessWidget {
  const _Ready({
    required this.onInstall,
    required this.permissionMissing,
    this.errorText,
  });
  final VoidCallback onInstall;
  final bool permissionMissing;
  final String? errorText;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (errorText != null) SettingsMessage(errorText!, error: true),
        FilledButton(
          onPressed: onInstall,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              permissionMissing
                  ? context.l10n.updateOpenSettings
                  : context.l10n.updateInstall,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          context.l10n.updateInstallHint,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.muted, fontSize: 11, height: 1.5),
        ),
      ],
    ),
  );
}
