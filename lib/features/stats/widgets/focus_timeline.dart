import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../../core/ui.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../providers/stats_calculations.dart';
import '../view/record_editor.dart';

Future<void> deleteFocusRecord(
  BuildContext context,
  WidgetRef ref,
  FocusSession session,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final haptics = context.haptics;
  final deletedText = context.l10n.copy7b17fd9824;
  final undoText = context.l10n.copy414c2063d5;
  final failedText = context.l10n.copy0135bb3755;
  final restoreFailedText = context.l10n.copycfd01bca13;
  final repository = ref.read(repositoryProvider);
  try {
    await repository.deleteSession(session.id);
    haptics.vibrate();
    messenger.showSnackBar(
      SnackBar(
        content: Text(deletedText),
        duration: const Duration(seconds: 7),
        action: SnackBarAction(
          label: undoText,
          onPressed: () async {
            try {
              await repository.restoreSession(session);
              haptics.lightImpact();
            } catch (_) {
              messenger.showSnackBar(
                SnackBar(content: Text(restoreFailedText)),
              );
            }
          },
        ),
      ),
    );
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(failedText)));
  }
}

class FocusRecordTile extends ConsumerWidget {
  const FocusRecordTile({
    super.key,
    required this.session,
    this.projects = const [],
  });
  final FocusSession session;
  final List<FocusProject> projects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = projects
        .where((project) => project.id == session.projectId)
        .firstOrNull;
    final title = session.taskTitle?.trim().isNotEmpty == true
        ? session.taskTitle!
        : context.l10n.copy7eb94f2df2;
    return Padding(
      padding: const EdgeInsets.only(bottom: LumenLayout.rowGap),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LumenLayout.compactRadius),
        child: Slidable(
          key: ValueKey(session.id),
          endActionPane: ActionPane(
            motion: const DrawerMotion(),
            extentRatio: .43,
            children: [
              SlidableAction(
                onPressed: (_) => showRecordEditor(context, session: session),
                icon: Icons.edit_outlined,
                label: context.l10n.copyed035142dc,
                backgroundColor: context.accent,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
              ),
              SlidableAction(
                onPressed: (_) => deleteFocusRecord(context, ref, session),
                icon: Icons.delete_outline_rounded,
                label: context.l10n.copy6cba6a2c08,
                backgroundColor: context.danger,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
            ],
          ),
          child: GlassCard.compact(
            padding: const EdgeInsets.symmetric(
              horizontal: LumenLayout.cardPadding,
              vertical: 12,
            ),
            onTap: () => showRecordEditor(context, session: session),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 3,
                  height: session.note.isEmpty ? 40 : 58,
                  margin: const EdgeInsets.only(top: 3),
                  decoration: BoxDecoration(
                    color: project == null
                        ? context.accent
                        : Color(project.color),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            durationLabel(context, session.actualSeconds),
                            style: TextStyle(
                              color: context.accentText,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: LumenLayout.subtitleGap),
                      Text(
                        '${clockLabel(session.startedAt)} – ${clockLabel(session.endedAt)}${sameDay(session.startedAt, session.endedAt) ? '' : context.l10n.copyeb2f42ff32}${project == null ? '' : '  ·  ${project.name}'}',
                        style: TextStyle(fontSize: 11, color: context.muted),
                      ),
                      if (session.intervals == null)
                        Padding(
                          padding: const EdgeInsets.only(
                            top: LumenLayout.subtitleGap,
                          ),
                          child: Text(
                            context.t(
                              '暂停区间未知，分时估算',
                              'Pause intervals unknown · time split estimated',
                            ),
                            style: TextStyle(
                              fontSize: 10,
                              color: context.muted,
                            ),
                          ),
                        ),
                      if (session.note.isNotEmpty) ...[
                        const SizedBox(height: LumenLayout.titleGap),
                        Text(
                          session.note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.muted,
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (session.rating != null || !session.completed)
                        Padding(
                          padding: const EdgeInsets.only(
                            top: LumenLayout.subtitleGap,
                          ),
                          child: Row(
                            children: [
                              if (session.rating != null)
                                ...List.generate(
                                  session.rating!.clamp(0, 5),
                                  (_) => Icon(
                                    Icons.star_rounded,
                                    size: 11,
                                    color: context.accentText,
                                  ),
                                ),
                              if (!session.completed)
                                Text(
                                  context.l10n.copybdc91e75e7,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: context.muted,
                                  ),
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

class FocusTimeline extends StatelessWidget {
  const FocusTimeline({
    super.key,
    required this.records,
    required this.projects,
  });
  final List<FocusSession> records;
  final List<FocusProject> projects;

  @override
  Widget build(BuildContext context) {
    final grouped = <DateTime, List<FocusSession>>{};
    for (final record in records) {
      grouped.putIfAbsent(dayStart(record.startedAt), () => []).add(record);
    }
    final days = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final day in days) ...[
          if (day != days.first) const SizedBox(height: LumenLayout.cardGap),
          Padding(
            padding: const EdgeInsets.only(bottom: LumenLayout.titleGap),
            child: Row(
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: context.accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  sameDay(day, DateTime.now())
                      ? context.l10n.copy76c71c02ea
                      : context.l10n.message68609cc2(
                          (day.month).toString(),
                          (day.day).toString(),
                        ),
                  style: TextStyle(color: context.muted, fontSize: 12),
                ),
                const Spacer(),
                Text(
                  durationLabel(
                    context,
                    grouped[day]!.fold(
                      0,
                      (sum, session) => sum + session.actualSeconds,
                    ),
                  ),
                  style: TextStyle(color: context.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          ...grouped[day]!.map(
            (record) => FocusRecordTile(session: record, projects: projects),
          ),
        ],
      ],
    );
  }
}

Future<void> showFocusRecords(
  BuildContext context, {
  required StatsRange range,
  required String title,
}) => showGlassSheet<void>(
  context,
  builder: (_) => _FocusRecordsSheet(range: range, title: title),
);

class _FocusRecordsSheet extends ConsumerWidget {
  const _FocusRecordsSheet({required this.range, required this.title});
  final StatsRange range;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(sessionsProvider);
    final projects =
        ref.watch(projectsProvider).asData?.value ?? <FocusProject>[];
    final records = FocusStatistics(sessions.asData?.value ?? <FocusSession>[])
        .records(range: range);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 16, 8),
            child: LumenSheetHeader(
              title: title,
              trailing: IconButton(
                tooltip: context.l10n.copyf2a820f96a,
                onPressed: () =>
                    showRecordEditor(context, initialDate: range.start),
                icon: Icon(Icons.add_rounded, color: context.accentText),
              ),
            ),
          ),
          Expanded(
            child: sessions.isLoading
                ? const Center(child: CircularProgressIndicator())
                : sessions.hasError
                ? Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(sessionsProvider),
                      child: Text(context.l10n.copy4152ea98f9),
                    ),
                  )
                : records.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.hourglass_empty_rounded,
                          color: context.muted,
                          size: 32,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          context.l10n.copy744e9ac782,
                          style: TextStyle(color: context.muted),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => showRecordEditor(
                            context,
                            initialDate: range.start,
                          ),
                          child: Text(context.l10n.copy8b3d5bc2b6),
                        ),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
                    child: FocusTimeline(records: records, projects: projects),
                  ),
          ),
        ],
      ),
    );
  }
}
