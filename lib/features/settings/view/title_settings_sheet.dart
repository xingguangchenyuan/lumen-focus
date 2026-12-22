import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings.dart';
import '../../../core/ui.dart';
import '../widgets/settings_controls.dart';

class TitleSettingsSheet extends ConsumerStatefulWidget {
  const TitleSettingsSheet({super.key});

  @override
  ConsumerState<TitleSettingsSheet> createState() => _TitleSettingsSheetState();
}

class _TitleSettingsSheetState extends ConsumerState<TitleSettingsSheet> {
  late final TextEditingController _task = TextEditingController(
    text: _displayTaskTitle(ref.read(settingsProvider).titleTask),
  );
  late final TextEditingController _focus = TextEditingController(
    text: _displayFocusTitle(ref.read(settingsProvider).titleFocus),
  );
  bool _busy = false;

  String _displayTaskTitle(String title) =>
      title == defaultTaskTitle && !context.chinese
      ? 'Beyond time · in stars'
      : title;

  String _displayFocusTitle(String title) =>
      title == defaultFocusTitle && !context.chinese
      ? 'One thing, fully here.'
      : title;

  String _storedTaskTitle() =>
      !context.chinese && _task.text == 'Beyond time · in stars'
      ? defaultTaskTitle
      : _task.text;

  String _storedFocusTitle() =>
      !context.chinese && _focus.text == 'One thing, fully here.'
      ? defaultFocusTitle
      : _focus.text;

  double _width(String value) => value.runes.fold<double>(
    0,
    (width, rune) => width + (rune <= 0x7f ? .5 : 1),
  );

  void _limit(TextEditingController controller, String value, String fallback) {
    final next = value.isEmpty
        ? ''
        : normalizeDisplayTitle(value, fallback: fallback);
    if (next != value) {
      controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
    setState(() {});
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(settingsProvider.notifier)
          .update(
            (settings) => settings.copyWith(
              titleTask: _storedTaskTitle(),
              titleFocus: _storedFocusTitle(),
            ),
          );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.t('无法保存标题，请重试。', 'Could not save the titles. Try again.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _restore() => setState(() {
    _task.text = _displayTaskTitle(defaultTaskTitle);
    _focus.text = _displayFocusTitle(defaultFocusTitle);
  });

  @override
  void dispose() {
    _task.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SettingsSheetLayout(
    title: context.t('标题文案', 'Title copy'),
    subtitle: context.t(
      '最多 16 个显示宽度单位，换行会转换为空格。',
      'Up to 16 display-width units. Line breaks become spaces.',
    ),
    children: [
      _TitleField(
        label: context.t('任务页标题', 'Task page title'),
        controller: _task,
        width: _width(_task.text),
        onChanged: (value) => _limit(_task, value, defaultTaskTitle),
      ),
      const SizedBox(height: 22),
      _TitleField(
        label: context.t('专注页寄语', 'Focus message'),
        controller: _focus,
        width: _width(_focus.text),
        onChanged: (value) => _limit(_focus, value, defaultFocusTitle),
      ),
      const SizedBox(height: 16),
      TextButton.icon(
        onPressed: _restore,
        icon: const Icon(Icons.restart_alt_rounded, size: 18),
        label: Text(context.t('恢复默认文案', 'Restore default copy')),
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Text(context.t('保存标题', 'Save titles')),
        ),
      ),
    ],
  );
}

class _TitleField extends StatelessWidget {
  const _TitleField({
    required this.label,
    required this.controller,
    required this.width,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final double width;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 9),
      TextField(
        controller: controller,
        maxLines: 1,
        textInputAction: TextInputAction.done,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: context.t('输入一行标题', 'Enter a one-line title'),
          counterText:
              '${width.toStringAsFixed(width == width.roundToDouble() ? 0 : 1)} / 16',
        ),
      ),
    ],
  );
}
