/// Shows daily activity in a 53-week grid starting on Monday.
library;

import 'package:material_ui/material_ui.dart';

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

Color _intensity(num count, Color accentBright) {
  if (count == 0) return Colors.white.withAlpha(10); // bg-white/[0.04]
  if (count <= 2) return accentBright.withAlpha((255 * 0.35).round());
  if (count <= 5) return accentBright.withAlpha((255 * 0.65).round());
  if (count <= 9) return accentBright;
  return const Color(0xFF818CF8); // bg-[#818cf8]
}

class ActivityHeatmap extends ConsumerWidget {
  /// Counts activity by ISO calendar date.
  final Map<String, num> dailyActivity;

  /// Allows deterministic tests to supply the current date.
  final DateTime? today;

  const ActivityHeatmap({super.key, required this.dailyActivity, this.today});

  static const double _gap = 4; // gap-1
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

    return Container(
      padding: const EdgeInsets.all(20), // p-5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: Colors.white.withAlpha(13)), // white/5
        color: const Color(0xFF151A26), // bg-[#151a26]
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                t.stats.heatmapTitle,
                style: const TextStyle(
                  fontSize: 16, // text-base
                  fontWeight: FontWeight.w600, // font-semibold
                  letterSpacing: -0.4, // tracking-tight
                  color: Colors.white,
                ),
              ),
              Text(
                totalLabel,
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFA5B4FC), // text-[#a5b4fc]
                ),
              ),
            ],
          ),
          const SizedBox(height: 16), // mb-4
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
                                          th.accentBright,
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
          const SizedBox(height: 8), // mt-2
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Row(
                children: [
                  Text(
                    t.stats.less,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF94A3B8), // text-slate-400
                    ),
                  ),
                  const SizedBox(width: 6), // gap-1.5
                  for (final color in [
                    Colors.white.withAlpha(10), // bg-white/[0.04]
                    th.accentBright.withAlpha(
                      (255 * 0.35).round(),
                    ), // bg-accent-bright/35
                    th.accentBright.withAlpha(
                      (255 * 0.65).round(),
                    ), // bg-accent-bright/65
                    th.accentBright, // bg-accent-bright
                    const Color(0xFF818CF8), // bg-[#818cf8]
                  ]) ...[
                    Container(
                      width: 12, // size-3
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2), // rounded-[2px]
                        color: color,
                      ),
                    ),
                    const SizedBox(width: 6), // gap-1.5
                  ],
                  Text(
                    t.stats.more,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF94A3B8), // text-slate-400
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
