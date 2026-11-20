import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ui.dart';
import '../features/settings/providers/backup_service.dart';

/// A failed compensation cannot leave an editable app on uncertain data.
/// Keep the router mounted, but remove pointer, focus and accessibility access.
class RecoveryGuard extends ConsumerWidget {
  const RecoveryGuard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RecoveryOverlay(
    blocked: ref.watch(backupRecoveryRequiredProvider),
    interactionBlocked: ref.watch(backupMutationInProgressProvider),
    onRetry: () => ref.read(backupServiceProvider).recoverPendingDataChange(),
    child: child,
  );
}

class RecoveryOverlay extends StatefulWidget {
  const RecoveryOverlay({
    super.key,
    required this.blocked,
    this.interactionBlocked,
    required this.onRetry,
    required this.child,
  });
  final bool blocked;
  final bool? interactionBlocked;
  final Future<void> Function() onRetry;
  final Widget child;

  @override
  State<RecoveryOverlay> createState() => _RecoveryOverlayState();
}

class _RecoveryOverlayState extends State<RecoveryOverlay> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _retry() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.onRetry();
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      IgnorePointer(
        ignoring: widget.interactionBlocked ?? widget.blocked,
        child: ExcludeFocus(
          excluding: widget.interactionBlocked ?? widget.blocked,
          child: ExcludeSemantics(
            excluding: widget.interactionBlocked ?? widget.blocked,
            child: widget.child,
          ),
        ),
      ),
      if (widget.blocked)
        Positioned.fill(
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          Icons.settings_backup_restore_rounded,
                          size: 44,
                          color: context.accent,
                        ),
                        const SizedBox(height: 20),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            context.l10n.recoveryRequiredTitle,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          context.l10n.recoveryRequiredMessage,
                          style: TextStyle(color: context.muted, height: 1.6),
                        ),
                        if (_failed)
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Text(
                              context.l10n.recoveryRetryFailed,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                                height: 1.5,
                              ),
                            ),
                          ),
                        const SizedBox(height: 24),
                        FilledButton(
                          autofocus: true,
                          onPressed: _busy ? null : _retry,
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(context.l10n.recoveryRetry),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
