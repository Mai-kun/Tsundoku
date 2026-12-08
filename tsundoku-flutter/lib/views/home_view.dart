/// 1:1 port of `mediatracker-ui/src/views/HomeView.svelte`.
///
/// Главная: три секции (inProgress/planned/completed из getMedia), панель
/// управления (группировка status/type/none, категории + вынесенные,
/// фильтр времени с кастомным вводом, 🎲-рандомайзер, поиск, лимит секций,
/// сортировка updated/created/oldest/rating/title), чипы активных фильтров,
/// сводка времени, stale-бейдж → StaleBacklogModal (Фаза 5 — колбек
/// onOpenStaleBacklog, решение #40).
///
/// Секции — слайверы (решение #37): вью возвращает список слайверов.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../entities/media/model/media_labels.dart';
import '../entities/media/model/progress_rules.dart' show writeCardProgress;
import '../entities/media/model/stale_triage.dart';
import '../entities/media/model/time_budget.dart';
import '../features/update-progress/optimistic_progress.dart';
import '../shared/api/api.dart';
import '../shared/api/jobs_client.dart';
import '../shared/api/navigation_categories.dart';
import '../shared/i18n/index.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/types/enums.dart';
import '../shared/types/models.dart';
import '../shared/ui/button.dart';
import '../shared/ui/popover_menu.dart';
import '../shared/ui/segmented_control.dart';
import '../shared/ui/text_field.dart';
import '../shared/ui/toast.dart';
import '../shared/ui/total_badge.dart';
import '../shared/utils/swr_cache.dart';
import '../shared/utils/ui_settings.dart';
import '../views/category_model.dart' show LibrarySort;
import '../widgets/media-grid/media_grid.dart';

class HomePayload {
  final List<MediaItem> inProgress;
  final List<MediaItem> upNext;
  final List<MediaItem> recentlyCompleted;

  const HomePayload({
    required this.inProgress,
    required this.upNext,
    required this.recentlyCompleted,
  });
}

const String homeKey = 'home';
final SwrCache<HomePayload> homeCache = SwrCache<HomePayload>();

/// window-событие tsundoku:random-pick → сигнал-шина: App (контекст-меню
/// desktop) инкрементит, смонтированный HomeView слушает и отвечает пулом
/// экрана (решение #41).
final ValueNotifier<int> homeRandomPickSignal = ValueNotifier<int>(0);
final homeSearchSignal = ValueNotifier<String?>(null);

/// Home-local sort: `updated` leads with last activity.
typedef HomeSort = String;

typedef HomeCategoryFilter = String;
typedef HomeGroupingMode = String;

const String homeGroupStatus = 'status';
const String homeGroupType = 'type';
const String homeGroupNone = 'none';

IconData homeSortIcon(String sort) {
  switch (sort) {
    case 'updated':
      return LucideIcons.history;
    case 'created':
      return LucideIcons.calendarDays;
    case 'oldest':
      return LucideIcons.arrowUp;
    case 'rating':
      return LucideIcons.star;
    case 'title':
      return LucideIcons.type;
    default:
      return LucideIcons.history;
  }
}

IconData groupModeIcon(String mode) {
  switch (mode) {
    case homeGroupStatus:
      return LucideIcons.listChecks;
    case homeGroupType:
      return LucideIcons.layers;
    default:
      return LucideIcons.layoutGrid;
  }
}

class HomeView extends ConsumerStatefulWidget {
  final int refreshKey;
  final void Function(MediaItem item) onOpen;
  final VoidCallback onMediaChanged;
  final void Function(MediaItem item)? onEdit;

  /// StaleBacklogModal (Фаза 5) — App подключит (решение #40).
  final VoidCallback? onOpenStaleBacklog;
  final bool initiallyOpenTimeBudget;
  final bool active;

  const HomeView({
    super.key,
    required this.refreshKey,
    required this.onOpen,
    required this.onMediaChanged,
    this.onEdit,
    this.onOpenStaleBacklog,
    this.initiallyOpenTimeBudget = false,
    this.active = true,
  });

