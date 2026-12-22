import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../app/lumen_tokens.dart';
import '../../../core/ui.dart';
import '../providers/wallpaper_storage.dart';
import 'wallpaper_layer.dart';

class BackgroundSettingsSheet extends ConsumerStatefulWidget {
  const BackgroundSettingsSheet({super.key});

  @override
  ConsumerState<BackgroundSettingsSheet> createState() =>
      _BackgroundSettingsSheetState();
}

class _BackgroundSettingsSheetState
    extends ConsumerState<BackgroundSettingsSheet> {
  late WallpaperChoice _focusChoice;
  late WallpaperChoice _restChoice;
  late String _focusMode;
  late String _restMode;
  late double _focusVisibility;
  late double _restVisibility;
  late double _focusBlur;
  late double _restBlur;
  late double _focusDim;
  late double _restDim;
  late bool _flow;
  bool _restSelected = false;
  bool _busy = false;

  WallpaperChoice get _choice => _restSelected ? _restChoice : _focusChoice;
  String get _mode => _restSelected ? _restMode : _focusMode;
  double get _visibility => _restSelected ? _restVisibility : _focusVisibility;
  double get _blur => _restSelected ? _restBlur : _focusBlur;
  double get _dim => _restSelected ? _restDim : _focusDim;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _focusChoice = settings.focusWallpaper;
    _restChoice = settings.restWallpaper;
    _focusMode = settings.backgroundFocusMode;
    _restMode = settings.backgroundRestMode;
    _focusVisibility = settings.backgroundVisibilityFocus;
    _restVisibility = settings.backgroundVisibilityRest;
    _focusBlur = settings.backgroundBlurFocus;
    _restBlur = settings.backgroundBlurRest;
    _focusDim = settings.backgroundDimFocus;
    _restDim = settings.backgroundDimRest;
    _flow = settings.monetFlow;
  }

  void _setMode(String value) => setState(() {
    if (_restSelected) {
      _restMode = value;
    } else {
      _focusMode = value;
    }
  });

  void _setVisibility(double value) => setState(() {
    if (_restSelected) {
      _restVisibility = value;
    } else {
      _focusVisibility = value;
    }
  });

  void _setBlur(double value) => setState(() {
    if (_restSelected) {
      _restBlur = value;
    } else {
      _focusBlur = value;
    }
  });

  void _setDim(double value) => setState(() {
    if (_restSelected) {
      _restDim = value;
    } else {
      _focusDim = value;
    }
  });

  void _setChoice(WallpaperChoice value) => setState(() {
    if (_restSelected) {
      _restChoice = value;
      _restMode = 'photo';
      if (_restVisibility == 0) _restVisibility = .7;
    } else {
      _focusChoice = value;
      _focusMode = 'photo';
      if (_focusVisibility == 0) _focusVisibility = .7;
    }
  });

  Future<void> _pickPhoto() async {
    setState(() => _busy = true);
    try {
      final size = MediaQuery.sizeOf(context);
      final choice = await ref
          .read(wallpaperStorageProvider)
          .pickPhoto(
            aspectRatio: size.width / size.height,
            cropTitle: context.t('裁剪专注背景', 'Crop focus background'),
          );
      if (mounted && choice != null) _setChoice(choice);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.t('无法读取这张图片', 'Could not read this image')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final width =
          (MediaQuery.sizeOf(context).width *
                  MediaQuery.devicePixelRatioOf(context))
              .round()
              .clamp(360, 1440);
      for (final entry in [
        (_focusMode, _focusChoice, _focusBlur),
        (_restMode, _restChoice, _restBlur),
      ]) {
        if (entry.$1 == 'photo' && entry.$2.kind == WallpaperKind.photo) {
          await ref
              .read(wallpaperStorageProvider)
              .prepare(entry.$2, width: width, blur: entry.$3);
        }
      }
      await ref
          .read(settingsProvider.notifier)
          .update(
            (settings) => settings.copyWith(
              focusWallpaper: _focusChoice,
              restWallpaper: _restChoice,
              backgroundFocusMode: _focusMode,
              backgroundRestMode: _restMode,
              backgroundVisibilityFocus: _focusVisibility,
              backgroundVisibilityRest: _restVisibility,
              backgroundBlurFocus: _focusBlur,
              backgroundBlurRest: _restBlur,
              backgroundDimFocus: _focusDim,
              backgroundDimRest: _restDim,
              monetFlow: _flow,
            ),
          );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.t(
                '保存背景设置失败，请重试',
                'Could not save background settings. Try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _restoreDefault() {
    setState(() {
      if (_restSelected) {
        _restMode = 'monet';
        _restVisibility = 0;
        _restBlur = 0;
        _restDim = 0;
      } else {
        _focusMode = 'monet';
        _focusVisibility = 0;
        _focusBlur = 0;
        _focusDim = 0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final photoReady = _choice.kind == WallpaperKind.photo;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          8,
          22,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t('背景与壁纸', 'Background & wallpaper'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  tooltip: context.t('关闭', 'Close'),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text(
              context.t(
                '默认莫奈柔光；本地图片只用于专注页和沉浸模式。',
                'Monet light is the default. Local photos appear only on the focus page and in immersive mode.',
              ),
              style: TextStyle(color: context.muted, height: 1.5),
            ),
            const SizedBox(height: 18),
            LumenSegmentedControl<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  icon: const Icon(Icons.timelapse_rounded),
                  label: Text(context.l10n.tabFocus),
                ),
                ButtonSegment(
                  value: true,
                  icon: const Icon(Icons.nightlight_outlined),
                  label: Text(context.t('休息', 'Break')),
                ),
              ],
              value: _restSelected,
              onChanged: (value) => setState(() => _restSelected = value),
            ),
            const SizedBox(height: 16),
            _BackgroundPreview(
              choice: _choice,
              mode: _mode,
              visibility: _visibility,
              blur: _blur,
              dim: _dim,
              flow: _flow,
            ),
            const SizedBox(height: 18),
            LumenSegmentedControl<String>(
              segments: [
                ButtonSegment(
                  value: 'monet',
                  icon: const Icon(Icons.blur_on_rounded),
                  label: Text(context.t('默认莫奈', 'Default Monet')),
                ),
                ButtonSegment(
                  value: 'photo',
                  icon: const Icon(Icons.photo_outlined),
                  label: Text(context.t('本地图片', 'Local photo')),
                ),
              ],
              value: _mode,
              onChanged: _setMode,
            ),
            if (_mode == 'monet') ...[
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(context.t('缓慢流动', 'Slow movement')),
                subtitle: Text(
                  context.t(
                    '开启莫奈光晕的缓慢流动',
                    'Animate the soft color fields slowly',
                  ),
                  style: TextStyle(color: context.muted, fontSize: 12),
                ),
                value: _flow,
                onChanged: (value) => setState(() => _flow = value),
              ),
            ] else ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickPhoto,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(
                  photoReady
                      ? context.t('更换图片', 'Choose another photo')
                      : context.t('选择本地图片', 'Choose a local photo'),
                ),
              ),
              if (!photoReady)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    context.t(
                      '选择图片后，可继续调整清晰度与遮罩。',
                      'Choose a photo to adjust its visibility and overlay.',
                    ),
                    style: TextStyle(color: context.muted, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 8),
              _slider(
                context.t('可见度', 'Visibility'),
                '${(_visibility * 100).round()}%',
                _visibility,
                1,
                _setVisibility,
                divisions: 20,
              ),
              _slider(
                context.t('模糊', 'Blur'),
                _blur.toStringAsFixed(0),
                _blur,
                20,
                _setBlur,
                divisions: 20,
              ),
              _slider(
                context.t('暗化', 'Dim'),
                '${(_dim * 100).round()}%',
                _dim,
                .6,
                _setDim,
                divisions: 30,
              ),
            ],
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _restoreDefault,
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: Text(context.t('恢复默认', 'Restore default')),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.t('保存背景设置', 'Save background settings')),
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
    int divisions = 20,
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
        value: current.clamp(0.0, max),
        min: 0,
        max: max,
        divisions: divisions,
        label: value,
        onChanged: onChanged,
      ),
    ],
  );
}

