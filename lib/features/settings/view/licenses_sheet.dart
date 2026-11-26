import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ui.dart';
import '../widgets/settings_controls.dart';

/// One distinct license text plus every package that ships it.
@immutable
class MergedLicense {
  const MergedLicense({required this.packages, required this.text});
  final List<String> packages;
  final String text;
}

/// Whitespace-insensitive identity of a license text.
///
/// The registry emits one entry per package and each package re-wraps the same
/// legal text, so plain string equality left near-identical rows behind. Only
/// the comparison key is normalized; the displayed text keeps its original
/// formatting.
String licenseTextKey(String text) => text
    .replaceAll('\r\n', '\n')
    .split('\n')
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty)
    .join('\n')
    .replaceAll(RegExp(r'[ \t]+'), ' ');

/// Collapses the license registry into one row per distinct legal text.
List<MergedLicense> mergeLicenseEntries(Iterable<LicenseEntry> entries) {
  final merged = <String, MergedLicense>{};
  for (final entry in entries) {
    final text = entry.paragraphs
        .map((paragraph) => paragraph.text)
        .join('\n\n')
        .trim();
    if (text.isEmpty) continue;
    final key = licenseTextKey(text);
    if (key.isEmpty) continue;
    final names = entry.packages.where((name) => name.trim().isNotEmpty);
    final existing = merged[key];
    merged[key] = existing == null
        ? MergedLicense(packages: names.toSet().toList()..sort(), text: text)
        : MergedLicense(
            packages: {...existing.packages, ...names}.toList()..sort(),
            text: existing.text,
          );
  }
  return merged.values.toList()
    ..sort((a, b) => a.packages.first.compareTo(b.packages.first));
}

/// Full registry, deduplicated. Shared by the sheet and its tests.
Future<List<MergedLicense>> loadLicenseEntries() async =>
    mergeLicenseEntries(await LicenseRegistry.licenses.toList());

Future<void> showLicensesSheet(BuildContext context) =>
    showGlassSheet<void>(context, builder: (_) => const LicensesSheet());

/// Every distinct license, one row each. Expansion is owned by this widget
/// rather than [ExpansionTile]: a PageStorage key shared with the selectable
/// text made the opened paragraph fail to build and render blank.
class LicensesSheet extends StatefulWidget {
  const LicensesSheet({super.key});

  @override
  State<LicensesSheet> createState() => _LicensesSheetState();
}

class _LicensesSheetState extends State<LicensesSheet> {
  late final Future<List<MergedLicense>> _licenses = loadLicenseEntries();
  final _expanded = <int>{};

  void _toggle(int index) {
    setState(() {
      if (!_expanded.remove(index)) _expanded.add(index);
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.copy62476e0304,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: context.fg,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.l10n.copyfbd8cee012,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: context.muted),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<MergedLicense>>(
                future: _licenses,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: SettingsMessage(
                        context.l10n.copy9f8736ce7b,
                        error: true,
                      ),
                    );
                  }
                  final entries = snapshot.data;
                  if (entries == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (entries.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: SettingsMessage(context.l10n.copy9f8736ce7b),
                    );
                  }
                  return SelectionArea(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                      itemCount: entries.length,
                      itemBuilder: (context, index) => _LicenseRow(
                        key: ValueKey<String>('license-row-$index'),
                        entry: entries[index],
                        open: _expanded.contains(index),
                        onToggle: () => _toggle(index),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LicenseRow extends StatelessWidget {
  const _LicenseRow({
    super.key,
    required this.entry,
    required this.open,
    required this.onToggle,
  });

  final MergedLicense entry;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final shared = entry.packages.length > 1;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.packages.first,
                          style: TextStyle(color: context.fg, fontSize: 14),
                        ),
                        if (shared)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              context.t(
                                '另有 ${entry.packages.length - 1} 个包使用同一份许可',
                                'Used by ${entry.packages.length - 1} other '
                                    '${entry.packages.length == 2 ? 'package' : 'packages'}',
                              ),
                              style: TextStyle(
                                color: context.muted,
                                fontSize: 11,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedRotation(
                    turns: open ? .5 : 0,
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 20,
                      color: context.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: open
              ? _LicenseText(text: entry.text, packages: entry.packages)
              : const SizedBox(width: double.infinity),
        ),
        Divider(height: 1, color: context.fg.withValues(alpha: .07)),
      ],
    );
  }
}

class _LicenseText extends StatelessWidget {
  const _LicenseText({required this.text, required this.packages});

  final String text;
  final List<String> packages;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.fg.withValues(alpha: .05),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: TextStyle(color: context.muted, fontSize: 12, height: 1.6),
        ),
        if (packages.length > 1) ...[
          const SizedBox(height: 14),
          Text(
            context.t(
              '包含：${packages.join('、')}',
              'Included: ${packages.join(', ')}',
            ),
            style: TextStyle(
              color: context.muted.withValues(alpha: .8),
              fontSize: 11,
              height: 1.6,
            ),
          ),
        ],
      ],
    ),
  );
}
