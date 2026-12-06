/// 1:1 port of `mediatracker-ui/src/views/CategoryView.svelte`.
///
/// Вью категории: FilterBar (статус/сортировка/группировка/поиск с
/// пер-категориальным сохранением состояния), SWR-кэш с ремоунтом,
/// sequence-загрузка (500ms delay при поиске), статус-секции/франшизные
/// группы/одна сетка, stuck-reload «Синхронизации», optimistic
/// прогресс/удаление/статус.
///
/// MediaGrid/SectionRow — слайверы (решение #37) → вью тоже возвращает
/// СПИСОК СЛАЙВЕРОВ; страница собирает их в общий CustomScrollView
/// (#main-scroll).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/filter-and-sort/filter_bar.dart';
import '../features/prefetch-details/media_detail_prefetch.dart';
import '../shared/api/api.dart';
import '../shared/api/jobs_client.dart';
import '../shared/api/navigation_categories.dart';
import '../shared/i18n/index.dart';
import '../shared/types/enums.dart';
import '../shared/types/models.dart';
import '../shared/ui/toast.dart';
import '../shared/utils/swr_cache.dart';
import '../shared/utils/ui_settings.dart';
import '../features/update-progress/optimistic_progress.dart';
import '../widgets/media-grid/media_grid.dart';
import '../widgets/media-grid/section_row.dart';
import 'category_model.dart';

/// Модульное состояние (script module): переживает ремоунты вью.
final Map<String, SavedCategoryState> savedCategoryState =
    <String, SavedCategoryState>{};
final SwrCache<List<MediaItem>> categoryCache = SwrCache<List<MediaItem>>();

class SavedCategoryState {
  final StatusFilter status;
  final GroupBy groupBy;
  final String search;

  const SavedCategoryState({
    required this.status,
    required this.groupBy,
    required this.search,
  });
}

/// Франшизная группа (derived-структура).
class FranchiseGroup {
  final String name;
  final List<MediaItem> items;

  const FranchiseGroup({required this.name, required this.items});
}

/// Строка статус-секции 1-в-1 со statusSections.
class _CategoryViewSections {
  final Translations t;
  _CategoryViewSections(this.t);

  List<StatusSection> build() => [
        StatusSection(
            status: MediaStatus.inProgress, title: t.status.inProgress),
        StatusSection(
            status: MediaStatus.planned, title: t.status.planned),
        StatusSection(
            status: MediaStatus.completed, title: t.status.completed),
        StatusSection(
            status: MediaStatus.onHold, title: t.status.paused),
        StatusSection(
            status: MediaStatus.dropped, title: t.status.dropped),
      ];
}

class CategoryView extends ConsumerStatefulWidget {
  final Category category;
  final bool active;
  final int refreshKey;
  final void Function(MediaItem item) onOpen;
  final VoidCallback onMediaChanged;
  final void Function(MediaItem item)? onEdit;

  const CategoryView({
    super.key,
    required this.category,
    this.active = true,
    required this.refreshKey,
    required this.onOpen,
    required this.onMediaChanged,
    this.onEdit,
  });

  @override
  ConsumerState<CategoryView> createState() => _CategoryViewState();
}

class _CategoryViewState extends ConsumerState<CategoryView> {
  StatusFilter _status = const StatusFilter.all();
  GroupBy _groupBy = groupByStatus;
  String _search = '';
  List<MediaItem> _allItems = const <MediaItem>[];
  int _totalCount = 0;
  bool _loading = true;
  // ignore: unused_field
  bool _refreshing = false; // фоновый refetch: дим грида + спиннер (см. Пояснения)
  Object? _loadError;
  int _requestSequence = 0;

  int? _prevRefreshKey;
  int _stuckReloadRevision = -1;

  /// таймер 500ms-дебаунса поиска ($effect cleanup).
  Timer? _loadDebounce;
  Timer? _stuckReloadTimer;

