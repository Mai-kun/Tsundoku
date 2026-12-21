/// Shows daily activity in a 53-week grid starting on Monday.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';

class _Cell {
  final DateTime? date;
  final String? iso;
  final num count;
  const _Cell(this.date, this.iso, this.count);

  static const _Cell empty = _Cell(null, null, 0);
}

Color _intensity(num count, TsundokuTheme theme) {
  final r = theme.roles;
  if(count == 0) return r.track;
  // Increase luminance separation as activity grows, always starting with
  // a tested chart mark. The legend uses these same steps.
  final level = count <= 2 ? 0 : count <= 5 ? 1 : count <= 9 ? 2 : 3;
  return Color.lerp(r.c2,r.text,level / 3)!;
}

class ActivityHeatmap extends ConsumerWidget {
  /// Counts activity by ISO calendar date.
  final Map<String, num> dailyActivity;

  /// Allows deterministic tests to supply the current date.
  final DateTime? today;

  const ActivityHeatmap({super.key, required this.dailyActivity, this.today});

  static const double _gap = 4;
  static const double _minGridWidth = 760; // min-w-[760px]

  static final Set<String> _initializedLocales = <String>{};
  static final Map<String, DateFormat> _tooltipFormats = <String, DateFormat>{};

  static String _isoDay(DateTime date) {
    final m = date.month < 10 ? '0${date.month}' : '${date.month}';
    final d = date.day < 10 ? '0${date.day}' : '${date.day}';
    return '${date.year}-$m-$d';
  }

  List<_Cell> _cells(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final days = <_Cell>[];
    for (var i = 0; i < 365; i++) {
      final date = DateTime(today.year, today.month, today.day - 364 + i);
      final iso = _isoDay(date);
      days.add(_Cell(date, iso, dailyActivity[iso] ?? 0));
    }
    // Offset the first week to start on Monday.
    final mondayOffset = (days.first.date!.weekday % 7 + 6) % 7;
    return [...List.filled(mondayOffset, _Cell.empty), ...days];
  }

  String _formatDate(DateTime date, Locale locale) {
    final loc = locale.wire;
    final fmt = _tooltipFormats.putIfAbsent(loc, () {
      if (_initializedLocales.add(loc)) {
        initializeDateFormatting(loc, null);
      }
      return DateFormat('d MMM y', loc);
    });
    return fmt.format(date);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final th = TsundokuTheme.of(context);
    final cells = _cells(today ?? DateTime.now().toUtc());
    final totalActivity = dailyActivity.values
        .fold<num>(0, (s, c) => s + c)
        .round();
    final totalLabel = t.stats.heatmapTotal(count: totalActivity);

    return TsundokuPanel(
      child:Column(
        crossAxisAlignment:CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children:[
          Wrap(alignment:WrapAlignment.spaceBetween,spacing:Workspace.field,
              runSpacing:Workspace.tight, children:[
            Text(t.stats.heatmapTitle,style:Theme.of(context).textTheme.titleMedium),
            Text(totalLabel,style:Theme.of(context).textTheme.labelMedium?.copyWith(color:th.textMuted)),
          ]),
          const SizedBox(height:Workspace.inset),
          LayoutBuilder(
            builder: (context, constraints) {
              final available = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : _minGridWidth;
              final gridWidth = available < _minGridWidth
                  ? _minGridWidth
                  : available;
              final cellSize = (gridWidth - 52 * _gap) / 53;
              final grid = RepaintBoundary(
                child: Row(
                  children: [
                    for (var w = 0; w < 53; w++)
                      Padding(
                        padding: EdgeInsets.only(left: w == 0 ? 0 : _gap),
                        child: Column(
                          children: [
                            for (var d = 0; d < 7; d++)
                              Builder(
                                builder: (context) {
                                  if (w * 7 + d >= cells.length) {
                                    return SizedBox(
                                      width: cellSize,
                                      height: cellSize,
                                    );
                                  }
                                  final cell = cells[w * 7 + d];
                                  if (cell.date == null) {
                                    return SizedBox(
                                      width: cellSize,
                                      height: cellSize,
                                    );
                                  }
                                  return Tooltip(
                                    message: t.stats.heatmapTooltip(
                                      date: _formatDate(cell.date!, locale),
                                      count: cell.count.round(),
                                    ),
                                    child: Container(
                                      margin: const EdgeInsets.all(2), // m-0.5
                                      width: cellSize - 4,
                                      height: cellSize - 4,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(2),
                                        color: _intensity(
                                          cell.count,
                                          th,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
              if (available < _minGridWidth) {
                // overflow-x-auto.
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: _minGridWidth,
                    height: 7 * cellSize,
                    child: grid,
                  ),
                );
              }
              return SizedBox(height: 7 * cellSize, child: grid);
            },
          ),
          const SizedBox(height: 8),
          Wrap(alignment:WrapAlignment.end,crossAxisAlignment:WrapCrossAlignment.center,children:[
                  Text(
                    t.stats.less,
                    style: TextStyle(
                      fontSize: 12,
                      color: th.roles.muted,
                    ),
                  ),
                  const SizedBox(width: Workspace.tight),
                  for(final level in [0,1,3,6,10]) ...[
                    Container(
                      width: 12, // size-3
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        color: _intensity(level, th),
                      ),
                    ),
                    const SizedBox(width: Workspace.tight),
                  ],
                  Text(
                    t.stats.more,
                    style: TextStyle(
                      fontSize: 12,
                      color: th.roles.muted,
                    ),
                  ),
                ],
              ),
        ],
      ),
    );
  }
}