  @override
  ConsumerState<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends ConsumerState<HomeView> {
  List<MediaItem> _inProgress = const <MediaItem>[];
  List<MediaItem> _upNext = const <MediaItem>[];
  List<MediaItem> _recentlyCompleted = const <MediaItem>[];
  bool _loading = homeCache.peek(homeKey) == null;
  Object? _loadError;
  LibrarySort _sort = 'newest'; // persisted 'newest' → home 'updated'
  HomeGroupingMode _groupByMode = homeGroupStatus;
  int? _timeBudget;
  bool _showAll = false;
  String _searchQuery = '';
  String _debouncedSearch = '';
  HomeCategoryFilter _selectedCategory = 'all';
  int _requestSequence = 0;
  bool _hasLoaded = homeCache.peek(homeKey) != null;
  Timer? _searchDebounce;
  Timer? _skeletonTimer;
  Timer? _stuckReloadTimer;
  int? _prevRefreshKey;
  int _stuckReloadRevision = -1;
  String? _lastFetchEffectKey;

  // Memoized derived display state for 5000+ item hover/nav rebuilds.
  List<MediaItem>? _memoSourceInProgress;
  List<MediaItem>? _memoSourceUpNext;
  List<MediaItem>? _memoSourceCompleted;
  String? _memoViewKey;
  int _memoFilteredTotal = 0;
  int _memoTotalFitting = 0;
  int _memoTotalFinishable = 0;
  int _memoStaleCount = 0;
  List<MediaItem> _memoDisplayInProgress = const <MediaItem>[];
  List<MediaItem> _memoDisplayUpNext = const <MediaItem>[];
  List<MediaItem> _memoDisplayCompleted = const <MediaItem>[];
  List<({String key, String label, List<MediaItem> items})> _memoTypeGroups =
      const <({String key, String label, List<MediaItem> items})>[];
  List<MediaItem> _memoUnifiedList = const <MediaItem>[];

  void _randomPickListener() => _pickRandomTitle();

  void _useSearchSignal() {
    final query = homeSearchSignal.value;
    if (query == null) return;
    homeSearchSignal.value = null;
    updateSearchQuery(query);
  }

  @override
  void initState() {
    super.initState();
    homeRandomPickSignal.addListener(_randomPickListener);
    homeSearchSignal.addListener(_useSearchSignal);
    final cached = homeCache.peek(homeKey);
    if (cached != null) {
      _inProgress = cached.inProgress;
      _upNext = cached.upNext;
      _recentlyCompleted = cached.recentlyCompleted;
    }
    // The persisted library value "newest" maps to home's "updated".
    _sort = ref.read(uiSettingsProvider).sortOption == 'newest'
        ? 'updated'
        : ref.read(uiSettingsProvider).sortOption;
    _groupByMode = ref.read(uiSettingsProvider).groupByType
        ? homeGroupType
        : homeGroupStatus;
  }

  @override
  void dispose() {
    homeRandomPickSignal.removeListener(_randomPickListener);
    homeSearchSignal.removeListener(_useSearchSignal);
    _searchDebounce?.cancel();
    _skeletonTimer?.cancel();
    _stuckReloadTimer?.cancel();
    super.dispose();
  }

  TimeFitResult _evaluateItem(MediaItem item, int budget) {
    final settings = ref.read(uiSettingsProvider);
    return evaluateTimeFit(
      item,
      budget,
      settings.bookPageMinutes,
      settings.mangaChapterMinutes,
      locale: ref.read(i18nProvider).wire,
    );
  }

  // TYPE_ORDER: вынесенная категория идёт сразу после родительской
  // (book 6 → comics 6.5).
  double _typeOrder(String key) {
    const typeOrder = <String, double>{
      'game': 1,
      'anime': 2,
      'manga': 3,
      'movie': 4,
      'tvshow': 5,
      'book': 6,
    };
    final base = typeOrder[key];
    if (base != null) return base;
    final sub = ref
        .read(navigationCategoriesProvider.notifier)
        .promotedCategoryById(key);
    return sub != null
        ? (typeOrder[sub.parentType.toLowerCase()] ?? 99) + 0.5
        : 99;
  }

  int _sortTimestamp(MediaItem item, String currentSort) {
    if (currentSort == 'created' || currentSort == 'oldest') {
      return DateTime.tryParse(item.createdAt)?.millisecondsSinceEpoch ?? 0;
    }
    return DateTime.tryParse(
                item.lastActivityAt ?? item.updatedAt ?? item.createdAt)
            ?.millisecondsSinceEpoch ??
        0;
  }

  List<MediaItem> _sortItems(
      List<MediaItem> list, bool byType, String currentSort) {
    if (list.length <= 1) return List<MediaItem>.of(list);
    final useTime = currentSort != 'rating' && currentSort != 'title';
    final timestamps = useTime ? <String, int>{} : null;
    if (timestamps != null) {
      for (final item in list) {
        timestamps[item.id] = _sortTimestamp(item, currentSort);
      }
    }

    final sorted = [...list]..sort((a, b) {
        if (byType) {
          final typeA = _typeOrder(a.type.wire);
          final typeB = _typeOrder(b.type.wire);
          if (typeA != typeB) return typeA.compareTo(typeB);
        }
        if (currentSort == 'rating') {
          return ((b.score ?? 0) - (a.score ?? 0)).round();
        }
        if (currentSort == 'title') {
          return _compareTitles(a.title, b.title);
        }
        final ta = timestamps![a.id] ?? 0;
        final tb = timestamps[b.id] ?? 0;
        return currentSort == 'oldest' ? ta - tb : tb - ta;
      });
    return sorted;
  }

  List<MediaItem> _sortBudgetItems(
    List<MediaItem> list,
    int budget,
    bool byType,
    String currentSort, [
    Map<String, TimeFitResult>? fitCache,
  ]) {
    if (list.length <= 1) return List<MediaItem>.of(list);
    final useTime = currentSort != 'rating' && currentSort != 'title';
    final timestamps = useTime ? <String, int>{} : null;
    if (timestamps != null) {
      for (final item in list) {
        timestamps[item.id] = _sortTimestamp(item, currentSort);
      }
    }

    final sorted = [...list]..sort((a, b) {
        final fitA = fitCache?[a.id] ?? _evaluateItem(a, budget);
        final fitB = fitCache?[b.id] ?? _evaluateItem(b, budget);
        final finishA = fitA.canFinishNow ? 1 : 0;
        final finishB = fitB.canFinishNow ? 1 : 0;
        if (finishA != finishB) return finishB - finishA;
        if (byType) {
          final typeA = _typeOrder(a.type.wire);
          final typeB = _typeOrder(b.type.wire);
          if (typeA != typeB) return typeA.compareTo(typeB);
        }
        if (currentSort == 'rating') {
          return ((b.score ?? 0) - (a.score ?? 0)).round();
        }
        if (currentSort == 'title') {
          return _compareTitles(a.title, b.title);
        }
        final ta = timestamps![a.id] ?? 0;
        final tb = timestamps[b.id] ?? 0;
        return currentSort == 'oldest' ? ta - tb : tb - ta;
      });
    return sorted;
  }

  /// Компактный per-section slice: columns × полных строк (3 на десктопе,
  /// 5 на планшете/мобайле) — как grid-математика Svelte.
  int get _sectionColumns =>
      columnsForWidth(MediaQuery.sizeOf(context).width);
  int get _sectionRows => MediaQuery.sizeOf(context).width < 1024 ? 5 : 3;
  int get _sectionLimit => _sectionColumns * _sectionRows;

  int _compareTitles(String a, String b) {
    final left = a.toLowerCase();
    final right = b.toLowerCase();
    final primary = left
        .replaceAll('ё', 'е')
        .compareTo(right.replaceAll('ё', 'е'));
    return primary != 0 ? primary : left.compareTo(right);
  }

  bool _matchesLowerNeedle(MediaItem item, String needle) {
    if (needle.isEmpty) return true;
    if (item.title.toLowerCase().contains(needle)) return true;
    final romaji = item.romajiTitle;
    if (romaji != null && romaji.toLowerCase().contains(needle)) return true;
    final original = item is MediaDetail ? item.originalTitle : null;
    return original != null && original.toLowerCase().contains(needle);
  }

  bool _matchesCategory(MediaItem item) {
    if (_selectedCategory == 'all') return true;
    // "anime" покрывает оба анимированных вида; вынесенная категория
    // забирает элемент из родительской группы.
    if (_selectedCategory == 'anime') return _typeKey(item) == 'anime';
    return item.type.wire == _selectedCategory;
  }

  String _typeKey(MediaItem media) {
    // Вынесенная категория забирает элемент из родительской группы.
    final categories = ref.read(navigationCategoriesProvider);
    return promotedCategoryOfItem(media, categories)?.id ??
        (media.type == MediaType.tvshow && (media.isAnime ?? false)
            ? 'anime'
            : media.type.wire);
  }

  String _typeLabel(String key) {
    final promoted = ref
        .read(navigationCategoriesProvider.notifier)
        .promotedCategoryById(key);
    if (promoted != null) return promoted.label;
    final t = ref.read(tProvider);
    switch (key) {
      case 'game':
        return t.navigation.game;
      case 'anime':
        return t.navigation.anime;
      case 'manga':
        return t.navigation.manga;
      case 'movie':
        return t.navigation.movie;
      case 'tvshow':
        return t.navigation.tvshow;
      default:
        return t.navigation.book;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);

    if (!widget.active) {
      _stuckReloadTimer?.cancel();
      _stuckReloadTimer = null;
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }

    // $effect(fetch) — гвард ключом зависимостей (решение #39).
    final settled = ref.watch(
      jobsClientProvider.select((s) => s.settledVersion),
    );
    _runFetchEffect(settled);
    _runStuckReloadEffect();

    final localeWire = ref.watch(i18nProvider).wire;
    final readingRates = ref.watch(uiSettingsProvider
        .select((s) => '${s.bookPageMinutes}|${s.mangaChapterMinutes}'));
    final settings = '$readingRates|$localeWire';
    final navCatIds = ref
        .read(navigationCategoriesProvider)
        .map((c) => '${c.id}:${c.label}')
        .join(',');
    final needle = _debouncedSearch.trim().toLowerCase();
    final filterAllCats = _selectedCategory == 'all';
    final limit = _showAll ? 1 << 31 : _sectionLimit;
    final viewKey =
        '$needle|$_selectedCategory|$_timeBudget|$_groupByMode|$_sort|$_showAll|$limit|$settings|$navCatIds';

    if (!identical(_memoSourceInProgress, _inProgress) ||
        !identical(_memoSourceUpNext, _upNext) ||
        !identical(_memoSourceCompleted, _recentlyCompleted) ||
        _memoViewKey != viewKey) {
      _memoSourceInProgress = _inProgress;
      _memoSourceUpNext = _upNext;
      _memoSourceCompleted = _recentlyCompleted;
      _memoViewKey = viewKey;

      List<MediaItem> filtered(List<MediaItem> list) {
        if (needle.isEmpty && filterAllCats) return list;
        return list
            .where((item) =>
                _matchesLowerNeedle(item, needle) && _matchesCategory(item))
            .toList();
      }

      final filteredInProgress = filtered(_inProgress);
      final filteredUpNext = filtered(_upNext);
      final filteredRecentlyCompleted = filtered(_recentlyCompleted);
      _memoFilteredTotal = filteredInProgress.length +
          filteredUpNext.length +
          filteredRecentlyCompleted.length;

      var inProgressFitting = const <MediaItem>[];
      var upNextFitting = const <MediaItem>[];
      var totalFinishable = 0;
      Map<String, TimeFitResult>? fitCache;
      if (_timeBudget != null) {
        final budget = _timeBudget!;
        fitCache = <String, TimeFitResult>{};
        inProgressFitting = <MediaItem>[];
        upNextFitting = <MediaItem>[];
        for (final item in filteredInProgress) {
          final fit = _evaluateItem(item, budget);
          fitCache[item.id] = fit;
          if (fit.fits) {
            inProgressFitting.add(item);
            if (fit.canFinishNow) totalFinishable++;
          }
        }
        for (final item in filteredUpNext) {
          final fit = _evaluateItem(item, budget);
          fitCache[item.id] = fit;
          if (fit.fits) {
            upNextFitting.add(item);
            if (fit.canFinishNow) totalFinishable++;
          }
        }
      }
      _memoTotalFitting = inProgressFitting.length + upNextFitting.length;
      _memoTotalFinishable = totalFinishable;

      List<MediaItem> clamp(List<MediaItem> list) =>
          list.length > limit ? list.sublist(0, limit) : list;

      _memoDisplayInProgress = clamp(_timeBudget != null
          ? _sortBudgetItems(inProgressFitting, _timeBudget!, false, _sort, fitCache)
          : _sortItems(filteredInProgress, false, _sort));
      _memoDisplayUpNext = clamp(_timeBudget != null
          ? _sortBudgetItems(upNextFitting, _timeBudget!, false, _sort, fitCache)
          : _sortItems(filteredUpNext, false, _sort));
      _memoDisplayCompleted = _timeBudget == null
          ? clamp(_sortItems(filteredRecentlyCompleted, false, _sort))
          : const <MediaItem>[];

      final nextTypeGroups =
          <({String key, String label, List<MediaItem> items})>[];
      if (_groupByMode == homeGroupType) {
        final pool = _timeBudget != null
            ? [...inProgressFitting, ...upNextFitting]
            : [...filteredInProgress, ...filteredUpNext, ...filteredRecentlyCompleted];
        final buckets = <String, List<MediaItem>>{};
        for (final item in _sortItems(pool, false, _sort)) {
          buckets.putIfAbsent(_typeKey(item), () => <MediaItem>[]).add(item);
        }
        final entries = buckets.entries.toList()
          ..sort((a, b) => _typeOrder(a.key).compareTo(_typeOrder(b.key)));
        for (final entry in entries) {
          final items = entry.value.length > limit
              ? entry.value.sublist(0, limit)
              : entry.value;
          nextTypeGroups.add((
            key: entry.key,
            label: _typeLabel(entry.key),
            items: items,
          ));
        }
      }
      _memoTypeGroups = nextTypeGroups;

      if (_groupByMode == homeGroupNone) {
        final pool = _timeBudget != null
            ? [...inProgressFitting, ...upNextFitting]
            : [...filteredInProgress, ...filteredUpNext, ...filteredRecentlyCompleted];
        _memoUnifiedList = clamp(_sortItems(pool, false, _sort));
      } else {
        _memoUnifiedList = const <MediaItem>[];
      }

      _memoStaleCount =
          _inProgress.where((item) => isStaleInProgress(item)).length;
    }

    final filteredTotal = _memoFilteredTotal;
    final hasActiveFilters = needle.isNotEmpty ||
        !filterAllCats ||
        _timeBudget != null;
    final totalFitting = _memoTotalFitting;
    final totalFinishable = _memoTotalFinishable;
    final displayInProgress = _memoDisplayInProgress;
    final displayUpNext = _memoDisplayUpNext;
    final displayRecentlyCompleted = _memoDisplayCompleted;
    final typeGroups = _memoTypeGroups;
    final unifiedList = _memoUnifiedList;
    final staleCount = _memoStaleCount;

    return SliverMainAxisGroup(slivers: [
      // Панель управления.
      if ((!_loading && _loadError == null) ||
          _hasLoaded ||
          _inProgress.isNotEmpty ||
          _upNext.isNotEmpty ||
          _recentlyCompleted.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: _ControlPanel(
            state: this,
            t: t,
            th: TsundokuTheme.of(context),
            filteredTotal: filteredTotal,
            hasActiveFilters: hasActiveFilters,
            staleCount: staleCount,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],

      // Сводка при активном фильтре времени.
      if (!_loading &&
          _loadError == null &&
          _timeBudget != null &&
          totalFitting > 0) ...[
        SliverToBoxAdapter(
          child: _TimeBudgetSummary(
            t: t,
            th: TsundokuTheme.of(context),
            totalFitting: totalFitting,
            totalFinishable: totalFinishable,
            onReset: () => setState(() => _timeBudget = null),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],

      // Состояния + секции.
      if (_loading &&
          _inProgress.isEmpty &&
          _upNext.isEmpty &&
          _recentlyCompleted.isEmpty)
        MediaGrid(items: const <MediaItem>[], loading: true)
      else if (_loadError != null &&
          _inProgress.isEmpty &&
          _upNext.isEmpty &&
          _recentlyCompleted.isEmpty)
        MediaGrid(
            items: const <MediaItem>[], error: _loadError, onRetry: _refresh)
      else if (filteredTotal == 0)
        MediaGrid(items: const <MediaItem>[])
      else if (_timeBudget != null && totalFitting == 0)
        SliverToBoxAdapter(
          child: _TimeBudgetEmpty(
            t: t,
            th: TsundokuTheme.of(context),
            label: _activeBudgetLabel(t),
            onReset: () => setState(() => _timeBudget = null),
          ),
        )
      else if (_groupByMode == homeGroupType)
        for (var i = 0; i < typeGroups.length; i++) ...[
          if (i > 0) const SliverToBoxAdapter(child: SizedBox(height: 16)),
          _homeSectionSliver(typeGroups[i].items, typeGroups[i].label,
              t: t, staleCount: staleCount),
        ]
      else if (_groupByMode == homeGroupNone)
        MediaGrid(
          items: unifiedList,
          timeBudget: _timeBudget,
          onOpen: widget.onOpen,
          onProgress: _updateProgress,
          onProgressCommitted: widget.onMediaChanged,
          onStatusChange: _handleStatusChange,
          onDelete: _removeItem,
          onEdit: widget.onEdit,
          onEpisodeStep: _stepEpisode,
        )
      else ...[
        if (displayInProgress.isNotEmpty)
          _homeSectionSliver(
              displayInProgress, statusLabel(MediaStatus.inProgress, t),
              isProgressSection: true, t: t, staleCount: staleCount),
        if (displayInProgress.isNotEmpty &&
            (displayUpNext.isNotEmpty ||
                (_timeBudget == null && displayRecentlyCompleted.isNotEmpty)))
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        if (displayUpNext.isNotEmpty)
          _homeSectionSliver(displayUpNext, statusLabel(MediaStatus.planned, t),
              t: t, staleCount: staleCount),
        if (displayUpNext.isNotEmpty &&
            (_timeBudget == null && displayRecentlyCompleted.isNotEmpty))
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        if (_timeBudget == null && displayRecentlyCompleted.isNotEmpty)
          _homeSectionSliver(displayRecentlyCompleted,
              statusLabel(MediaStatus.completed, t),
              t: t, staleCount: staleCount),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: 16)),
    ]);
  }

  Widget _homeSectionSliver(
    List<MediaItem> items,
    String title, {
    bool isProgressSection = false,
    required Translations t,
    required int staleCount,
  }) {
    final th = TsundokuTheme.of(context);
    return SliverMainAxisGroup(slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16), // space-y-4
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 25, // text-[25px]
                      fontWeight: FontWeight.w700, // font-bold
                      letterSpacing: 0.625, // tracking-wide
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12), // gap-3
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 2), // px-2.5 py-0.5
                    decoration: BoxDecoration(
                      color: th.bgCard, // bg-card-hover ≈ bg-card
                      borderRadius: BorderRadius.circular(999), // rounded-full
                    ),
                    child: Text(
                      '${items.length}',
                      style: TextStyle(
                        fontSize: 12, // text-xs
                        fontWeight: FontWeight.w600, // font-semibold
                        color: th.textMuted, // text-muted
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (isProgressSection && staleCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: _StaleBadge(
                        t: t,
                        th: th,
                        count: staleCount,
                        onTap: widget.onOpenStaleBacklog,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      MediaGrid(
        items: items,
        timeBudget: _timeBudget,
        forceFlat: _showAll,
        onOpen: widget.onOpen,
        onProgress: _updateProgress,
        onProgressCommitted: widget.onMediaChanged,
        onStatusChange: _handleStatusChange,
        onDelete: _removeItem,
        onEdit: widget.onEdit,
        onEpisodeStep: _stepEpisode,
      ),
    ]);
  }

  String _activeBudgetLabel(Translations t) {
    final budget = _timeBudget;
    if (budget == null) return '';
    const options = <int?>[null, 15, 30, 45, 60, 90, 120];
    final labels = <String>[
      t.timeBudget.options.all,
      t.timeBudget.options.m15,
      t.timeBudget.options.m30,
      t.timeBudget.options.m45,
      t.timeBudget.options.h1,
      t.timeBudget.options.h1_5,
      t.timeBudget.options.h2_plus,
    ];
    for (var i = 0; i < options.length; i++) {
      final o = options[i];
      if (o != null && o == budget) return labels[i];
    }
    return formatTimeBudgetChip(budget, locale: ref.read(i18nProvider).wire);
  }

  // ------------------------------------------------------------------
  // Эффекты.
  // ------------------------------------------------------------------

  /// $effect(fetch) — гвард ключом (решение #39).
  void _runFetchEffect(int settled) {
    final promoted = ref.read(navigationCategoriesProvider);
    final key =
        '${widget.refreshKey}|$settled|$_sort|$_groupByMode|$_showAll|'
        '${promoted.map((p) => p.id).join(',')}';
    if (key == _lastFetchEffectKey) return;
    _lastFetchEffectKey = key;

    if (_prevRefreshKey != null && widget.refreshKey != _prevRefreshKey) {
      homeCache.invalidate(homeKey);
    }
    _prevRefreshKey = widget.refreshKey;
    final isInitial = !_hasLoaded;
    unawaited(_loadSections(++_requestSequence, isInitial));
  }

  /// Страховка «Синхронизации» без активных задач: тихий контрольный рефетч через 2 секунды.
  void _runStuckReloadEffect() {
    final jobs = ref.read(jobsClientProvider);
    final hasActiveJobs = jobs.jobs.any(isActiveJob);
    final hasStuck = [_inProgress, _upNext, _recentlyCompleted]
        .any((list) => list.any((item) => item.syncStatus == SyncStatus.syncing));
    if (hasActiveJobs || !hasStuck) {
      _stuckReloadTimer?.cancel();
      _stuckReloadTimer = null;
      return;
    }
    final revisionKey = widget.refreshKey * 100000 + jobs.settledVersion;
    if (_stuckReloadRevision == revisionKey || _stuckReloadTimer != null) return;
    _stuckReloadTimer = Timer(const Duration(seconds: 2), () {
      _stuckReloadTimer = null;
      if (!mounted) return;
      final currentJobs = ref.read(jobsClientProvider);
      if (currentJobs.jobs.any(isActiveJob)) return;
      final stillStuck = [_inProgress, _upNext, _recentlyCompleted]
          .any((list) => list.any((item) => item.syncStatus == SyncStatus.syncing));
      if (!stillStuck) return;
      _stuckReloadRevision = revisionKey;
      homeCache.invalidate(homeKey);
      _refresh();
    });
  }

  Future<void> _loadSections(int sequence, bool showLoading) async {
    _skeletonTimer?.cancel();
    if (showLoading &&
        homeCache.peek(homeKey) == null &&
        _inProgress.isEmpty &&
        _upNext.isEmpty &&
        _recentlyCompleted.isEmpty) {
      _skeletonTimer = Timer(const Duration(milliseconds: 120), () {
        if (mounted &&
            sequence == _requestSequence &&
            homeCache.peek(homeKey) == null &&
            _inProgress.isEmpty &&
            _upNext.isEmpty &&
            _recentlyCompleted.isEmpty) {
          setState(() => _loading = true);
        }
      });
    }
    setState(() => _loadError = null);

    try {
      // Compact: фиксированный щедрый пул (60) — resize не рефетчит; All —
      // до серверного потолка (500).
      final fetchLimit = _showAll ? 500 : 60;
      final sortParams = _sortQuery(_sort);
      final api = ref.read(apiClientProvider);
      final results = await Future.wait([
        api.getMedia(MediaFilters(
            status: MediaStatus.inProgress,
            limit: fetchLimit,
            sortBy: sortParams.$1,
            sortOrder: sortParams.$2)),
        api.getMedia(MediaFilters(
            status: MediaStatus.planned,
            limit: fetchLimit,
            sortBy: sortParams.$1,
            sortOrder: sortParams.$2)),
        api.getMedia(MediaFilters(
            status: MediaStatus.completed,
            limit: fetchLimit,
            sortBy: sortParams.$1,
            sortOrder: sortParams.$2)),
      ]);

      if (!mounted) return;
      if (sequence == _requestSequence) {
        _skeletonTimer?.cancel();
        _hasLoaded = true;
        final container = ProviderScope.containerOf(context, listen: false);
        final active = reconcileListProgress(container, results[0]);
        final planned = reconcileListProgress(container, results[1]);
        final completed = reconcileListProgress(container, results[2]);
        // recentlyCompleted сортируется локально (rating/title/oldest/finish).
        completed.sort((left, right) {
          if (_sort == 'rating') {
            return ((right.score ?? 0) - (left.score ?? 0)).round();
          }
          if (_sort == 'title') {
            return _compareTitles(left.title, right.title);
          }
          if (_sort == 'oldest') {
            final leftTime = DateTime.tryParse(left.finishedAt ?? '') ??
                DateTime.tryParse(left.createdAt) ??
                DateTime(0);
            final rightTime = DateTime.tryParse(right.finishedAt ?? '') ??
                DateTime.tryParse(right.createdAt) ??
                DateTime(0);
            return leftTime.millisecondsSinceEpoch -
                rightTime.millisecondsSinceEpoch;
          }
          final leftTime =
              DateTime.tryParse(left.finishedAt ?? '')?.millisecondsSinceEpoch ?? 0;
          final rightTime =
              DateTime.tryParse(right.finishedAt ?? '')?.millisecondsSinceEpoch ?? 0;
          return rightTime - leftTime;
        });
        setState(() {
          _inProgress = active;
          _upNext = planned;
          _recentlyCompleted = completed;
          homeCache.set(
              homeKey,
              HomePayload(
                  inProgress: _inProgress,
                  upNext: _upNext,
                  recentlyCompleted: _recentlyCompleted));
          _loading = false;
        });
      }
    } catch (error) {
      if (!mounted) return;
      if (sequence == _requestSequence) {
        _skeletonTimer?.cancel();
        setState(() {
          _loadError = error;
          _loading = false;
        });
      }
    }
  }

  /// sortFilters: сервер знает плоские колонки; клиент досортировывает.
  (SortBy, SortOrder) _sortQuery(String value) {
    switch (value) {
      case 'oldest':
        return (SortBy.createdAt, SortOrder.asc);
      case 'rating':
        return (SortBy.score, SortOrder.desc);
      case 'title':
        return (SortBy.title, SortOrder.asc);
      default: // updated/created → newest-first shape
        return (SortBy.createdAt, SortOrder.desc);
    }
  }

  void _refresh() {
    unawaited(_loadSections(++_requestSequence, false));
  }

  Future<void> _updateProgress(String id, int currentProgress) async {
    List<MediaItem> updateInList(List<MediaItem> list) => list.map((item) {
          if (item.id != id) return item;
          if (item.type == MediaType.game) {
            return item.copyWithFields(hoursPlayed: currentProgress);
          }
          if (item.type == MediaType.book) {
            final isNovel =
                item.format == 'light_novel' || item.format == 'web_novel';
            return isNovel
                ? item.copyWithFields(currentChapter: currentProgress)
                : item.copyWithFields(currentPage: currentProgress);
          }
          if (item.type == MediaType.manga) {
            return item.copyWithFields(currentChapter: currentProgress);
          }
          return item;
        }).toList();
    setState(() {
      _inProgress = updateInList(_inProgress);
      _upNext = updateInList(_upNext);
      _recentlyCompleted = updateInList(_recentlyCompleted);
      homeCache.set(
          homeKey,
          HomePayload(
              inProgress: _inProgress,
              upNext: _upNext,
              recentlyCompleted: _recentlyCompleted));
    });
    await ref.read(apiClientProvider).setProgress(id, currentProgress);
  }

  Future<void> _removeItem(MediaItem item) async {
    final prevInProgress = _inProgress;
    final prevUpNext = _upNext;
    final prevCompleted = _recentlyCompleted;

    setState(() {
      _inProgress = _inProgress.where((i) => i.id != item.id).toList();
      _upNext = _upNext.where((i) => i.id != item.id).toList();
      _recentlyCompleted =
          _recentlyCompleted.where((i) => i.id != item.id).toList();
      homeCache.set(
          homeKey,
          HomePayload(
              inProgress: _inProgress,
              upNext: _upNext,
              recentlyCompleted: _recentlyCompleted));
    });

    final t = ref.read(tProvider);
    try {
      await ref.read(apiClientProvider).deleteMedia(item.id);
      widget.onMediaChanged();
    } catch (_) {
      setState(() {
        _inProgress = prevInProgress;
        _upNext = prevUpNext;
        _recentlyCompleted = prevCompleted;
        homeCache.set(
            homeKey,
            HomePayload(
                inProgress: _inProgress,
                upNext: _upNext,
                recentlyCompleted: _recentlyCompleted));
      });
      showToast(
        ref,
        ToastOptions(
          title: t.errors.unexpected,
          description: t.toast.descRetry,
          type: ToastType.error,
        ),
      );
    }
  }

  void _stepEpisode(MediaItem item, int newWatched) {
    if (!mounted || item.type != MediaType.tvshow) return;
    List<MediaItem> update(List<MediaItem> items) => [
      for (final entry in items)
        if (entry.id == item.id)
          writeCardProgress(entry, newWatched)
        else
          entry,
    ];
    setState(() {
      _inProgress = update(_inProgress);
      _upNext = update(_upNext);
      _recentlyCompleted = update(_recentlyCompleted);
      homeCache.set(
        homeKey,
        HomePayload(
          inProgress: _inProgress,
          upNext: _upNext,
          recentlyCompleted: _recentlyCompleted,
        ),
      );
    });
  }

  void _handleStatusChange(MediaItem item, MediaStatus newStatus) {
    if (!mounted) return;
    setState(() {
      _inProgress = _inProgress.where((x) => x.id != item.id).toList();
      _upNext = _upNext.where((x) => x.id != item.id).toList();
      _recentlyCompleted =
          _recentlyCompleted.where((x) => x.id != item.id).toList();

      var updated = item.copyWithFields(status: newStatus);
      if (item.status == MediaStatus.completed &&
          newStatus != MediaStatus.completed) {
        updated = writeCardProgress(updated, 0);
      }
      if (newStatus == MediaStatus.inProgress) {
        _inProgress = [updated, ..._inProgress];
      } else if (newStatus == MediaStatus.planned) {
        _upNext = [updated, ..._upNext];
      } else if (newStatus == MediaStatus.completed) {
        _recentlyCompleted = [updated, ..._recentlyCompleted];
      }
      homeCache.set(
          homeKey,
          HomePayload(
              inProgress: _inProgress,
              upNext: _upNext,
              recentlyCompleted: _recentlyCompleted));
    });
  }

  // ------------------------------------------------------------------
  // Публичные апдейтеры для панели (setState — protected, вызовы идут из
  // _ControlPanel).
  // ------------------------------------------------------------------
  void updateGroupingMode(String value) {
    setState(() => _groupByMode = value);
  }

  void updateCategory(String value) {
    setState(() => _selectedCategory = value);
  }

  void updateTimeBudget(int? value) {
    setState(() => _timeBudget = value);
  }

  void toggleShowAll() {
    setState(() => _showAll = !_showAll);
  }

  void updateSearchQuery(String value) {
    setState(() {
      _searchQuery = value;
      _debouncedSearch = value; // поиск главной без debounce в чипах
    });
    // 200ms debounce обновляет debouncedSearch (как $effect в Svelte).
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _debouncedSearch = value);
    });
  }

