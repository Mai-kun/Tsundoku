import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';

typedef _Period = ({int? year, int? month, int refreshKey, int revision});

final _cycleStats = FutureProvider.autoDispose
    .family<Map<String, dynamic>, _Period>((ref, period) async {
      final token = CancelToken();
      ref.onDispose(() => token.cancel());
      return ref
          .watch(apiClientProvider)
          .requestJson<Map<String, dynamic>>(
            '/api/media/cycle-stats',
            query: {'year': ?period.year, 'month': ?period.month},
            cancelToken: token,
          );
    });

/// Request historical aggregates only on demand. A scope switch in the legacy
/// charts does not alter the definition of a completed attempt.
class CycleStatsPanel extends ConsumerWidget {
  const CycleStatsPanel({super.key, required this.refreshKey});
  final int refreshKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Workspace.panelRadius),
      side: BorderSide(color: theme.borderSubtle),
    );
    return Material(
      color: theme.bgCard,
      borderRadius: BorderRadius.circular(Workspace.panelRadius),
      child: ExpansionTile(
        shape: shape,
        collapsedShape: shape,
        tilePadding: EdgeInsets.symmetric(horizontal: theme.padding),
        title: Text(
          t.cycleStats.title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        leading: const Icon(LucideIcons.history, size: Workspace.icon),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: EdgeInsets.fromLTRB(
          theme.padding,
          Workspace.related,
          theme.padding,
          theme.padding,
        ),
        children: [_Counters(refreshKey: refreshKey)],
      ),
    );
  }
}

class _Counters extends ConsumerStatefulWidget {
  const _Counters({required this.refreshKey});
  final int refreshKey;

  @override
  ConsumerState<_Counters> createState() => _CountersState();
}

