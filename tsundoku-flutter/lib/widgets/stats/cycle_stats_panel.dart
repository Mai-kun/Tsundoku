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
    final theme =
        Theme.of(context).extension<TsundokuTheme>() ?? TsundokuTheme.obsidian;
    return Material(
      color: theme.bgCard,
      borderRadius: BorderRadius.circular(12),
      child: ExpansionTile(
        title: Text(t.cycleStats.title),
        leading: const Icon(LucideIcons.history),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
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
          spacing: 8,
          runSpacing: 8,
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
        const SizedBox(height: 12),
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
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(child: Text(label)),
                          const SizedBox(width: 8),
                          Text(
                            '$value',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    counter(labels.works, 'completedWorks'),
                    counter(labels.cycles, 'completedCycles'),
                    counter(labels.repeated, 'repeatedCompletions'),
                    counter(labels.dropped, 'droppedCycles'),
                    counter(labels.unknown, 'undatedCompletions'),
                    const SizedBox(height: 8),
                    Text(labels.help),
                    const Divider(height: 24),
                    Text(
                      labels.activity,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    counter(t.stats.pages, 'lifetimePages'),
                    counter(t.stats.chapters, 'lifetimeChapters'),
                    counter(labels.volumes, 'lifetimeVolumes'),
                    counter(t.stats.episodes, 'lifetimeEpisodes'),
                    counter(labels.minutes, 'estimatedViewingMinutes'),
                    counter(labels.manual, 'manualGameHours'),
                    counter(labels.steam, 'steamHours'),
                    const SizedBox(height: 8),
                    Text(labels.units),
                  ],
                );
              },
            ),
      ],
    );
  }
}