  void updateSort(String value) {
    setState(() => _sort = value);
    if (value == 'oldest' || value == 'rating' || value == 'title') {
      unawaited(ref.read(uiSettingsProvider.notifier).setSortOption(value));
    }
  }

  void resetFilters() {
    _searchDebounce?.cancel();
    setState(() {
      _searchQuery = '';
      _debouncedSearch = '';
      _selectedCategory = 'all';
      _timeBudget = null;
    });
  }

  /// 🎲 «Что выбрать?»: случайный тайтл с экрана.
  void _pickRandomTitle() {
    final byStatus = [..._memoDisplayInProgress, ..._memoDisplayUpNext];
    final source = switch (_groupByMode) {
      homeGroupType => [for (final group in _memoTypeGroups) ...group.items],
      homeGroupNone => _memoUnifiedList,
      _ => byStatus.isNotEmpty ? byStatus : _memoDisplayCompleted,
    };
    if (source.isEmpty) {
      showToast(
        ref,
        ToastOptions(
          title: ref.read(tProvider).home.randomEmpty,
          description: ref.read(tProvider).toast.descNoItems,
          type: ToastType.warning,
        ),
      );
      return;
    }
    final pick = source[math.Random().nextInt(source.length)];
    showToast(
      ref,
      ToastOptions(
        title: ref
            .read(tProvider)
            .home.randomPickToast(title: pick.title),
        description: ref.read(tProvider).toast.descActionDone,
      ),
    );
    widget.onOpen(pick);
  }