class _BackgroundPreview extends StatelessWidget {
  const _BackgroundPreview({
    required this.choice,
    required this.mode,
    required this.visibility,
    required this.blur,
    required this.dim,
    required this.flow,
  });

  final WallpaperChoice choice;
  final String mode;
  final double visibility;
  final double blur;
  final double dim;
  final bool flow;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 258),
      child: AspectRatio(
        aspectRatio: .76,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            fit: StackFit.expand,
            children: [
              MonetBackground(flow: flow),
              if (mode == 'photo' &&
                  choice.kind == WallpaperKind.photo &&
                  visibility > 0)
                Opacity(
                  opacity: visibility.clamp(0.0, 1.0),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      WallpaperImage(
                        choice: choice,
                        blur: blur + (1 - visibility) * 12,
                        decodeWidth: 540,
                      ),
                      ColoredBox(
                        color: Colors.black.withValues(
                          alpha: (dim + (1 - visibility) * .16).clamp(0.0, .6),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        context.t(
                          '此刻，只做一件事',
                          'One thing, with all my attention.',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.lumen.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 148,
                      height: 148,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-.35, -.4),
                          colors: [
                            context.lumen.surface.withValues(alpha: .95),
                            context.lumen.surface.withValues(alpha: .75),
                            context.lumen.accent.withValues(alpha: .24),
                          ],
                        ),
                        border: Border.all(color: context.lumen.glassBorder),
                        boxShadow: [
                          BoxShadow(
                            color: context.lumen.accent.withValues(alpha: .16),
                            blurRadius: 22,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          context.t('25:00', '25:00'),
                          style: TextStyle(
                            color: context.lumen.ink,
                            fontFamily: 'LumenDial',
                            fontSize: 36,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    LumenGlass(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.t('星砂表盘预览', 'Star-sand dial preview'),
                              style: TextStyle(
                                color: context.lumen.ink,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          Icon(Icons.play_arrow_rounded, color: context.accent),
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
