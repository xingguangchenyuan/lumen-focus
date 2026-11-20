import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/ui.dart';
import '../providers/backup_codec.dart';
import '../providers/backup_service.dart';
import '../widgets/settings_controls.dart';

class DataBackupSheet extends ConsumerStatefulWidget {
  const DataBackupSheet({super.key});

  @override
  ConsumerState<DataBackupSheet> createState() => _DataBackupSheetState();
}

class _DataBackupSheetState extends ConsumerState<DataBackupSheet> {
  final _confirmation = TextEditingController();
  BackupBundle? _pending;
  bool _busy = false;
  bool _clearMode = false;
  String? _error;
  String? _status;

  @override
  void dispose() {
    _confirmation.dispose();
    super.dispose();
  }

  String _filename() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'lumen-focus-${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}.json';
  }

  String _describeError(Object error) {
    if (error is FormatException) {
      return switch (error.message) {
        'backup_size' => context.l10n.copy10dfedbde8,
        'backup_version' => context.l10n.copy69cb9227b7,
        'backup_image_size' => context.l10n.copy1f699820cf,
        'backup_image_path' ||
        'backup_image_missing' ||
        'backup_image_encoding' ||
        'backup_images' => context.l10n.copy24fa47cae3,
        _ => context.l10n.copy1aa10a636c,
      };
    }
    if (error is BackupRestoreException && error.rollbackFailed) {
      return context.l10n.copye1ed1e9169;
    }
    return context.l10n.copybb77bc324b;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = _describeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export({bool share = false}) => _run(() async {
    final bytes = await ref.read(backupServiceProvider).export();
    final filename = _filename();
    if (!mounted) return;
    if (share) {
      final box = context.findRenderObject() as RenderBox?;
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'application/json', name: filename),
          ],
          fileNameOverrides: [filename],
          subject: context.l10n.copy17eebc95e5,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
      if (!mounted) return;
      setState(
        () => _status = result.status == ShareResultStatus.dismissed
            ? context.l10n.copyb2449f7b11
            : context.l10n.copye13237561c,
      );
    } else {
      final uri = await FilePicker.saveFile(
        dialogTitle: context.l10n.copy48f0596c0b,
        fileName: filename,
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (!mounted) return;
      setState(
        () => _status = uri == null
            ? context.l10n.copy66ac47bf99
            : context.l10n.copy8cfb66dbea,
      );
    }
    HapticFeedback.lightImpact();
  });

  Future<void> _pickImport() => _run(() async {
    final file = await FilePicker.pickFile(
      dialogTitle: context.l10n.copyc62824cfe3,
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null) return;
    final length = await file.length();
    if (length != null && length > BackupCodec.maxBackupBytes) {
      throw const FormatException('backup_size');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      if (bytes.length + chunk.length > BackupCodec.maxBackupBytes) {
        throw const FormatException('backup_size');
      }
      bytes.add(chunk);
    }
    final bundle = ref.read(backupServiceProvider).inspect(bytes.takeBytes());
    if (!mounted) return;
    setState(() => _pending = bundle);
    HapticFeedback.selectionClick();
  });

  Future<void> _restore() => _run(() async {
    final bundle = _pending;
    if (bundle == null) return;
    await ref.read(backupServiceProvider).restore(bundle);
    if (!mounted) return;
    setState(() {
      _pending = null;
      _status = context.l10n.copya54376ee37;
    });
    HapticFeedback.mediumImpact();
  });

  Future<void> _clear() => _run(() async {
    final phrase = context.l10n.copy5a40d51e65;
    if (_confirmation.text != phrase) return;
    await ref.read(backupServiceProvider).clear();
    if (!mounted) return;
    _confirmation.clear();
    setState(() {
      _clearMode = false;
      _status = context.l10n.copya6ec18e391;
    });
    HapticFeedback.vibrate();
  });

  Widget _action(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: EdgeInsets.zero,
        onTap: _busy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
          child: Row(
            children: [
              Icon(
                icon,
                color: danger
                    ? Theme.of(context).colorScheme.error
                    : context.accent,
                size: 22,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: danger
                            ? Theme.of(context).colorScheme.error
                            : context.fg,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: context.muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: context.muted, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pending;
    final phrase = context.l10n.copy5a40d51e65;
    return PopScope(
      canPop: !_busy,
      child: SettingsSheetLayout(
        title: context.l10n.copyf8574dcd1a,
        subtitle: context.l10n.copy965a990ca4,
        children: [
          if (pending != null) ...[
            GlassCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    color: context.accent,
                    size: 28,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    context.l10n.copy756c8536e5,
                    style: TextStyle(
                      color: context.fg,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.l10n.message184db490((pending.taskCount).toString(), (pending.sessionCount).toString(), (pending.goalCount).toString()),
                    style: TextStyle(color: context.muted, height: 1.6),
                  ),
                  if (pending.settings == null) ...[
                    const SizedBox(height: 10),
                    Text(
                      context.l10n.copy2afc48fea7,
                      style: TextStyle(
                        color: context.muted,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SettingsMessage(context.l10n.copy059744f988),
            FilledButton.icon(
              onPressed: _busy ? null : _restore,
              icon: const Icon(Icons.restore_rounded, size: 18),
              label: Text(context.l10n.copya71d0f39c2),
            ),
            TextButton(
              onPressed: _busy ? null : () => setState(() => _pending = null),
              child: Text(context.l10n.copyb0f25cbc8d),
            ),
          ] else if (_clearMode) ...[
            Icon(
              Icons.delete_outline_rounded,
              color: Theme.of(context).colorScheme.error,
              size: 36,
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.copy40503e1076,
              style: TextStyle(
                color: context.fg,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              context.l10n.copyd0bad83755,
              style: TextStyle(color: context.muted, height: 1.6),
            ),
            const SizedBox(height: 22),
            TextField(
              controller: _confirmation,
              enabled: !_busy,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: context.l10n.messagecd789900((phrase).toString()),
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: _busy || _confirmation.text != phrase ? null : _clear,
              child: Text(context.l10n.copy1f3c1e04da),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () {
                      _confirmation.clear();
                      setState(() => _clearMode = false);
                    },
              child: Text(context.l10n.copy8253f925af),
            ),
          ] else ...[
            _action(
              Icons.download_rounded,
              context.l10n.copy4fd6c9ba24,
              context.l10n.copy81185e4a64,
              () => _export(),
            ),
            _action(
              Icons.ios_share_rounded,
              context.l10n.copy245fed3ecc,
              context.l10n.copye3140e5153,
              () => _export(share: true),
            ),
            _action(
              Icons.upload_rounded,
              context.l10n.copy2c18f341b4,
              context.l10n.copy7a1eac1369,
              _pickImport,
            ),
            const SizedBox(height: 18),
            _action(
              Icons.delete_outline_rounded,
              context.l10n.copy5e03588964,
              context.l10n.copyfc7ea30a1b,
              () => setState(() => _clearMode = true),
              danger: true,
            ),
            SettingsMessage(context.l10n.copy9730a72f4d),
          ],
          if (_busy) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(color: context.accent, minHeight: 2),
            const SizedBox(height: 8),
            Text(
              context.l10n.copy3dbf6536af,
              style: TextStyle(color: context.muted, fontSize: 12),
            ),
          ],
          if (_status != null) SettingsMessage(_status!),
          if (_error != null) SettingsMessage(_error!, error: true),
        ],
      ),
    );
  }
}
