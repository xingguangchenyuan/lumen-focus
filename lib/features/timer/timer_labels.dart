import 'package:material_ui/material_ui.dart';

import '../../core/ui.dart';
import '../../data/models.dart';

extension TimerPhaseLabels on TimerPhase {
  String label(BuildContext context) => switch (this) {
    TimerPhase.focus => context.l10n.tabFocus,
    TimerPhase.shortBreak => context.l10n.copya2de87bb3b,
    TimerPhase.longBreak => context.l10n.copyc8fd541c14,
  };

  String startLabel(BuildContext context) => switch (this) {
    TimerPhase.focus => context.l10n.copy2a9831884b,
    TimerPhase.shortBreak => context.t('开始短休息', 'Start short break'),
    TimerPhase.longBreak => context.t('开始长休息', 'Start long break'),
  };

  String activeLabel(BuildContext context, {required bool paused}) {
    if (paused) {
      return context.t('${label(context)}已暂停', '${label(context)} paused');
    }
    return switch (this) {
      TimerPhase.focus => context.t('专注中', 'Focusing'),
      TimerPhase.shortBreak => context.t('短休息中', 'On a short break'),
      TimerPhase.longBreak => context.t('长休息中', 'On a long break'),
    };
  }
}
