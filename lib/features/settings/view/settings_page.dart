import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/ui.dart';
import '../../goals/view/goals_sheet.dart';
import '../../wallpaper/view/wallpaper_sheet.dart';
import '../widgets/settings_controls.dart';
import 'data_backup_sheet.dart';
import 'display_settings_sheet.dart';
import 'sound_settings_sheet.dart';
import 'timer_settings_sheet.dart';

/// The fourth navigation destination. The app shell owns the wallpaper layer.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  void _sheet(BuildContext context, Widget child) {
    showGlassSheet<void>(context, builder: (_) => child);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final appearance = GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _SettingsRow(
            icon: Icons.wallpaper_rounded,
            title: context.l10n.copy9d3b661e75,
            subtitle: context.l10n.copya984101ca1,
            onTap: () => showWallpaperSheet(context),
          ),
          const _SettingsDivider(),
          _SettingsRow(
            icon: Icons.timer_outlined,
            title: context.l10n.copy0ad5b990e9,
            subtitle: context.l10n.message6dbf3c6e((settings.focusMinutes).toString(), (settings.shortBreakMinutes).toString()),
            onTap: () => _sheet(context, const TimerSettingsSheet()),
          ),
          const _SettingsDivider(),
          _SettingsRow(
            icon: Icons.volume_up_outlined,
            title: context.l10n.copyf480cc991d,
            subtitle: context.l10n.copye25fe56724,
            onTap: () => _sheet(context, const SoundSettingsSheet()),
          ),
          const _SettingsDivider(),
          _SettingsRow(
            icon: Icons.text_fields_rounded,
            title: context.l10n.copy07b7d7a07a,
            subtitle: context.l10n.copy4488dd9124,
            onTap: () => _sheet(context, const DisplaySettingsSheet()),
          ),
        ],
      ),
    );
    final personal = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingsRow(
                icon: Icons.flag_outlined,
                title: context.l10n.copyad11be78e2,
                subtitle: context.l10n.copy19c73da161,
                onTap: () => showGoalsSheet(context),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.workspace_premium_outlined,
                title: context.l10n.copy4531d1f158,
                subtitle: context.l10n.copy20d365ea75,
                onTap: () => showBadgesSheet(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingsRow(
                icon: Icons.inventory_2_outlined,
                title: context.l10n.copyf8574dcd1a,
                subtitle: context.l10n.copya8575a6a6c,
                onTap: () => _sheet(context, const DataBackupSheet()),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.info_outline_rounded,
                title: context.l10n.copye409350800,
                subtitle: context.l10n.copy5f8a5d2235,
                onTap: () => _sheet(context, const AboutSettingsSheet()),
              ),
            ],
          ),
        ),
      ],
    );
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 140),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.copy3bdcd439ff,
                            style: Theme.of(context).textTheme.headlineLarge
                                ?.copyWith(
                                  color: context.fg,
                                  fontWeight: FontWeight.w400,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.l10n.copyf8df4b2c49,
                            style: TextStyle(
                              color: context.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'LUMEN',
                      style: TextStyle(
                        color: context.muted,
                        fontSize: 10,
                        letterSpacing: 3,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                GlassCard(
                  padding: const EdgeInsets.all(22),
                  onTap: () => _sheet(context, const TimerSettingsSheet()),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.l10n.copy9037e357c0,
                              style: TextStyle(
                                color: context.muted,
                                fontSize: 11,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.tune_rounded,
                            color: context.muted,
                            size: 18,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      FocusRhythm(
                        focusMinutes: settings.focusMinutes,
                        breakMinutes: settings.shortBreakMinutes,
                        rounds: settings.longBreakEvery,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                LayoutBuilder(
                  builder: (context, constraints) => constraints.maxWidth >= 720
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: appearance),
                            const SizedBox(width: 20),
                            Expanded(child: personal),
                          ],
                        )
                      : Column(
                          children: [
                            appearance,
                            const SizedBox(height: 16),
                            personal,
                          ],
                        ),
                ),
                const SizedBox(height: 28),
                Text(
                  context.l10n.copy6518569046,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.muted,
                    fontSize: 12,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    indent: 64,
    endIndent: 20,
    color: context.fg.withValues(alpha: .07),
  );
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 16, 20),
        child: Row(
          children: [
            Icon(icon, color: context.accent, size: 22),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: context.fg,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: context.muted,
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.chevron_right_rounded, color: context.muted, size: 18),
          ],
        ),
      ),
    ),
  );
}

class AboutSettingsSheet extends StatelessWidget {
  const AboutSettingsSheet({super.key});

  @override
  Widget build(BuildContext context) => SettingsSheetLayout(
    title: context.l10n.copyc22e87cd80,
    children: [
      Center(
        child: Icon(
          Icons.blur_circular_rounded,
          size: 60,
          color: context.accent,
        ),
      ),
      const SizedBox(height: 18),
      Text(
        'Lumen Focus',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: context.fg,
          fontSize: 28,
          fontWeight: FontWeight.w300,
          letterSpacing: 1,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        context.l10n.copyeaad381417,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.muted, fontSize: 12),
      ),
      const SizedBox(height: 30),
      SettingsGroupLabel(context.l10n.copy00c616ca34),
      Text(
        context.l10n.copy99b5f9c58b,
        style: TextStyle(color: context.fg, height: 1.7, fontSize: 14),
      ),
      SettingsGroupLabel(context.l10n.copy957f846b49),
      Text(
        context.l10n.copy755ca9630a,
        style: TextStyle(color: context.fg, height: 1.7, fontSize: 14),
      ),
      const SizedBox(height: 24),
      OutlinedButton.icon(
        onPressed: () => showGlassSheet<void>(
          context,
          builder: (_) => const _LicensesSheet(),
        ),
        icon: const Icon(Icons.code_rounded, size: 18),
        label: Text(context.l10n.copy62476e0304),
      ),
    ],
  );
}

class _LicensesSheet extends StatefulWidget {
  const _LicensesSheet();

  @override
  State<_LicensesSheet> createState() => _LicensesSheetState();
}

class _LicensesSheetState extends State<_LicensesSheet> {
  late final Future<List<LicenseEntry>> _licenses = LicenseRegistry.licenses
      .toList();

  @override
  Widget build(BuildContext context) => SettingsSheetLayout(
    title: context.l10n.copy62476e0304,
    children: [
      FutureBuilder<List<LicenseEntry>>(
        future: _licenses,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return SettingsMessage(context.l10n.copy9f8736ce7b, error: true);
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return Column(
            children: [
              for (final entry in snapshot.data!)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    entry.packages.join(', '),
                    style: TextStyle(color: context.fg, fontSize: 14),
                  ),
                  children: [
                    SelectableText(
                      entry.paragraphs
                          .map((paragraph) => paragraph.text)
                          .join('\n\n'),
                      style: TextStyle(
                        color: context.muted,
                        fontSize: 12,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
            ],
          );
        },
      ),
    ],
  );
}
