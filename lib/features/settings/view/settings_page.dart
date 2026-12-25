import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/ui.dart';
import '../../wallpaper/view/wallpaper_sheet.dart';
import '../providers/update_provider.dart';
import '../widgets/settings_controls.dart';
import 'data_backup_sheet.dart';
import 'display_settings_sheet.dart';
import 'licenses_sheet.dart';
import 'sound_settings_sheet.dart';
import 'timer_settings_sheet.dart';
import 'title_settings_sheet.dart';
import 'update_sheet.dart';

export 'licenses_sheet.dart' show MergedLicense, mergeLicenseEntries;

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  void _sheet(BuildContext context, Widget child) {
    showGlassSheet<void>(context, builder: (_) => child);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    Widget section(String title, List<Widget> rows) => _SettingsSection(
      title: title,
      child: Column(children: rows),
    );

    final appearance = section(context.t('外观', 'Appearance'), [
      _SettingsRow(
        icon: Icons.wallpaper_rounded,
        title: context.t('背景与壁纸', 'Background & wallpaper'),
        subtitle: context.l10n.copya984101ca1,
        onTap: () => showWallpaperSheet(context),
      ),
      const _SettingsDivider(),
      _SettingsRow(
        icon: Icons.text_fields_rounded,
        title: context.t('显示与主题', 'Display & theme'),
        subtitle: context.l10n.copy4488dd9124,
        onTap: () => _sheet(context, const DisplaySettingsSheet()),
      ),
      const _SettingsDivider(),
      _SettingsRow(
        icon: Icons.title_rounded,
        title: context.t('标题文案', 'Title copy'),
        subtitle: settings.titleTask == defaultTaskTitle && !context.chinese
            ? 'Beyond time · in stars'
            : settings.titleTask,
        onTap: () => _sheet(context, const TitleSettingsSheet()),
      ),
    ]);
    final focus = section(context.t('专注', 'Focus'), [
      _SettingsRow(
        icon: Icons.timer_outlined,
        title: context.l10n.copy0ad5b990e9,
        subtitle: context.l10n.message6dbf3c6e(
          settings.focusMinutes.toString(),
          settings.shortBreakMinutes.toString(),
        ),
        onTap: () => _sheet(context, const TimerSettingsSheet()),
      ),
      const _SettingsDivider(),
      _SettingsRow(
        icon: Icons.volume_up_outlined,
        title: context.l10n.copyf480cc991d,
        subtitle: context.l10n.copye25fe56724,
        onTap: () => _sheet(context, const SoundSettingsSheet()),
      ),
    ]);
    final data = section(context.t('数据', 'Data'), [
      _SettingsRow(
        icon: Icons.inventory_2_outlined,
        title: context.l10n.copyf8574dcd1a,
        subtitle: context.l10n.copya8575a6a6c,
        onTap: () => _sheet(context, const DataBackupSheet()),
      ),
    ]);
    final about = section(context.t('关于', 'About'), [
      _SettingsRow(
        icon: Icons.system_update_alt_rounded,
        title: context.l10n.updateCheckRow,
        subtitle: context.l10n.updateCheckRowSubtitle,
        onTap: () {
          ref.read(updateProvider.notifier).checkNow();
          _sheet(context, const UpdateSheet());
        },
      ),
      const _SettingsDivider(),
      _SettingsRow(
        icon: Icons.code_rounded,
        title: context.l10n.copy62476e0304,
        subtitle: context.t(
          '查看应用使用的开源组件',
          'Review the software used by the app',
        ),
        onTap: () => showLicensesSheet(context),
      ),
      const _SettingsDivider(),
      _SettingsRow(
        icon: Icons.info_outline_rounded,
        title: context.l10n.copye409350800,
        subtitle: context.t('版本信息与数据说明', 'Version and data information'),
        onTap: () => _sheet(context, const AboutSettingsSheet()),
      ),
    ]);

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: LumenLayout.pagePadding(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LumenPageHeader(
              title: context.l10n.tabSettings,
              subtitle: context.l10n.copyf8df4b2c49,
            ),
            GlassCard(
              onTap: () => _sheet(context, const TimerSettingsSheet()),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.l10n.copy9037e357c0,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: context.muted,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      Icon(Icons.tune_rounded, color: context.accentText, size: 18),
                    ],
                  ),
                  const SizedBox(height: LumenLayout.titleGap),
                  FocusRhythm(
                    focusMinutes: settings.focusMinutes,
                    breakMinutes: settings.shortBreakMinutes,
                    rounds: settings.longBreakEvery,
                  ),
                ],
              ),
            ),
            const SizedBox(height: LumenLayout.sectionGap),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final columnWidth = width >= 760
                    ? (width - LumenLayout.sectionGap) / 2
                    : width;
                return Wrap(
                  spacing: LumenLayout.sectionGap,
                  runSpacing: LumenLayout.sectionGap,
                  children: [
                    for (final section in [appearance, focus, data, about])
                      SizedBox(width: columnWidth, child: section),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: LumenLayout.titleGap,
    children: [
      Text(title, style: LumenLayout.sectionTitle(context)),
      GlassCard(
        padding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    ],
  );
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) => const Divider(
    height: 1,
    indent:
        LumenLayout.cardPadding + _SettingsRow.iconSize + _SettingsRow.iconGap,
    endIndent: LumenLayout.cardPadding,
  );
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });
  static const iconSize = 40.0;
  static const iconGap = 12.0;

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: LumenLayout.cardPadding,
          vertical: 12,
        ),
        child: Row(
          spacing: iconGap,
          children: [
            Container(
              width: iconSize,
              height: iconSize,
              decoration: BoxDecoration(
                color: context.accent.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: context.accentText, size: 20),
            ),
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
                  if (subtitle != null) ...[
                    const SizedBox(height: LumenLayout.subtitleGap),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: context.muted, size: 20),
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
    ],
  );
}