  // Memoized derived state so hover/scroll/resize rebuilds skip sorting & counting.
  List<MediaItem>? _memoItems;
  StatusFilter? _memoStatus;
  List<SortRule>? _memoPriorities;
  List<MediaItem> _memoFilteredItems = const <MediaItem>[];
  Map<StatusFilter, int>? _memoStatusCounts;
  List<MediaItem>? _memoCountsSource;
  List<MediaItem>? _memoGroupsSource;
  String? _memoGroupsKey;
  List<StatusGroup> _memoStatusGroups = const <StatusGroup>[];
  List<FranchiseGroup> _memoFranchiseGroups = const <FranchiseGroup>[];

  @override
  void initState() {
    super.initState();
    final initial = categoryCache.peek(widget.category) ?? const <MediaItem>[];
    _allItems = initial;
    _totalCount = initial.length;
    _loading = initial.isEmpty;
    _applySavedState(isInitialMount: true);
  }

  @override
  void dispose() {
    _loadDebounce?.cancel();
    _stuckReloadTimer?.cancel();
    super.dispose();
  }

  /// $effect.pre: смена категории → сохранить состояние + подставить
  /// кэш/сохранённые фильтры (до отрисовки — stale-список не рендерится).
  void _applySavedState({required bool isInitialMount}) {
    final saved = savedCategoryState[widget.category];
    final settings = ref.read(uiSettingsProvider);
    // statusFilter — строка ('all' | '0'..'4'); 'all' → int.tryParse null.
    final parsedStatus = int.tryParse(settings.statusFilter);
    void apply() {
      _status = saved?.status ??
          (parsedStatus == null
              ? const StatusFilter.all()
              : StatusFilter.status(parsedStatus));
      _groupBy = saved?.groupBy ?? groupByStatus;
      _search = saved?.search ?? '';
      final cached = categoryCache.peek(widget.category);
      if (cached != null) {
        _allItems = cached;
        _totalCount = cached.length;
        _loading = false;
      } else if (!isInitialMount) {
        // Live-переключение без кэша: loading=false — серый placeholder не
        // мигает, контент встанет после loadItems.
        _loading = false;
      }
    }

    if (isInitialMount) {
      apply();
    } else {
      setState(apply);
    }
  }

