library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/entities/media/model/genre_label.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

typedef GenreItem = GenreCount;

class TopGenresBar extends ConsumerStatefulWidget {
  final List<GenreItem> genres;
  final Map<String, List<GenreItem>> genresByType;

  const TopGenresBar({
    super.key,
    this.genres = const [],
    this.genresByType = const {},
  });

  @override
  ConsumerState<TopGenresBar> createState() => _TopGenresBarState();
}

class _TopGenresBarState extends ConsumerState<TopGenresBar> {
  String _selectedType = 'all';
  Map<String, List<GenreItem>> _filteredGenresCache = const {};

  static const List<String> _categories = [
    'all',
    'game',
    'movie',
    'series',
    'anime',
    'manga',
    'book',
  ];

  @override
  void initState() {
    super.initState();
    _rebuildFilteredCache();
  }

  @override
  void didUpdateWidget(covariant TopGenresBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.genres, widget.genres) ||
        !identical(oldWidget.genresByType, widget.genresByType)) {
      _rebuildFilteredCache();
    }
  }

  void _rebuildFilteredCache() {
    final next = <String, List<GenreItem>>{
      'all': [
        for (final g in widget.genres)
          if (!isMediaTypeGenre(g.genre)) g,
      ],
    };
    for (final entry in widget.genresByType.entries) {
      next[entry.key] = [
        for (final g in entry.value)
          if (!isMediaTypeGenre(g.genre)) g,
      ];
    }
    _filteredGenresCache = next;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final theme =
        Theme.of(context).extension<TsundokuTheme>() ?? TsundokuTheme.obsidian;

    final palette = [
      theme.chartAmber,
      theme.chartCyan,
      theme.chartIndigo,
      theme.chartRose,
      theme.chartBlue,
      theme.chartPink,
      theme.chartEmerald,
      theme.chartViolet,
    ];

    final currentGenres =
        _filteredGenresCache[_selectedType] ?? const <GenreItem>[];
    final displayGenres = currentGenres.length > 8
        ? currentGenres.sublist(0, 8)
        : currentGenres;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF151A26), // bg-[#151a26]
        border: Border.all(color: Colors.white.withAlpha(13)), // border-white/5
        borderRadius: BorderRadius.circular(12), // rounded-xl
      ),
      padding: const EdgeInsets.all(20), // p-5
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 640;

              final titleWidget = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.sparkles,
                    size: 16,
                    color: Color(0xFFFBBF24), // text-amber-400
                  ),
                  const SizedBox(width: 8), // gap-2
                  Text(
                    t.stats.topGenres,
                    style: const TextStyle(
                      fontSize: 16, // text-base
                      fontWeight: FontWeight.w600, // font-semibold
                      letterSpacing: -0.4, // tracking-tight
                      color: Colors.white,
                    ),
                  ),
                ],
              );

              Widget buildSelector(bool isWide) {
                final selectedIdx = _categories
                    .indexOf(_selectedType)
                    .clamp(0, _categories.length - 1);

                if (isWide) {
                  return Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(8), // bg-white/[0.03]
                      borderRadius: BorderRadius.circular(8), // rounded-lg
                    ),
                    padding: const EdgeInsets.all(4), // p-1
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final cellWidth = box.maxWidth / _categories.length;
                        return Stack(
                          children: [
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              left: cellWidth * selectedIdx,
                              top: 0,
                              bottom: 0,
                              width: cellWidth,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: theme.accentBright.withAlpha(77),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                for (final cat in _categories)
                                  Expanded(
                                    child: _buildCategoryBtn(cat, theme, t),
                                  ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  );
                }
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(8), // bg-white/[0.03]
                    borderRadius: BorderRadius.circular(8), // rounded-lg
                  ),
                  padding: const EdgeInsets.all(4), // p-1
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final cellWidth = box.maxWidth / 4;
                      final rowIdx = selectedIdx < 4 ? 0 : 1;
                      final colIdx = selectedIdx % 4;
                      return Stack(
                        children: [
                          AnimatedPositioned(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            left: cellWidth * colIdx,
                            top: rowIdx * 36.0,
                            width: cellWidth,
                            height: 32,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: theme.accentBright.withAlpha(77),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  for (var i = 0; i < 4; i++)
                                    Expanded(
                                      child: _buildCategoryBtn(
                                        _categories[i],
                                        theme,
                                        t,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4), // gap-1
                              Row(
                                children: [
                                  for (var i = 4; i < 7; i++)
                                    Expanded(
                                      child: _buildCategoryBtn(
                                        _categories[i],
                                        theme,
                                        t,
                                      ),
                                    ),
                                  const Expanded(child: SizedBox.shrink()),
                                ],
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                );
              }

              if (isWide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        titleWidget,
                        const SizedBox(width: 12),
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: buildSelector(true),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              } else {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleWidget,
                    const SizedBox(height: 12),
                    buildSelector(false),
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 16), // mb-4

          RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              key: ValueKey(_selectedType),
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              builder: (context, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9999),
                    child: Container(
                      height: 12, // h-3
                      width: double.infinity,
                      color: Colors.white.withAlpha(13), // bg-white/5
                      child: displayGenres.isEmpty
                          ? ColoredBox(color: Colors.white.withAlpha(13))
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final w = constraints.maxWidth;
                                var usedW = 0.0;

                                return Row(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < displayGenres.length;
                                      i++
                                    )
                                      Builder(
                                        builder: (context) {
                                          final item = displayGenres[i];
                                          final pct = item.percentage.clamp(
                                            0.0,
                                            100.0,
                                          );
                                          final rawW = w * (pct / 100);
                                          final segW = rawW.clamp(
                                            0.0,
                                            (w - usedW).clamp(0.0, w),
                                          );
                                          usedW += segW;

                                          final color =
                                              palette[i % palette.length];
                                          final label = genreLabel(
                                            item.genre,
                                            t,
                                            locale,
                                          );

                                          return SizedBox(
                                            width: segW,
                                            height: 12,
                                            child: Tooltip(
                                              message:
                                                  '$label: ${item.percentage.round()}%',
                                              child: ColoredBox(color: color),
                                            ),
                                          );
                                        },
                                      ),
                                  ],
                                );
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: 16), // mt-4

                  if (displayGenres.isEmpty)
                    Container(
                      constraints: const BoxConstraints(minHeight: 104),
                      alignment: Alignment.center,
                      child: Text(
                        t.stats.noGenresInCategory,
                        style: TextStyle(
                          fontSize: 12, // text-xs
                          color: theme.textSecondary, // text-muted
                        ),
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final cols = width >= 768
                            ? 4
                            : width >= 640
                            ? 3
                            : 2;

                        Widget buildGenreCard(GenreItem item, int index) {
                          final color = palette[index % palette.length];
                          final label = genreLabel(item.genre, t, locale);

                          return Row(
                            children: [
                              Container(
                                width: 10, // size-2.5
                                height: 10,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  label,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14, // text-sm
                                    fontWeight: FontWeight.w500, // font-medium
                                    color: Color(0xFFE2E8F0), // text-slate-200
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${item.count}',
                                style: TextStyle(
                                  fontSize: 12, // text-xs
                                  color: theme.textSecondary, // text-slate-400
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ), // px-1 py-0.5
                                decoration: BoxDecoration(
                                  color: Colors.white.withAlpha(
                                    13,
                                  ), // bg-white/5
                                  borderRadius: BorderRadius.circular(
                                    4,
                                  ), // rounded
                                ),
                                child: Text(
                                  '${item.percentage.round()}%',
                                  style: TextStyle(
                                    fontSize: 10, // text-[10px]
                                    color:
                                        theme.textSecondary, // text-slate-400
                                  ),
                                ),
                              ),
                            ],
                          );
                        }

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (
                              var i = 0;
                              i < displayGenres.length;
                              i += cols
                            ) ...[
                              if (i > 0) const SizedBox(height: 12), // gap-3
                              Row(
                                children: [
                                  for (var c = 0; c < cols; c++) ...[
                                    if (c > 0) const SizedBox(width: 12),
                                    if (i + c < displayGenres.length)
                                      Expanded(
                                        child: buildGenreCard(
                                          displayGenres[i + c],
                                          i + c,
                                        ),
                                      )
                                    else
                                      const Expanded(child: SizedBox.shrink()),
                                  ],
                                ],
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBtn(String cat, TsundokuTheme theme, Translations t) {
    final isSelected = _selectedType == cat;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() {
          _selectedType = cat;
        });
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          height: 32, // h-8
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4), // px-1
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            style: TextStyle(
              fontSize: 12, // text-xs
              fontWeight: FontWeight.w500, // font-medium
              color: isSelected
                  ? Colors.white
                  : const Color(0xFF94A3B8), // text-slate-400
            ),
            child: Text(
              t['stats.genreCategories.$cat'] as String,
              maxLines: 1,
              overflow: TextOverflow.clip,
            ),
          ),
        ),
      ),
    );
  }
}