class _CountersState extends ConsumerState<_Counters> {
  int? _year;
  int? _month;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final labels = t.cycleStats;
    final theme = TsundokuTheme.of(context);
    final type = Theme.of(context).textTheme;
    final helpStyle = type.bodySmall?.copyWith(color: theme.textMuted);
    final months = t.stats.months;
    final choices = [
      labels.whole,
      months.jan,
      months.feb,
      months.mar,
      months.apr,
      months.may,
      months.jun,
      months.jul,
      months.aug,
      months.sep,
      months.oct,
      months.nov,
      months.dec,
    ];
    final request = _cycleStats((
      year: _year,
      month: _month,
      revision: ref.watch(serverDataRevisionProvider),
      refreshKey: widget.refreshKey,
    ));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: Workspace.related,
          runSpacing: Workspace.related,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text(labels.all),
              selected: _year == null,
              onSelected: (_) => setState(() {
                _year = null;
                _month = null;
              }),
            ),
            ChoiceChip(
              label: Text(labels.year),
              selected: _year != null,
              onSelected: (_) => setState(() => _year ??= DateTime.now().year),
            ),
            if (_year case final year?)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: labels.previous,
                    onPressed: year > 1
                        ? () => setState(() => _year = year - 1)
                        : null,
                    icon: const Icon(LucideIcons.chevronLeft),
                  ),
                  Flexible(child: Text('$year')),
                  IconButton(
                    tooltip: labels.next,
                    onPressed: year < 9999
                        ? () => setState(() => _year = year + 1)
                        : null,
                    icon: const Icon(LucideIcons.chevronRight),
                  ),
                ],
              ),
            if (_year != null)
              SizedBox(
                width: 184,
                child: DropdownButtonFormField<int>(
                  initialValue: _month ?? 0,
                  isExpanded: true,
                  items: [
                    for (var i = 0; i < choices.length; i++)
                      DropdownMenuItem(value: i, child: Text(choices[i])),
                  ],
                  onChanged: (value) =>
                      setState(() => _month = value == 0 ? null : value),
                ),
              ),
          ],
        ),
        const SizedBox(height: Workspace.inset),
        ref
            .watch(request)
            .when(
              skipLoadingOnRefresh: false,
              loading: () =>
                  LinearProgressIndicator(semanticsLabel: t.common.loading),
              error: (error, _) => Column(
                children: [
                  Text(errorMessage(error, locale)),
                  TextButton(
                    onPressed: () => ref.invalidate(request),
                    child: Text(t.common.retry),
                  ),
                ],
              ),
              data: (stats) {
                Widget counter(String label, String key) {
                  final value = stats[key];
                  if (value is! int) return const SizedBox.shrink();
                  return MergeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: Workspace.tight,
                      ),
                      child: Row(
                        children: [
                          if (key == 'repeatedCompletions') ...[
                            CustomPaint(
                              painter: _RepeatHatch(
                                theme.roles.c1,
                                theme.bgCard,
                              ),
                              child: const SizedBox.square(
                                dimension: Workspace.field,
                              ),
                            ),
                            const SizedBox(width: Workspace.related),
                          ],
                          Expanded(child: Text(label)),
                          const SizedBox(width: Workspace.field),
                          Text(
                            '$value',
                            style: type.titleMedium?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final completed = stats['completedCycles'];
                final repeated = stats['repeatedCompletions'];
                final roles = theme.roles;
                final completions = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (completed is int &&
                        completed > 0 &&
                        repeated is int &&
                        repeated >= 0 &&
                        repeated <= completed)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: Workspace.related,
                        ),
                        // This compares repeat completions with *all* completions.
                        // Unique works in the period remain a separate metric.
                        child: Semantics(
                          label: labels.repeated,
                          value: '$repeated / $completed',
                          child: SizedBox(
                            height: Workspace.field,
                            child: Row(
                              children: [
                                if (completed > repeated)
                                  Expanded(
                                    flex: completed - repeated,
                                    child: ColoredBox(
                                      color: roles.c0,
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                if (repeated > 0)
                                  Expanded(
                                    flex: repeated,
                                    child: CustomPaint(
                                      painter: _RepeatHatch(
                                        roles.c1,
                                        roles.card,
                                      ),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    counter(labels.works, 'completedWorks'),
                    counter(labels.cycles, 'completedCycles'),
                    counter(labels.repeated, 'repeatedCompletions'),
                    counter(labels.dropped, 'droppedCycles'),
                    counter(labels.unknown, 'undatedCompletions'),
                    const SizedBox(height: Workspace.related),
                    Text(labels.help, style: helpStyle),
                  ],
                );
                final lifetime = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(labels.activity, style: type.titleMedium),
                    const SizedBox(height: Workspace.related),
                    counter(t.stats.pages, 'lifetimePages'),
                    counter(t.stats.chapters, 'lifetimeChapters'),
                    counter(labels.volumes, 'lifetimeVolumes'),
                    counter(t.stats.episodes, 'lifetimeEpisodes'),
                    counter(labels.minutes, 'estimatedViewingMinutes'),
                    counter(labels.manual, 'manualGameHours'),
                    counter(labels.steam, 'steamHours'),
                    const SizedBox(height: Workspace.related),
                    Text(labels.units, style: helpStyle),
                  ],
                );
                return LayoutBuilder(
                  builder: (context, constraints) {
                    // Give each group room for the localized label and value.
                    if (constraints.maxWidth <
                        MediaQuery.textScalerOf(context).scale(800)) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          completions,
                          const SizedBox(height: Workspace.group),
                          lifetime,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: completions),
                        const SizedBox(width: Workspace.section),
                        Expanded(child: lifetime),
                      ],
                    );
                  },
                );
              },
            ),
      ],
    );
  }
}

class _RepeatHatch extends CustomPainter {
  const _RepeatHatch(this.mark, this.gap);
  final Color mark;
  final Color gap;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawRect(bounds, Paint()..color = mark);
    final pen = Paint()
      ..color = gap
      ..strokeWidth = Workspace.micro;
    for (double x = -size.height; x <= size.width; x += Workspace.related) {
      canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), pen);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RepeatHatch oldDelegate) =>
      oldDelegate.mark != mark || oldDelegate.gap != gap;
}