  @override
  void didUpdateWidget(CategoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.category != oldWidget.category) {
      _applySavedState(isInitialMount: false);
    }
  }

  /// Вью не активна — эффекты не гоняются (Svelte рендерит только active).
  @override
  Widget build(BuildContext context) {
    // Реактивный тихий рефетч во время и при завершении фоновых задач (в т.ч. в IndexedStack).
    ref.listen<JobsState>(jobsClientProvider, (previous, next) {
      final prevActive = previous?.jobs.any(isActiveJob) ?? false;
      final nextActive = next.jobs.any(isActiveJob);
      final settledChanged =
          previous != null && next.settledVersion != previous.settledVersion;
      final progressChanged =
          previous != null && next.progressVersion != previous.progressVersion;
      final activeDropped = prevActive && !nextActive;
      if (settledChanged || progressChanged || activeDropped) {
        if (settledChanged || activeDropped) {
          _stuckReloadTimer?.cancel();
          _stuckReloadTimer = null;
        }
        categoryCache.clear();
        _lastFetchEffectKey = null;
        if (!widget.active) return;
        ref.read(mediaDetailCacheProvider).clear();
        PaintingBinding.instance.imageCache.clear();
        _refresh();
      }
    });

    if (!widget.active) return const SliverToBoxAdapter(child: SizedBox.shrink());

    final sortPriorities =
        ref.watch(uiSettingsProvider.select((s) => s.sortPriorities));

    // $effect (fetch): смена категории/refreshKey → invalidate; search/primary sort
    // пересобирают; promotedCategories() — пересборка при смене снимка.
    ref.listen(navigationCategoriesProvider, (_, _) {});
    _runFetchEffect(sortPriorities);
    _runStuckReloadEffect();

    if (!identical(_memoItems, _allItems) ||
        _memoStatus != _status ||
        !_sameSortPriorities(_memoPriorities, sortPriorities)) {
      _memoItems = _allItems;
      _memoStatus = _status;
      _memoPriorities = List<SortRule>.of(sortPriorities);
      _memoFilteredItems = sortMediaItems(
        filterByStatus(_allItems, _status.isAll ? 'all' : '${_status.status}'),
        sortPriorities,
      );
    }
    final filteredItems = _memoFilteredItems;

    if (!identical(_memoCountsSource, _allItems)) {
      _memoCountsSource = _allItems;
      _memoStatusCounts = _countStatuses(_allItems);
    }
    final counts = _memoStatusCounts!;

    return SliverMainAxisGroup(slivers: [
      if (widget.active) ...[
        SliverToBoxAdapter(
          child: FilterBar(
            status: _status,
            sortPriorities: sortPriorities,
            groupBy: _groupBy,
            search: _search,
            counts: counts,
            totalCount: _totalCount,
            shownCount: filteredItems.length,
            onStatusChange: _updateStatus,
            onSortPrioritiesChange: _updateSortPriorities,
            onGroupByChange: _updateGroupBy,
            onSearchChange: _updateSearch,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)), // space-y-4
      ],
      ..._contentSlivers(filteredItems),
    ]);
  }

  List<Widget> _contentSlivers(List<MediaItem> filteredItems) {
    final t = ref.watch(tProvider);
    // SECTION_ROW_LIMIT: франшизная группировка сворачивается в одну сетку.
    const sectionRowLimit = 40;
    final useSingleGrid =
        filteredItems.length > sectionRowLimit && _groupBy == groupByFranchise;

    Widget mediaGridSliver(List<MediaItem> gridItems) {
      return MediaGrid(
        items: gridItems,
        loading: _loading,
        error: _loadError,
        onRetry: _refresh,
        onOpen: widget.onOpen,
        onProgress: _updateProgress,
        onProgressCommitted: widget.onMediaChanged,
        onStatusChange: _handleItemStatusChange,
        onEpisodeStep: _stepEpisode,
        onDelete: _removeItem,
        onEdit: widget.onEdit,
      );
    }

    if (_loadError != null && _allItems.isEmpty) {
      return [mediaGridSliver(const <MediaItem>[])];
    }
    if (useSingleGrid) {
      return [mediaGridSliver(filteredItems)];
    }
    if (_groupBy == groupByStatus) {
      final cacheKey = 'status|${_statusKey()}|${t.$meta.locale.languageCode}';
      if (!identical(_memoGroupsSource, filteredItems) || _memoGroupsKey != cacheKey) {
        _memoGroupsSource = filteredItems;
        _memoGroupsKey = cacheKey;
        final sections = _CategoryViewSections(t).build();
        _memoStatusGroups =
            buildStatusGroups(filteredItems, _statusKey(), sections);
      }
      final statusGroups = _memoStatusGroups;
      if (statusGroups.isEmpty && !_loading) {
        return [mediaGridSliver(const <MediaItem>[])];
      }
      return [
        for (var i = 0; i < statusGroups.length; i++) ...[
          if (i > 0) const SliverToBoxAdapter(child: SizedBox(height: 32)), // space-y-8
          SectionRow(
            key: ValueKey(statusGroups[i].status.value),
            title: statusGroups[i].title,
            items: statusGroups[i].items,
            onRetry: _refresh,
            onOpen: widget.onOpen,
            onProgress: _updateProgress,
            onProgressCommitted: widget.onMediaChanged,
            onStatusChange: _handleItemStatusChange,
            onEpisodeStep: _stepEpisode,
            onDelete: _removeItem,
            onEdit: widget.onEdit,
          ),
        ],
      ];
    }
    if (_groupBy == groupByFranchise) {
      final cacheKey = 'franchise|${t.$meta.locale.languageCode}';
      if (!identical(_memoGroupsSource, filteredItems) || _memoGroupsKey != cacheKey) {
        _memoGroupsSource = filteredItems;
        _memoGroupsKey = cacheKey;
        _memoFranchiseGroups = _franchiseGroups(filteredItems);
      }
      final franchiseGroups = _memoFranchiseGroups;
      if (franchiseGroups.isEmpty && !_loading) {
        return [mediaGridSliver(const <MediaItem>[])];
      }
      return [
        for (var i = 0; i < franchiseGroups.length; i++) ...[
          if (i > 0) const SliverToBoxAdapter(child: SizedBox(height: 32)), // space-y-8
          SectionRow(
            key: ValueKey(franchiseGroups[i].name),
            title: franchiseGroups[i].name,
            items: franchiseGroups[i].items,
            onRetry: _refresh,
            onOpen: widget.onOpen,
            onProgress: _updateProgress,
            onProgressCommitted: widget.onMediaChanged,
            onStatusChange: _handleItemStatusChange,
            onEpisodeStep: _stepEpisode,
            onDelete: _removeItem,
            onEdit: widget.onEdit,
          ),
        ],
      ];
    }
    return [mediaGridSliver(filteredItems)];
  }

  String _statusKey() => _status.isAll ? 'all' : '${_status.status}';

  /// Ключ зависимостей fetch-эффекта (аналог $effect-трекинга: эффект
  /// перезапускается только при реальном изменении входов, не на каждом
  /// rebuild — иначе sequence растёт и ответы отбрасываются).
  String? _lastFetchEffectKey;

  String _primarySortKey(List<SortRule> priorities) {
    for (final rule in priorities) {
      if (rule.enabled) {
        return '${rule.criterion.wire}:${rule.direction.wire}';
      }
    }
    return 'default';
  }

  /// $effect: загрузка/инвалидация кэша.
  void _runFetchEffect(List<SortRule> sortPriorities) {
    final promoted = ref.read(navigationCategoriesProvider);
    final key = '${widget.category}|${widget.refreshKey}|$_search|${_primarySortKey(sortPriorities)}|'
        '${promoted.map((p) => p.id).join(',')}';
    if (key == _lastFetchEffectKey) return;
    _lastFetchEffectKey = key;

    final revisionChanged =
        _prevRefreshKey != null && widget.refreshKey != _prevRefreshKey;
    _prevRefreshKey = widget.refreshKey;
    if (revisionChanged) {
      categoryCache.invalidate(widget.category);
    }
    final sequence = ++_requestSequence;
    _loadDebounce?.cancel();
    // FilterBar already debounces search input; avoid double-debouncing here.
    unawaited(_loadItems(sequence, sortPriorities));
  }

  /// Страховка: «Синхронизация» без активных задач → тихий контрольный рефетч через 2 секунды.
  void _runStuckReloadEffect() {
    final jobs = ref.read(jobsClientProvider);
    final hasActiveJobs = jobs.jobs.any(isActiveJob);
    final stuck = _allItems
        .any((item) => item.syncStatus == SyncStatus.syncing);
    if (hasActiveJobs || !stuck) {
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
      final stillStuck = _allItems
          .any((item) => item.syncStatus == SyncStatus.syncing);
      if (!stillStuck) return;
      _stuckReloadRevision = revisionKey;
      _refresh();
    });
  }

  bool _isSameSnapshot(List<MediaItem> a, List<MediaItem> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.id != y.id ||
          x.updatedAt != y.updatedAt ||
          x.syncStatus != y.syncStatus ||
          x.coverUrl != y.coverUrl ||
          x.title != y.title ||
          x.status != y.status ||
          x.score != y.score) {
        return false;
      }
    }
    return true;
  }

  Future<void> _loadItems(int sequence, [List<SortRule>? sortPriorities]) async {
    setState(() {
      if (_allItems.isEmpty) {
        _loading = true;
      } else {
        _refreshing = true;
      }
      _loadError = null;
    });

    try {
      final effectivePriorities =
          sortPriorities ?? ref.read(uiSettingsProvider).sortPriorities;
      final filters = categoryFilters(
        widget.category,
        _search,
        'newest',
        sortPriorities: effectivePriorities,
        promoted: ref.read(navigationCategoriesProvider),
      ).copyWithFields(limit: 500);
      final page = await ref.read(apiClientProvider).getMediaWithCount(filters);
      if (!mounted) return;
      if (sequence == _requestSequence) {
        final found = page.items;
        setState(() {
          _loading = false;
          _refreshing = false;
          _totalCount = page.totalCount;
          if (_isSameSnapshot(_allItems, found)) return;
          // Anti-stale: pending optimistic значения штампуются на новые items.
          reconcileListProgress(
              ProviderScope.containerOf(context, listen: false), found);
          _allItems = found;
          if (_search.trim().isEmpty) {
            categoryCache.set(widget.category, found);
          }
        });
      }
    } catch (error) {
      if (!mounted) return;
      if (sequence == _requestSequence) {
        setState(() {
          _loadError = error;
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  void _refresh() {
    categoryCache.invalidate(widget.category);
    unawaited(_loadItems(++_requestSequence));
  }

  Future<void> _updateProgress(String id, int currentProgress) async {
    setState(() {
      _allItems = _allItems.map((item) {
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
      categoryCache.set(widget.category, _allItems);
    });
    await ref.read(apiClientProvider).setProgress(id, currentProgress);
  }

  bool _sameSortPriorities(List<SortRule>? a, List<SortRule> b) {
    if (a == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].criterion != b[i].criterion ||
          a[i].direction != b[i].direction ||
          a[i].enabled != b[i].enabled) {
        return false;
      }
    }
    return true;
  }

  static final RegExp _franchiseSeparatorRe = RegExp(r'[:\-\/]');

  Map<StatusFilter, int> _countStatuses(List<MediaItem> list) {
    var planned = 0;
    var inProgress = 0;
    var completed = 0;
    var onHold = 0;
    var dropped = 0;
    for (final item in list) {
      switch (item.status) {
        case MediaStatus.planned:
          planned++;
        case MediaStatus.inProgress:
          inProgress++;
        case MediaStatus.completed:
          completed++;
        case MediaStatus.onHold:
          onHold++;
        case MediaStatus.dropped:
          dropped++;
      }
    }
    return <StatusFilter, int>{
      const StatusFilter.all(): list.length,
      StatusFilter.status(MediaStatus.planned.value): planned,
      StatusFilter.status(MediaStatus.inProgress.value): inProgress,
      StatusFilter.status(MediaStatus.completed.value): completed,
      StatusFilter.status(MediaStatus.onHold.value): onHold,
      StatusFilter.status(MediaStatus.dropped.value): dropped,
    };
  }

  Future<void> _removeItem(MediaItem item) async {
    final prevItems = _allItems;
    final prevTotal = _totalCount;
    setState(() {
      _allItems = _allItems.where((i) => i.id != item.id).toList();
      if (_totalCount > 0) _totalCount--;
      categoryCache.set(widget.category, _allItems);
    });
    final t = ref.read(tProvider);
    try {
      await ref.read(apiClientProvider).deleteMedia(item.id);
      widget.onMediaChanged();
    } catch (_) {
      setState(() {
        _allItems = prevItems;
        _totalCount = prevTotal;
        categoryCache.set(widget.category, prevItems);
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

  void _updateStatus(StatusFilter value) {
    setState(() {
      _status = value;
      savedCategoryState[widget.category] = SavedCategoryState(
          status: value, groupBy: _groupBy, search: _search);
    });
    // uiSettings.setStatusFilter — persist (fire-and-forget).
    unawaited(
        ref.read(uiSettingsProvider.notifier).setStatusFilter(_statusKey()));
  }

  void _updateSortPriorities(List<SortRule> priorities) {
    unawaited(
        ref.read(uiSettingsProvider.notifier).setSortPriorities(priorities));
  }

  void _updateGroupBy(GroupBy value) {
    setState(() {
      _groupBy = value;
      savedCategoryState[widget.category] = SavedCategoryState(
          status: _status, groupBy: value, search: _search);
    });
  }

  void _updateSearch(String value) {
    setState(() {
      _search = value;
      savedCategoryState[widget.category] = SavedCategoryState(
          status: _status, groupBy: _groupBy, search: value);
    });
  }

  void _stepEpisode(MediaItem item, int newWatched) {
    if (item.type != MediaType.tvshow) return;
    // Контроллер владеет optimistic-значением и PUT; зеркало на прокси-
    // объект грида — абсолют, не дельта (иначе двойной счёт кликов).
    ref
        .read(optimisticProgressProvider.notifier)
        .reconcile(item.id, newWatched);
  }

  void _handleItemStatusChange(MediaItem item, MediaStatus newStatus) {
    setState(() {
      _allItems = _allItems
          .map((x) => x.id == item.id ? x.copyWithFields(status: newStatus) : x)
          .toList();
      categoryCache.set(widget.category, _allItems);
    });
  }

  /// Франшизная группировка: franchiseName → префикс по :\-/ → noFranchise (O(N)).
  List<FranchiseGroup> _franchiseGroups(List<MediaItem> filteredItems) {
    if (_groupBy != groupByFranchise) return const <FranchiseGroup>[];

    final map = <String, List<MediaItem>>{};
    final noFranchise = <MediaItem>[];
    final t = ref.read(tProvider);

    // Pre-index prefix frequencies in O(N) so sibling lookup is O(1) instead of O(N).
    final lowerTitles = List<String>.filled(filteredItems.length, '');
    final prefixCounts = <String, int>{};
    for (var i = 0; i < filteredItems.length; i++) {
      final rawTitle = filteredItems[i].title.trim();
      final lower = rawTitle.toLowerCase();
      lowerTitles[i] = lower;
      final sepIdx = lower.indexOf(_franchiseSeparatorRe);
      if (sepIdx > 2) {
        final p = lower.substring(0, sepIdx).trim();
        if (p.length >= 3) {
          prefixCounts[p] = (prefixCounts[p] ?? 0) + 1;
        }
      }
      if (lower.length >= 3) {
        prefixCounts[lower] = (prefixCounts[lower] ?? 0) + 1;
      }
    }

    for (var i = 0; i < filteredItems.length; i++) {
      final item = filteredItems[i];
      String? name = item.franchiseName?.trim();
      if (name == null || name.isEmpty) {
        final title = item.title.trim();
        final lower = lowerTitles[i];
        final colonIdx = title.indexOf(_franchiseSeparatorRe);
        if (colonIdx > 2) {
          final prefix = title.substring(0, colonIdx).trim();
          final lowerPrefix = prefix.toLowerCase();
          if (prefix.length >= 3 && (prefixCounts[lowerPrefix] ?? 0) > 1) {
            name = prefix;
          }
        } else if (title.length >= 3 && (prefixCounts[lower] ?? 0) > 1) {
          name = title;
        }
      }

      if (name != null && name.isNotEmpty) {
        map.putIfAbsent(name, () => <MediaItem>[]).add(item);
      } else {
        noFranchise.add(item);
      }
    }

    final groups = <FranchiseGroup>[
      for (final entry in map.entries)
        FranchiseGroup(name: entry.key, items: entry.value),
    ];

    if (noFranchise.isNotEmpty) {
      groups.add(FranchiseGroup(
          name: t.grouping.noFranchise, items: noFranchise));
    }

    return groups;
  }
}
