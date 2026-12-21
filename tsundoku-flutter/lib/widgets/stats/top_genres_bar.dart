library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';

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
    final theme = TsundokuTheme.of(context);

    final roles = theme.roles;
    final palette = [roles.c0, roles.c1, roles.c2, roles.c3, roles.c4];

    final currentGenres =
        _filteredGenresCache[_selectedType] ?? const <GenreItem>[];
    final displayGenres = currentGenres.length > 8
        ? currentGenres.sublist(0, 8)
        : currentGenres;

    return TsundokuPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: Workspace.related,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                LucideIcons.sparkles,
                size: Workspace.iconSmall,
                color: theme.textMuted,
              ),
              Text(
                t.stats.topGenres,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          SizedBox(height: theme.gap),
          Wrap(
            spacing: Workspace.related,
            runSpacing: Workspace.tight,
            children: [
              for (final cat in _categories)
                ChoiceChip(
                  label: Text(t['stats.genreCategories.$cat'] as String),
                  selected: cat == _selectedType,
                  onSelected: (_) => setState(() => _selectedType = cat),
                ),
            ],
          ),
          SizedBox(height: theme.padding),

          RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              key: ValueKey(_selectedType),
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: theme.motion(Workspace.quick),
              curve: Curves.easeOutCubic,
              builder: (context, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Workspace.tight),
                    child: Container(
                      height: 12, // h-3
                      width: double.infinity,
                      color: theme.roles.line,
                      child: displayGenres.isEmpty
                          ? ColoredBox(color: theme.roles.line)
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
                  const SizedBox(height: 16),

                  if (displayGenres.isEmpty)
                    Container(
                      constraints: const BoxConstraints(minHeight: 104),
                      alignment: Alignment.center,
                      child: Text(
                        t.stats.noGenresInCategory,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.textSecondary,
                        ),
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final cols =
                            (width /
                                    MediaQuery.textScalerOf(context).scale(208))
                                .floor()
                                .clamp(1, 4)
                                .toInt();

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
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: theme.roles.text,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${item.count}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.textSecondary,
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
                                ),
                                decoration: BoxDecoration(
                                  color: theme.roles.line,
                                  borderRadius: BorderRadius.circular(
                                    4,
                                  ), // rounded
                                ),
                                child: Text(
                                  '${item.percentage.round()}%',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: theme.textSecondary,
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
                              if (i > 0) const SizedBox(height: 12),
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
}