  /// window-событие tsundoku:random-pick → в Dart вызывает App (контекст-меню
  /// desktop) через GlobalKey/state — колбек [randomPick] публичный.
  void randomPick() => _pickRandomTitle();
}

/// 🕸 stale-бейдж: amber-кнопка «N устаревших».
class _StaleBadge extends StatelessWidget {
  final Translations t;
  final TsundokuTheme th;
  final int count;
  final VoidCallback? onTap;

  const _StaleBadge({
    required this.t,
    required this.th,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: 10, vertical: 4), // px-2.5 py-1
          decoration: BoxDecoration(
            color: const Color(0x1AF59E0B), // bg-amber-500/10
            borderRadius: BorderRadius.circular(999), // rounded-full
            border: Border.all(
                color: const Color(0x4DF59E0B)), // border-amber-500/30
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🕸'),
              const SizedBox(width: 6), // gap-1.5
              Text(
                t.staleTriage.staleCountBadge(count: count),
                style: const TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w500, // font-medium
                  color: Color(0xFFFBBF24), // text-amber-400
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Сводка времени: accent-рамка + reset.
class _TimeBudgetSummary extends StatelessWidget {
  final Translations t;
  final TsundokuTheme th;
  final int totalFitting;
  final int totalFinishable;
  final VoidCallback onReset;

  const _TimeBudgetSummary({
    required this.t,
    required this.th,
    required this.totalFitting,
    required this.totalFinishable,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 10), // px-4 py-2.5
        decoration: BoxDecoration(
          color: th.accent.withAlpha(26), // bg-accent/10
          borderRadius: BorderRadius.circular(12), // rounded-xl
          border: Border.all(
              color: th.accent.withAlpha(77)), // border-accent/30
        ),
        child: Row(
          children: [
            Container(
              width: 24, // h-6 w-6
              height: 24,
              decoration: BoxDecoration(
                color: th.accent.withAlpha(51), // bg-accent/20
                borderRadius: BorderRadius.circular(8), // rounded-lg
              ),
              child: const Icon(LucideIcons.clock3,
                  size: 14, color: Color(0xFFA5B4FC)),
            ),
            const SizedBox(width: 8), // gap-2
            Expanded(
              child: Text(
                t.timeBudget.summary(fitting: totalFitting, finishable: totalFinishable),
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w500, // font-medium
                  color: th.textPrimary, // text-ink
                ),
              ),
            ),
            GestureDetector(
              onTap: onReset,
              child: Text(
                t.timeBudget.reset,
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w500, // font-medium
                  color: th.textMuted, // text-muted
                  decoration: TextDecoration.underline, // underline
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Пустой экран бюджета времени.
class _TimeBudgetEmpty extends StatelessWidget {
  final Translations t;
  final TsundokuTheme th;
  final String label;
  final VoidCallback onReset;

  const _TimeBudgetEmpty({
    required this.t,
    required this.th,
    required this.label,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 240), // min-h-60
      decoration: BoxDecoration(
        color: th.bgSurface.withAlpha(153), // bg-surface/60
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: Colors.white.withAlpha(13)), // white/5
      ),
      padding: const EdgeInsets.all(32), // p-8
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 48, // h-12 w-12
            height: 48,
            decoration: BoxDecoration(
              color: th.bgCard, // bg-card
              borderRadius: BorderRadius.circular(12), // rounded-xl
            ),
            child: Icon(
              LucideIcons.clock3, // Clock3 size={24}
              size: 24,
              color: th.accentSoft, // text-accent-soft
            ),
          ),
          const SizedBox(height: 12), // gap-3
          Text(
            t.timeBudget.emptyTitle,
            style: TextStyle(
              fontWeight: FontWeight.w600, // font-semibold
              color: th.textPrimary, // text-ink
            ),
          ),
          const SizedBox(height: 4), // mt-1
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 384), // max-w-sm
            child: Text(
              t.timeBudget.emptyHint(timeLabel: label),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14, // text-sm
                color: th.textMuted, // text-muted
              ),
            ),
          ),
          const SizedBox(height: 8), // mt-2
          GestureDetector(
            onTap: onReset,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 6), // px-4 py-1.5
              decoration: BoxDecoration(
                color: th.accent, // bg-accent
                borderRadius: BorderRadius.circular(8), // rounded-lg
              ),
              child: Text(
                t.timeBudget.reset,
                style: const TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w600, // font-semibold
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Панель управления главной: группировка/категории/время/рандом + счётчик +
/// поиск/лимит/сортировка + чипы фильтров.
class _ControlPanel extends ConsumerWidget {
  final _HomeViewState state;
  final Translations t;
  final TsundokuTheme th;
  final int filteredTotal;
  final bool hasActiveFilters;
  final int staleCount;

  const _ControlPanel({
    required this.state,
    required this.t,
    required this.th,
    required this.filteredTotal,
    required this.hasActiveFilters,
    required this.staleCount,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = this.state;

    final groupingOptions = <PopoverOption<String>>[
      PopoverOption(
          value: homeGroupStatus,
          label: t.home.groupByStatus,
          leading: groupModeIcon(homeGroupStatus)),
      PopoverOption(
          value: homeGroupType,
          label: t.home.groupByType,
          leading: groupModeIcon(homeGroupType)),
      PopoverOption(
          value: homeGroupNone,
          label: t.home.groupNone,
          leading: groupModeIcon(homeGroupNone)),
    ];

    final promoted = ref.watch(navigationCategoriesProvider);
    final categoryOptions = <PopoverOption<String>>[
      PopoverOption(value: 'all', label: t.home.allCategories),
      for (final sub in promoted
          .where((s) => promotedParentType(s) == 'anime'))
        PopoverOption(value: sub.id, label: sub.label),
      PopoverOption(value: 'anime', label: t.navigation.anime),
      PopoverOption(value: 'manga', label: t.navigation.manga),
      PopoverOption(value: 'game', label: t.navigation.game),
      PopoverOption(value: 'movie', label: t.navigation.movie),
      PopoverOption(value: 'tvshow', label: t.navigation.tvshow),
      PopoverOption(value: 'book', label: t.navigation.book),
      for (final sub in promoted.where((s) =>
          ['book', 'manga', 'game', 'movie', 'tvshow']
              .contains(promotedParentType(s))))
        PopoverOption(value: sub.id, label: sub.label),
    ];

    final timeBudgetOptions = <PopoverOption<int?>>[
      PopoverOption(value: null, label: t.timeBudget.options.all),
      PopoverOption(value: 15, label: t.timeBudget.options.m15),
      PopoverOption(value: 30, label: t.timeBudget.options.m30),
      PopoverOption(value: 45, label: t.timeBudget.options.m45),
      PopoverOption(value: 60, label: t.timeBudget.options.h1),
      PopoverOption(value: 90, label: t.timeBudget.options.h1_5),
      PopoverOption(value: 120, label: t.timeBudget.options.h2_plus),
    ];

    final sortOptions = <PopoverOption<String>>[
      PopoverOption(value: 'updated', label: t.sort.updated, leading: homeSortIcon('updated')),
      PopoverOption(value: 'created', label: t.sort.created, leading: homeSortIcon('created')),
      PopoverOption(value: 'oldest', label: t.sort.oldest, leading: homeSortIcon('oldest')),
      PopoverOption(value: 'rating', label: t.sort.rating, leading: homeSortIcon('rating')),
      PopoverOption(value: 'title', label: t.sort.title, leading: homeSortIcon('title')),
    ];

    String categoryLabel(String value) {
      for (final option in categoryOptions) {
        if (option.value == value) return option.label;
      }
      return value;
    }

    final pad = MediaQuery.sizeOf(context).width >= 640 ? 14.0 : 12.0;

    return Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: th.bgSurface, // #12151c
        borderRadius: BorderRadius.circular(8), // rounded-lg
        border: Border.all(color: th.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.slidersHorizontal,
                      size: 16,
                      color: th.textMuted,
                    ),
                    const SizedBox(width: 8),
                    // Группировка.
                    TsundokuPopoverMenu<String>(
                      id: 'home-grouping',
                      options: groupingOptions,
                      selected: state._groupByMode,
                      onSelect: (value) {
                        state.updateGroupingMode(value);
                        unawaited(ref
                            .read(uiSettingsProvider.notifier)
                            .setGroupByType(value == homeGroupType));
                      },
                      label: t.home.grouping,
                      placement: PopoverPlacement.bottomStart,
                      openOnHover: true,
                      closeDelay: 220,
                      trigger: (context, ctx) => _PanelIconButton(
                        tooltip: t.home.grouping,
                        icon: groupModeIcon(state._groupByMode),
                        th: th,
                        showTooltip: !ctx.isOpen,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Категории.
                    TsundokuPopoverMenu<String>(
                      id: 'home-category',
                      options: categoryOptions,
                      selected: state._selectedCategory,
                      onSelect: (value) => state.updateCategory(value),
                      label: t.home.categories,
                      placement: PopoverPlacement.bottomStart,
                      openOnHover: true,
                      closeDelay: 220,
                      trigger: (context, ctx) => _PanelTextButton(
                        label: categoryLabel(state._selectedCategory),
                        th: th,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Фильтр времени.
                    TsundokuPopoverMenu<int?>(
                      id: 'home-time-budget',
                      options: timeBudgetOptions,
                      selected: state._timeBudget,
                      onSelect: (value) => state.updateTimeBudget(value),
                      label: t.timeBudget.filterTitle,
                      placement: PopoverPlacement.bottomStart,
                      openOnHover: true,
                      closeDelay: 220,
                      initiallyOpen: state.widget.initiallyOpenTimeBudget,
                      footer: (_, footer) => _CustomTimeBudget(
                        t: t,
                        onApply: (value) {
                          state.updateTimeBudget(value);
                          footer.close();
                        },
                      ),
                      trigger: (context, ctx) => state._timeBudget != null
                          ? _PanelTextButton(
                              label: formatTimeBudgetChip(state._timeBudget!,
                                  locale: ref.watch(i18nProvider).wire),
                              icon: LucideIcons.clock3,
                              th: th,
                            )
                          : _PanelIconButton(
                              tooltip: t.timeBudget.filterTitle,
                              icon: LucideIcons.clock3,
                              th: th,
                              showTooltip: !ctx.isOpen,
                            ),
                    ),
                    const SizedBox(width: 8),
                    // 🎲 Случайный тайтл.
                    Tooltip(
                      message: t.home.randomPick,
                      child: GestureDetector(
                        onTap: state.randomPick,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: th.bgElevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: Colors.white.withAlpha(26)), // white/10
                          ),
                          child: Icon(
                            LucideIcons.dices,
                            size: 16,
                            color: th.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Счётчик по центру.
              if (!state._loading && state._loadError == null)
                TsundokuTotalBadge(total: filteredTotal)
              else
                const SizedBox.shrink(),
              // Поиск + лимит + сортировка.
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: _HomeSearchField(state: state, th: th),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Лимит секций: role="switch".
                    Tooltip(
                      message: t.home.limitTooltip,
                      child: GestureDetector(
                        onTap: state.toggleShowAll,
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: state._showAll
                                ? const Color(0x336366F1) // bg-indigo-500/20
                                : th.bgElevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: state._showAll
                                  ? const Color(0x996366F1) // indigo-500/60
                                  : Colors.white.withAlpha(26), // white/10
                            ),
                          ),
                          child: Center(
                            child: Text(
                              state._showAll
                                  ? t.home.limitAll
                                  : '${state._sectionLimit}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: state._showAll
                                    ? const Color(0xFFA5B4FC) // indigo-300
                                    : th.textPrimary, // text-ink
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TsundokuPopoverMenu<String>(
                      id: 'home-sort',
                      options: sortOptions,
                      selected: state._sort,
                      onSelect: (value) => state.updateSort(value),
                      label: t.sort.label,
                      placement: PopoverPlacement.bottomEnd,
                      openOnHover: true,
                      closeDelay: 220,
                      trigger: (context, ctx) => _PanelIconButton(
                        tooltip: t.sort.label,
                        icon: homeSortIcon(state._sort),
                        th: th,
                        showTooltip: !ctx.isOpen,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Чипы активных фильтров.
          if (hasActiveFilters)
            Container(
              margin: const EdgeInsets.only(top: 8), // pt-2
              padding: const EdgeInsets.only(top: 8),
              decoration: const BoxDecoration(
                border: Border(
                    top: BorderSide(color: Color(0x0DFFFFFF))), // white/5
              ),
              child: Wrap(
                spacing: 8, // gap-2
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (state._debouncedSearch.isNotEmpty)
                    _FilterChip(
                      th: th,
                      icon: LucideIcons.search,
                      label: '"${state._debouncedSearch}"',
                      onRemove: () => state.updateSearchQuery(''),
                    ),
                  if (state._selectedCategory != 'all')
                    _FilterChip(
                      th: th,
                      label: categoryLabel(state._selectedCategory),
                      accent: true,
                      onRemove: () => state.updateCategory('all'),
                    ),
                  if (state._timeBudget != null)
                    _FilterChip(
                      th: th,
                      label:
                          '⏱ ${formatTimeBudgetChip(state._timeBudget!, locale: ref.watch(i18nProvider).wire)}',
                      indigo: true,
                      onRemove: () => state.updateTimeBudget(null),
                    ),
                  GestureDetector(
                    onTap: state.resetFilters,
                    child: Text(
                      t.home.resetFilters,
                      style: TextStyle(
                        fontSize: 12, // text-xs
                        color: th.textMuted, // text-muted
                        decoration: TextDecoration.underline, // underline
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CustomTimeBudget extends StatefulWidget {
  final Translations t;
  final ValueChanged<int> onApply;

  const _CustomTimeBudget({required this.t, required this.onApply});

  @override
  State<_CustomTimeBudget> createState() => _CustomTimeBudgetState();
}

class _CustomTimeBudgetState extends State<_CustomTimeBudget> {
  int? _amount;
  int _minutesPerUnit = 1;

  void _apply() {
    final amount = _amount;
    if (amount != null && amount > 0) widget.onApply(amount * _minutesPerUnit);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: TsundokuTextField(
              placeholder: widget.t.timeBudget.customTimePlaceholder,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              onChanged: (value) =>
                  setState(() => _amount = int.tryParse(value)),
              onSubmitted: (_) => _apply(),
            ),
          ),
          const SizedBox(width: 6),
          TsundokuSegmentedControl<int>(
            value: _minutesPerUnit,
            options: [
              SegmentedOption(value: 1, label: widget.t.timeBudget.unitMin),
              SegmentedOption(value: 60, label: widget.t.timeBudget.unitHours),
            ],
            onChanged: (value) => setState(() => _minutesPerUnit = value),
          ),
        ],
      ),
      const SizedBox(height: 6),
      TsundokuButton(
        size: ButtonSize.sm,
        onPressed: (_amount ?? 0) > 0 ? _apply : null,
        child: Text(widget.t.timeBudget.applyCustomTime),
      ),
    ],
  );
}

/// Панельные кнопки: bg-field border-white/10 rounded-lg h-9 (icon 18 /
/// text-xs font-semibold + ChevronDown).
class _PanelIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final TsundokuTheme th;
  final bool showTooltip;

  const _PanelIconButton({
    required this.tooltip,
    required this.icon,
    required this.th,
    this.showTooltip = true,
  });

  @override
  Widget build(BuildContext context) {
    final body = IgnorePointer(
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: th.bgElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withAlpha(26)), // white/10
        ),
        child: Icon(icon, size: 16, color: th.textMuted),
      ),
    );
    if (showTooltip && tooltip.isNotEmpty) {
      return Tooltip(
        message: tooltip,
        child: body,
      );
    }
    return body;
  }
}

class _PanelTextButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final TsundokuTheme th;

  const _PanelTextButton({required this.label, this.icon, required this.th});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: th.bgElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withAlpha(26)), // white/10
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: th.textPrimary),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: th.textPrimary,
              ),
            ),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronDown, size: 14, color: th.textMuted),
          ],
        ),
      ),
    );
  }
}

/// Чип фильтра с ✕.
class _FilterChip extends StatelessWidget {
  final TsundokuTheme th;
  final String label;
  final IconData? icon;
  final bool accent;
  final bool indigo;
  final VoidCallback onRemove;

  const _FilterChip({
    required this.th,
    required this.label,
    required this.onRemove,
    this.icon,
    this.accent = false,
    this.indigo = false,
  });

  @override
  Widget build(BuildContext context) {
    final border = indigo
        ? const Color(0x4D6366F1) // indigo-500/30
        : accent
            ? th.accent.withAlpha(77) // accent/30
            : Colors.white.withAlpha(26); // white/10
    final bg = indigo
        ? const Color(0x266366F1) // indigo-500/15
        : accent
            ? th.accent.withAlpha(38) // accent/15
            : Colors.white.withAlpha(13); // white/5
    final fg = indigo
        ? const Color(0xFFA5B4FC) // indigo-300
        : accent
            ? th.accentSoft // text-accent-soft
            : const Color(0xFFCBD5E1); // text-slate-300

    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 4), // px-2.5 py-1
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6), // rounded-md
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4), // gap-1
          ],
          Text(label, style: TextStyle(fontSize: 12, color: fg)),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: Text(
              '✕',
              style: TextStyle(fontSize: 12, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Поле поиска главной: 200ms debounce → debouncedSearch.
class _HomeSearchField extends StatefulWidget {
  final _HomeViewState state;
  final TsundokuTheme th;

  const _HomeSearchField({required this.state, required this.th});

  @override
  State<_HomeSearchField> createState() => _HomeSearchFieldState();
}

class _HomeSearchFieldState extends State<_HomeSearchField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.state._searchQuery);
  @override
  void didUpdateWidget(_HomeSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state._searchQuery != _controller.text) {
      _controller.text = widget.state._searchQuery;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final th = widget.th;
    final hint =
        widget.state.ref.read(tProvider).home.searchPlaceholder;
    return TsundokuTextField(
      controller: _controller,
      height: 36,
      onChanged: widget.state.updateSearchQuery,
      placeholder: hint,
      prefixIcon: Icon(
        LucideIcons.search,
        size: 16,
        color: th.textMuted,
      ),
    );
  }
}
