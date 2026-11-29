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
String licenseTextKey(String text) =>
    text.replaceAll(RegExp(r'\s+'), ' ').trim();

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
    final names = entry.packages
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toSet();
    if (names.isEmpty) names.add('Unspecified component');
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

/// Navigation groups only: every distinct notice and copyright stays intact.
@immutable
class LicenseComponent {
  const LicenseComponent({required this.name, required this.notices});
  final String name;
  final List<MergedLicense> notices;

  // Prioritize component names over incidental matches in long legal text.
  int matchRank(String query) {
    final normalized = query.trim().toLowerCase();
    final component = name.toLowerCase();
    if (component == normalized) return 0;
    if (component.contains(normalized)) return 1;
    return notices.any(
          (notice) => notice.text.toLowerCase().contains(normalized),
        )
        ? 2
        : 3;
  }

  bool matches(String query) => matchRank(query) < 3;
}

List<LicenseComponent> groupLicensesByComponent(
  Iterable<MergedLicense> entries,
) {
  final groups = <String, List<MergedLicense>>{};
  for (final entry in entries) {
    for (final package in entry.packages) {
      (groups[package] ??= []).add(entry);
    }
  }
  return [
    for (final item in groups.entries)
      LicenseComponent(name: item.key, notices: List.unmodifiable(item.value)),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

Future<void> showLicensesSheet(BuildContext context) =>
    showGlassSheet<void>(context, builder: (_) => const LicensesSheet());

/// One navigation row per component, with every distinct notice retained.
/// Full notices are expanded lazily in the component detail sheet.
class LicensesSheet extends StatefulWidget {
  const LicensesSheet({super.key});

  @override
  State<LicensesSheet> createState() => _LicensesSheetState();
}

class _LicensesSheetState extends State<LicensesSheet> {
  late final Future<List<MergedLicense>> _licenses = loadLicenseEntries();
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _LicenseHeader(title: context.l10n.copy62476e0304),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
              child: Text(
                context.l10n.licenseExplanation,
                style: TextStyle(
                  color: context.muted,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: TextField(
                key: const ValueKey('license-search-field'),
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: context.l10n.licenseSearchHint,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: context.l10n.taskClearSearch,
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(Icons.clear_rounded),
                        ),
                ),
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
                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator.adaptive(),
                    );
                  }
                  final notices = snapshot.data!;
                  final all = groupLicensesByComponent(notices);
                  final filtered = all
                      .where((component) => component.matches(_search.text))
                      .toList();
                  if (_search.text.trim().isNotEmpty) {
                    filtered.sort((a, b) {
                      final rank = a
                          .matchRank(_search.text)
                          .compareTo(b.matchRank(_search.text));
                      return rank != 0
                          ? rank
                          : a.name.toLowerCase().compareTo(
                              b.name.toLowerCase(),
                            );
                    });
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
                        child: Text(
                          context.l10n.licenseSummary(
                            all.length,
                            notices.length,
                          ),
                          style: TextStyle(color: context.muted, fontSize: 12),
                        ),
                      ),
                      if (filtered.isEmpty)
                        Expanded(
                          child: Center(
                            child: Text(context.l10n.licenseSearchEmpty),
                          ),
                        )
                      else
                        Expanded(
                          child: ListView.builder(
                            key: ValueKey('license-components-${_search.text}'),
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final component = filtered[index];
                              return ListTile(
                                key: ValueKey(
                                  'license-component-${component.name}',
                                ),
                                title: Text(component.name),
                                subtitle: Text(
                                  context.l10n.licenseNoticeCount(
                                    component.notices.length,
                                  ),
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: () => showGlassSheet<void>(
                                  context,
                                  builder: (_) => _ComponentLicensesSheet(
                                    component: component,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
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

class _LicenseHeader extends StatelessWidget {
  const _LicenseHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 10, 14, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconButton(
          tooltip: context.l10n.copyfbd8cee012,
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );
}

class _ComponentLicensesSheet extends StatefulWidget {
  const _ComponentLicensesSheet({required this.component});
  final LicenseComponent component;
  @override
  State<_ComponentLicensesSheet> createState() =>
      _ComponentLicensesSheetState();
}

class _ComponentLicensesSheetState extends State<_ComponentLicensesSheet> {
  final _expanded = <int>{};

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LicenseHeader(title: widget.component.name),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              context.l10n.licenseNoticeCount(widget.component.notices.length),
              style: TextStyle(color: context.muted),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              itemCount: widget.component.notices.length,
              itemBuilder: (context, index) => _LicenseRow(
                key: ValueKey('license-row-$index'),
                heading: context.l10n.licenseNoticeTitle(index + 1),
                entry: widget.component.notices[index],
                open: _expanded.contains(index),
                onToggle: () => setState(() {
                  if (!_expanded.remove(index)) _expanded.add(index);
                }),
              ),
            ),
          ),
        ],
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
    this.heading,
  });

  final String? heading;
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
                          heading ?? entry.packages.first,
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
        SelectableText(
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
