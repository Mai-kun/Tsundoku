library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

/// `{ monthYear: '2026-01', count: 5 }`.
typedef MonthlyCompletionItem = MonthCompletion;

class MonthlyActivityChart extends ConsumerWidget {
  final List<MonthlyCompletionItem> completions;

  const MonthlyActivityChart({super.key, this.completions = const []});

  static final Set<String> _initializedLocales = <String>{};
  static final Map<String, DateFormat> _monthFormats = <String, DateFormat>{};

  static String _formatMonth(String monthYear, Locale locale) {
    final date = DateTime.tryParse('$monthYear-01');
    if (date == null) return monthYear;
    final loc = locale.wire;
    final fmt = _monthFormats.putIfAbsent(loc, () {
      if (_initializedLocales.add(loc)) {
        initializeDateFormatting(loc, null);
      }
      return DateFormat('MMM', loc);
    });
    return fmt.format(date);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ink = TsundokuTheme.of(context).roles;
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final totalCompletions = completions.fold<int>(0, (s, c) => s + c.count);
    final maxCount = completions.fold<int>(
      0,
      (m, c) => c.count > m ? c.count : m,
    );
    final maxEffective = maxCount < 1 ? 1 : maxCount;

    return TsundokuPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: Workspace.field,
            runSpacing: Workspace.tight,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                LucideIcons.calendarDays,
                size: Workspace.iconSmall,
                color: ink.muted,
              ),
              Text(
                t.stats.monthlyActivity,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                t.stats.completedInYear(count: totalCompletions),
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: ink.muted),
              ),
            ],
          ),
          const SizedBox(height: Workspace.inset),
          LayoutBuilder(
            builder: (context, constraints) {
              final available = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : 340.0;
              final measuredWidth =
                  completions.length *
                  MediaQuery.textScalerOf(context).scale(52);
              final chartWidth = measuredWidth < 340 ? 340.0 : measuredWidth;
              final maxBarWidth = MediaQuery.textScalerOf(context)
                  .scale(Workspace.spacious);
              Widget chart = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 176, // h-44
                    padding: const EdgeInsets.only(
                      top: 24,
                      bottom: 8,
                    ), // pt-6 pb-2
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final c in completions)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              // A sparse response must not stretch a single
                              // month into a panel-wide block of color.
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: maxBarWidth,
                                  ),
                                  child: _MonthColumn(
                                    item: c,
                                    maxCount: maxEffective,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: ink.line)),
                    ),
                    padding: const EdgeInsets.only(top: 8), // pt-2
                    child: Row(
                      children: [
                        for (final c in completions)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Text(
                                _formatMonth(c.monthYear, locale),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: ink.muted,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
              return chartWidth > available
                  ? SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(width: chartWidth, child: chart),
                    )
                  : chart;
            },
          ),
        ],
      ),
    );
  }
}

class _MonthColumn extends ConsumerWidget {
  final MonthlyCompletionItem item;
  final int maxCount;

  const _MonthColumn({required this.item, required this.maxCount});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ink = TsundokuTheme.of(context).roles;
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final heightPercent = (item.count / maxCount) * 100;

    if (item.count > 0) {
      final message = _tooltip(item, t, locale);
      return Focus(
        child: Builder(
          builder: (context) => DecoratedBox(
            decoration: BoxDecoration(
              border: Focus.of(context).hasFocus
                  ? Border.all(color: ink.ring, width: Workspace.focusWidth)
                  : null,
            ),
            child: Tooltip(
              message: message,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${item.count}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: ink.text,
                      fontFeatures: const [
                        FontFeature.tabularFigures(), // tabular-nums
                      ],
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: heightPercent / 100,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                            color: ink.c0,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        height: 4,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.vertical(top: Radius.circular(2)),
          color: ink.line,
        ),
      ),
    );
  }

  String _tooltip(MonthlyCompletionItem item, Translations t, Locale locale) {
    final date = DateTime.tryParse('${item.monthYear}-01');
    final formattedDate = date == null
        ? item.monthYear
        : DateFormat('MMM y', locale.wire).format(date);
    return t.stats.completedOnDateTooltip(
      date: formattedDate,
      completedText: t.stats.completedTooltip(count: item.count),
    );
  }
}
