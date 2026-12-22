import 'package:material_ui/material_ui.dart';

/// Semantic icon boundary for product UI.
///
/// Page code uses product actions and destinations, so this adapter can later
/// map to the approved Lucide set without changing the interaction layer.
abstract final class LumenIcons {
  static const timer = Icons.timer_outlined;
  static const timerSelected = Icons.timer_rounded;
  static const listChecks = Icons.checklist_rounded;
  static const listChecksSelected = Icons.checklist_rtl_rounded;
  static const chartBar = Icons.bar_chart_outlined;
  static const chartBarSelected = Icons.bar_chart_rounded;
  static const settings = Icons.settings_outlined;
  static const add = Icons.add_rounded;
  static const play = Icons.play_arrow_rounded;
  static const pause = Icons.pause_rounded;
  static const skipForward = Icons.skip_next_rounded;
  static const close = Icons.close_rounded;
  static const check = Icons.check_rounded;
  static const search = Icons.search_rounded;
  static const folder = Icons.folder_open_rounded;
  static const pencil = Icons.edit_rounded;
  static const trash = Icons.delete_outline_rounded;
  static const target = Icons.track_changes_rounded;
  static const volume = Icons.volume_up_outlined;
  static const maximize = Icons.fullscreen_rounded;
  static const ellipsis = Icons.more_horiz_rounded;
  static const chevronLeft = Icons.chevron_left_rounded;
  static const chevronRight = Icons.chevron_right_rounded;
}
