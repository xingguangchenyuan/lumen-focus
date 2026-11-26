import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../app/theme.dart';
import '../../../core/glass_backdrop.dart';
import '../../../core/ui.dart';
import '../providers/wallpaper_catalog.dart';
import '../providers/wallpaper_provider.dart';
import '../providers/wallpaper_storage.dart';
import '../widgets/builtin_wallpaper_grid.dart';
import 'wallpaper_layer.dart';

Future<void> showWallpaperSheet(BuildContext context) async {
  await showGlassSheet<void>(context, builder: (_) => const WallpaperSheet());
}

class WallpaperSheet extends ConsumerStatefulWidget {
  const WallpaperSheet({super.key});
  @override
  ConsumerState<WallpaperSheet> createState() => _WallpaperSheetState();
}

class _WallpaperSheetState extends ConsumerState<WallpaperSheet> {
  late WallpaperChoice _focus, _rest;
  late double _blur, _shade, _glass;
  late bool _follow;
  late int _themeColor;
  late ThemeMode _mode;
  bool _isBreak = false, _busy = false;
  double _previewBlur = 0;
  Timer? _blurDebounce;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _focus = settings.focusWallpaper;
    _rest = settings.restWallpaper;
    _blur = settings.wallpaperBlur;
    _previewBlur = _blur;
    _shade = settings.wallpaperShade;
    _glass = settings.glassOpacity;
    _follow = settings.followWallpaper;
    _themeColor = settings.themeColor;
    _mode = settings.themeMode;
  }

  @override
  void dispose() {
    _blurDebounce?.cancel();
    super.dispose();
  }

  WallpaperChoice get _choice => _isBreak ? _rest : _focus;
  void _select(WallpaperChoice value) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_isBreak) {
        _rest = value;
      } else {
        _focus = value;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(22, 8, 22, 24 + bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.copy9d3b661e75,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.copyfbd8cee012,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text(
              context.l10n.copy0dce0741be,
              style: TextStyle(color: context.muted),
            ),
            const SizedBox(height: 20),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 258),
                child: WallpaperFocusPreview(
                  choice: _choice,
                  blur: _previewBlur,
                  shade: _shade,
                  glassOpacity: _glass,
                  follow: _follow,
                  themeColor: _themeColor,
                  themeMode: _mode,
                  isBreak: _isBreak,
                ),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.timelapse_rounded),
                    label: Text(context.l10n.copyf0dd44a7c6),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.spa_outlined),
                    label: Text(context.l10n.copyb859bed42d),
                  ),
                ],
                selected: {_isBreak},
                onSelectionChanged: (v) => setState(() => _isBreak = v.first),
              ),
            ),
            const SizedBox(height: 20),
            BuiltinWallpaperGrid(selected: _choice, onSelected: _select),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _pickPhoto,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(context.l10n.copy019ec6fffd),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickColor(false),
                    icon: const Icon(Icons.palette_outlined),
                    label: Text(context.l10n.copy7c31f714be),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              context.l10n.copye97470cfea,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < gradientPresets.length; i++)
                  _gradientChip(i),
              ],
            ),
            const SizedBox(height: 24),
            GlassCard(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                children: [
                  _slider(
                    context.l10n.copya98e24f8ca,
                    '${_blur.round()}',
                    _blur,
                    20,
                    (value) {
                      setState(() => _blur = value);
                      _blurDebounce?.cancel();
                      _blurDebounce = Timer(
                        const Duration(milliseconds: 240),
                        () {
                          if (mounted) setState(() => _previewBlur = value);
                        },
                      );
                    },
                  ),
                  _slider(
                    context.l10n.copy901a1e954d,
                    '${(_shade * 100).round()}%',
                    _shade,
                    .6,
                    (value) => setState(() => _shade = value),
                  ),
                  _slider(
                    context.l10n.glassOpacityTitle,
                    '${(_glass * 100).round()}%',
                    _glass,
                    1,
                    (value) => setState(() => _glass = value),
                    min: .2,
                    divisions: 16,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      context.l10n.glassOpacityHint,
                      style: TextStyle(fontSize: 11, color: context.muted),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: Text(context.l10n.copy70eee7c7cf),
                    value: _follow,
                    onChanged: (v) => setState(() => _follow = v),
                  ),
                  if (!_follow)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(context.l10n.copy7cd824ffc2),
                      trailing: CircleAvatar(
                        radius: 15,
                        backgroundColor: Color(_themeColor),
                      ),
                      onTap: () => _pickColor(true),
                    ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text(context.l10n.copy0f2b6402a6),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text(context.l10n.copyedd20386ac),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text(context.l10n.copy15d090811c),
                        ),
                      ],
                      selected: {_mode},
                      onSelectionChanged: (v) =>
                          setState(() => _mode = v.first),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _apply,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(context.l10n.copy29adadc267),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                context.l10n.copy7279cc13aa,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.muted, fontSize: 10),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    String value,
    double current,
    double max,
    ValueChanged<double> onChanged, {
    double min = 0,
    int? divisions,
  }) => Column(
    children: [
      Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            value,
            style: TextStyle(
              color: context.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
      Slider(
        value: current.clamp(min, max),
        min: min,
        max: max,
        divisions: divisions ?? (max == 20 ? 20 : 60),
        label: value,
        onChanged: onChanged,
      ),
    ],
  );

  Widget _gradientChip(int index) {
    final colors = gradientPresets[index];
    final selected =
        _choice.kind == WallpaperKind.gradient &&
        _choice.value == 'gradient_$index';
    return Semantics(
      label: '${context.l10n.copy0fc55fd728} ${index + 1}',
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _select(
          WallpaperChoice(
            kind: WallpaperKind.gradient,
            value: 'gradient_$index',
            colors: colors,
          ),
        ),
        child: Container(
          width: 53,
          height: 53,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors.map(Color.new).toList(),
            ),
            border: Border.all(
              color: selected
                  ? context.accent
                  : Colors.white.withValues(alpha: .2),
              width: selected ? 2.5 : 1,
            ),
          ),
          child: selected
              ? const Icon(Icons.check, color: Colors.white, size: 20)
              : null,
        ),
      ),
    );
  }

  Future<void> _pickPhoto() async {
    setState(() => _busy = true);
    try {
      final size = MediaQuery.sizeOf(context);
      final result = await ref
          .read(wallpaperStorageProvider)
          .pickPhoto(
            aspectRatio: size.width / size.height,
            cropTitle: context.l10n.copy9f351afcfa,
          );
      if (mounted && result != null) _select(result);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.copy6d8e64dfe5)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickColor(bool theme) async {
    var color = Color(
      theme ? _themeColor : (_choice.colors.firstOrNull ?? 0xff344668),
    );
    await showGlassSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          final hsv = HSVColor.fromColor(color);
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.copy6e9aaa3219,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 20),
                  Container(
                    height: 72,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(context.l10n.copy83899acc46),
                  Slider(
                    value: hsv.hue,
                    max: 360,
                    onChanged: (v) =>
                        setSheetState(() => color = hsv.withHue(v).toColor()),
                  ),
                  Text(context.l10n.copyfc2f52fd8e),
                  Slider(
                    value: hsv.saturation,
                    onChanged: (v) => setSheetState(
                      () => color = hsv.withSaturation(v).toColor(),
                    ),
                  ),
                  Text(context.l10n.copy921e925a5d),
                  Slider(
                    value: hsv.value,
                    onChanged: (v) =>
                        setSheetState(() => color = hsv.withValue(v).toColor()),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        if (theme) {
                          setState(() => _themeColor = color.toARGB32());
                        } else {
                          _select(
                            WallpaperChoice(
                              kind: WallpaperKind.solid,
                              colors: [color.toARGB32()],
                            ),
                          );
                        }
                        Navigator.pop(context);
                      },
                      child: Text(context.l10n.copy54886888c3),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _apply() async {
    setState(() => _busy = true);
    try {
      // Prepare the selected full-resolution images before the timer swaps them.
      final width =
          (MediaQuery.sizeOf(context).width *
                  MediaQuery.devicePixelRatioOf(context))
              .round()
              .clamp(360, 1440);
      for (final choice in {_focus, _rest}) {
        if (choice.kind == WallpaperKind.builtin ||
            choice.kind == WallpaperKind.photo) {
          await ref
              .read(wallpaperStorageProvider)
              .prepare(choice, width: width, blur: _blur);
        }
      }
      await ref
          .read(settingsProvider.notifier)
          .update(
            (s) => s.copyWith(
              focusWallpaper: _focus,
              restWallpaper: _rest,
              wallpaperBlur: _blur,
              wallpaperShade: _shade,
              glassOpacity: _glass,
              followWallpaper: _follow,
              themeColor: _themeColor,
              themeMode: _mode,
            ),
          );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.copy1abc21e047)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class WallpaperFocusPreview extends ConsumerWidget {
  const WallpaperFocusPreview({
    super.key,
    required this.choice,
    this.blur = 0,
    this.shade = .18,
    this.glassOpacity = 1,
    this.follow = true,
    this.themeColor = 0xffb8bef7,
    this.themeMode = ThemeMode.system,
    this.isBreak = false,
  });
  final WallpaperChoice choice;
  final double blur, shade, glassOpacity;
  final bool follow, isBreak;
  final int themeColor;
  final ThemeMode themeMode;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref
        .watch(
          wallpaperDraftPaletteProvider((
            choice: choice,
            shade: shade,
            follow: follow,
            color: themeColor,
            mode: themeMode,
          )),
        )
        .asData
        ?.value;
    final fg = palette?.foreground ?? Colors.white;
    final accent = palette?.scheme.primary ?? const Color(0xffc4c4f5);
    return Theme(
      data: lumenTheme(palette, isBreak, themeMode),
      child: AspectRatio(
        aspectRatio: .76,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: WallpaperGlassBackdrop(
            choice: choice,
            blur: blur,
            shade: shade,
            palette: palette,
            decodeWidth: 540,
            child: Stack(
              fit: StackFit.expand,
              children: [
                WallpaperImage(choice: choice, blur: blur, decodeWidth: 540),
                ColoredBox(
                  color: Colors.black.withValues(
                    alpha: palette?.effectiveShade ?? shade,
                  ),
                ),
                if ((palette?.effectiveLighten ?? 0) > 0)
                  ColoredBox(
                    color: Colors.white.withValues(
                      alpha: palette!.effectiveLighten,
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(gradient: wallpaperFalloff),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(Icons.blur_on_rounded, size: 14, color: fg),
                          const SizedBox(width: 6),
                          Text(
                            context.l10n.copyc79284c31d,
                            style: TextStyle(
                              fontSize: 11,
                              color: fg.withValues(alpha: .85),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      // Scales with the preview box so large text never overflows.
                      Expanded(
                        flex: 6,
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: SizedBox(
                                width: 154,
                                height: 154,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: accent.withValues(alpha: .85),
                                      width: 2,
                                    ),
                                  ),
                                  child: Center(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            isBreak ? '05:00' : '25:00',
                                            style: TextStyle(
                                              color: fg,
                                              fontSize: 36,
                                              fontWeight: FontWeight.w300,
                                              letterSpacing: -1.6,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            isBreak
                                                ? context.l10n.copya2de87bb3b
                                                : context.l10n.copy7eb94f2df2,
                                            style: TextStyle(
                                              color: fg.withValues(alpha: .85),
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      GlassCard(
                        key: const ValueKey('wallpaper-glass-preview'),
                        opacity: glassOpacity,
                        borderRadius: 16,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.l10n.glassOpacityTitle,
                                style: TextStyle(color: fg, fontSize: 11),
                              ),
                            ),
                            Text(
                              '${(glassOpacity * 100).round()}%',
                              style: TextStyle(color: fg, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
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
