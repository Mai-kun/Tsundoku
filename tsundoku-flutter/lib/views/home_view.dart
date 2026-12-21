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
import '../features/filter-and-sort/filter_bar.dart';
import '../features/lists/list_picker.dart';
import '../features/prefetch-details/media_detail_prefetch.dart';
import '../features/update-progress/optimistic_progress.dart';
import '../shared/api/api.dart';
import '../shared/api/server_session.dart';
import '../shared/api/franchise_counting.dart';
import '../shared/api/jobs_client.dart';
import '../shared/api/navigation_categories.dart';
import '../shared/i18n/index.dart';
import '../shared/search/omni_library.dart';
import '../shared/search/search_command_field.dart';
import '../shared/search/search_commands.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/types/enums.dart';
import '../shared/types/models.dart';
import '../shared/ui/button.dart';
import '../shared/ui/popover_menu.dart';
import '../shared/ui/segmented_control.dart';
import '../shared/ui/text_field.dart';
import '../shared/ui/toast.dart';
import '../shared/utils/swr_cache.dart';
import '../shared/utils/ui_settings.dart';
import '../widgets/media-grid/animated_media_grid.dart';
import '../widgets/media-grid/media_grid.dart';
import 'category_model.dart';

const String homeKey = 'home';
final homeCacheProvider = serverSwrCacheProvider<List<MediaItem>>();
final homeRandomPickSignal = ValueNotifier<int>(0);
final homeSearchSignal = ValueNotifier<String?>(null);

/// The library is shared by Home, the built-in media categories, and promoted
/// categories. Anime and promoted categories use navigation IDs because they
/// can refine (or span) the media types stored in the library.
class HomeView extends ConsumerStatefulWidget {
  final Category? selectedCategory;
  final bool active;
  final int refreshKey;
  final Future<List<MediaItem>> Function()? loadLibraryCards;
  final VoidCallback? invalidateLibraryCards;
  final ValueChanged<MediaItem> onOpen;
  final VoidCallback onMediaChanged;
  final VoidCallback? onListsChanged;
  final ValueChanged<MediaItem>? onEdit;
  final ValueChanged<String>? onGroupCreated;
  final VoidCallback? onOpenStaleBacklog;
  final VoidCallback? onSearchCommandSettings;
  final VoidCallback? onSearchLibrary;
  final VoidCallback? onImportLibrary;
  final VoidCallback? onClearCategory;
  final bool initiallyOpenTimeBudget;

  const HomeView({
    super.key,
    this.selectedCategory,
    this.active = true,
    required this.refreshKey,
    this.loadLibraryCards,
    this.invalidateLibraryCards,
    required this.onOpen,
    required this.onMediaChanged,
    this.onListsChanged,
    this.onEdit,
    this.onGroupCreated,
    this.onOpenStaleBacklog,
    this.onSearchCommandSettings,
    this.onSearchLibrary,
    this.onImportLibrary,
    this.onClearCategory,
    this.initiallyOpenTimeBudget = false,
  });

  @override
  ConsumerState<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends ConsumerState<HomeView>
    with ServerDataState<HomeView> {
  static const _compactRows = 6;

  late final _homeCache = ref.read(homeCacheProvider);
  late List<MediaItem> _items = _homeCache.peek(homeKey) ?? const [];
  late bool _loading = _homeCache.peek(homeKey) == null;
  bool _partial = false;
  final _previewEdits = <String, MediaItem?>{};
  Object? _loadError;
  Set<String>? _searchIds;
  String _search = '';
  String? _searchType;
  String? _searchSource;
  int? _timeBudget;
  bool _compactCategory = false;
  bool _refreshing = false;
  bool _refreshQueued = false;
  int _searchSequence = 0;
  int _filterReset = 0;
  int _groupScopeSequence = 0;
  ({String category, Set<String> ids})? _groupScope;
  AppLifecycleListener? _pendingJobRefresh;
  Timer? _stuckReloadTimer;
  (int, int)? _stuckRevision;
  List<MediaItem> _randomPool = const [];

  Object? _viewKey;
  List<MediaGridSection> _sections = const [];
  Set<String>? _selection;
  Set<String>? _eligibleIds;
  Map<StatusFilter, int> _counts = const {};
  int _shown = 0;
  int _fits = 0;
  int _unknownPace = 0;
  int _finishable = 0;

  @override
  void initState() {
    super.initState();
    homeRandomPickSignal.addListener(_pickRandomTitle);
    homeSearchSignal.addListener(_useSearchSignal);
    if (widget.active) _refresh();
    _useSearchSignal();
  }

  @override
  void didUpdateWidget(HomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active ||
        widget.selectedCategory != oldWidget.selectedCategory ||
        widget.onListsChanged == null) {
      _endSelection();
    }
    if (widget.refreshKey != oldWidget.refreshKey) _previewEdits.clear();
    if (widget.active &&
        (!oldWidget.active || widget.refreshKey != oldWidget.refreshKey)) {
      _refresh();
    }
    if (widget.active && !oldWidget.active) _useSearchSignal();
    if (widget.active &&
        oldWidget.selectedCategory != widget.selectedCategory) {
      unawaited(_loadGroupScope());
    }
  }

  @override
  void dispose() {
    _pendingJobRefresh?.dispose();
    homeRandomPickSignal.removeListener(_pickRandomTitle);
    homeSearchSignal.removeListener(_useSearchSignal);
    _stuckReloadTimer?.cancel();
    super.dispose();
  }

  Future<List<MediaItem>> _loadPages({
    String? search,
    MediaFilters filters = const MediaFilters(
      sortBy: SortBy.createdAt,
      sortOrder: SortOrder.desc,
    ),
    required bool Function() current,
  }) async {
    final api = ref.read(apiClientProvider);
    final items = <String, MediaItem>{};
    int? offset = 0;
    while (current() && offset != null) {
      final page = await api.getMediaWithCount(
        filters.copyWithFields(
          search: search,
          limit: TsundokuApi.libraryPageSize,
          offset: offset,
        ),
      );
      for (final item in page.items) {
        items[item.id] = item;
      }
      offset = page.nextOffset(offset);
    }
    return items.values.toList();
  }

  Future<void> _refresh() async {
    if (widget.loadLibraryCards != null) {
      // Replaying a preview on activation can reconcile optimistic progress,
      // which must happen outside the widget lifecycle callback.
      scheduleMicrotask(() {
        if (isCurrentServerData && widget.active) {
          _showPreview(ref.read(omniLibraryProvider).preview);
        }
      });
    }
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }

    _refreshing = true;
    try {
      do {
        _refreshQueued = false;
        await _loadLibrary();
      } while (isCurrentServerData && widget.active && _refreshQueued);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _loadLibrary() async {
    if (_hasSearch) unawaited(_loadSearch());
    bool current() => isCurrentServerData && widget.active;
    if (_loadError != null || (!_loading && _items.isEmpty)) {
      setState(() {
        _loadError = null;
        _loading = true;
      });
    }
    try {
      final items =
          await (widget.loadLibraryCards?.call() ??
              _loadPages(current: current));
      if (!mounted || !isCurrentServerData || !widget.active) return;
      final reconciled = reconcileListProgress(
        ProviderScope.containerOf(context, listen: false),
        _withPreviewEdits(items),
      );
      setState(() {
        _items = reconciled;
        _partial = false;
        _previewEdits.clear();
        _loading = false;
        _loadError = null;
        _homeCache.set(homeKey, reconciled);
      });
      unawaited(_loadGroupScope());
    } catch (error) {
      if (!current()) return;
      setState(() {
        _loading = false;
        _loadError = error;
      });
    }
  }

  // A complete cached library stays visible during a refresh. On first load,
  // a preview can be opened or edited before the next page arrives.
  void _showPreview(List<MediaItem>? items) {
    if (items == null ||
        !isCurrentServerData ||
        !widget.active ||
        (!_partial && _items.isNotEmpty)) {
      return;
    }
    final reconciled = reconcileListProgress(
      ProviderScope.containerOf(context, listen: false),
      _withPreviewEdits(items),
    );
    setState(() {
      _partial = true;
      _loading = true;
      _loadError = null;
      _items = reconciled;
    });
  }

  List<MediaItem> _withPreviewEdits(List<MediaItem> items) {
    if (_previewEdits.isEmpty) return items;
    return [
      for (final item in items)
        if (_previewEdits.containsKey(item.id))
          ?_previewEdits[item.id]
        else
          item,
    ];
  }

  Future<void> _loadGroupScope() async {
    final sequence = ++_groupScopeSequence;
    final selected = widget.selectedCategory;
    final promoted = ref.read(navigationCategoriesProvider);
    if (_partial ||
        selected == null ||
        !_items.any((item) => item.isGroup) ||
        !promoted.any(
          (category) =>
              category.id == selected ||
              category.parentType.toLowerCase() == selected,
        )) {
      return;
    }

    bool current() =>
        isCurrentServerData && widget.active && sequence == _groupScopeSequence;
    try {
      final scoped = await _loadPages(
        filters: categoryFilters(selected, '', 'newest', promoted: promoted),
        current: current,
      );
      if (current()) {
        setState(
          () => _groupScope = (
            category: selected,
            ids: {
              for (final item in scoped)
                if (item.isGroup) item.id,
            },
          ),
        );
      }
    } catch (_) {
      // The visible snapshot can still be filtered locally.
    }
  }

  bool get _hasSearch =>
      _search.trim().isNotEmpty || _searchType != null || _searchSource != null;

  void _updateSearch(String value) =>
      _setSearch(value, _searchType, _searchSource);

  void _applySearchCommand(SearchCommand command) => _setSearch(
    command.query,
    command.mediaType ?? _searchType,
    command.source ?? _searchSource,
  );

  void _setSearch(String value, String? type, String? source) {
    if (value == _search && type == _searchType && source == _searchSource) {
      return;
    }
    final queryChanged =
        value.trim() != _search.trim() ||
        type != _searchType ||
        source != _searchSource;
    setState(() {
      _search = value;
      _searchType = type;
      _searchSource = source;
      if (queryChanged) _searchIds = null;
    });
    if (queryChanged) unawaited(_loadSearch());
  }

  void _useSearchSignal() {
    final query = homeSearchSignal.value;
    if (!widget.active || query == null) return;
    homeSearchSignal.value = null;
    final command = parseSearchCommand(query, ref.read(searchAliasesProvider));
    _setSearch(command.query, command.mediaType, command.source);
  }

  Future<void> _loadSearch() async {
    final sequence = ++_searchSequence;
    final query = _search.trim();
    if (!_hasSearch) return;
    bool current() =>
        isCurrentServerData && widget.active && sequence == _searchSequence;
    try {
      final results = await _loadPages(
        search: query,
        filters: MediaFilters(
          type: MediaType.tryFromWire(_searchType ?? ''),
          isAnime: _searchType == 'anime' ? true : null,
          source: _searchSource,
        ),
        current: current,
      );
      if (current()) {
        setState(() => _searchIds = {for (final item in results) item.id});
      }
    } catch (_) {
      // The visible snapshot can still be searched locally.
    }
  }

  void _refreshForJob() {
    _pendingJobRefresh?.dispose();
    _pendingJobRefresh = null;
    if (isCurrentServerData && widget.active) unawaited(_refresh());
  }

  void _checkStuckReload(JobsState jobs) {
    if (jobs.jobs.any(isActiveJob) ||
        !_items.any((item) => item.syncStatus == SyncStatus.syncing)) {
      _stuckReloadTimer?.cancel();
      _stuckReloadTimer = null;
      return;
    }
    final revision = (widget.refreshKey, jobs.settledVersion);
    if (_stuckRevision == revision || _stuckReloadTimer != null) return;
    _stuckReloadTimer = Timer(const Duration(seconds: 2), () {
      _stuckReloadTimer = null;
      if (!isCurrentServerData ||
          !widget.active ||
          ref.read(jobsClientProvider).jobs.any(isActiveJob)) {
        return;
      }
      _stuckRevision = revision;
      widget.invalidateLibraryCards?.call();
      unawaited(_refresh());
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loadLibraryCards != null) {
      ref.listen(
        omniLibraryProvider.select((state) => state.preview),
        (_, preview) => _showPreview(preview),
      );
    }
    ref.listen(navigationCategoriesProvider, (_, _) {
      if (widget.active) unawaited(_loadGroupScope());
    });
    ref.listen<JobsState>(jobsClientProvider, (previous, next) {
      if (!widget.active || previous == null || !isCurrentServerData) return;
      final settled = previous.settledVersion != next.settledVersion;
      final finished =
          previous.jobs.any(isActiveJob) && !next.jobs.any(isActiveJob);
      if (settled ||
          finished ||
          previous.progressVersion != next.progressVersion) {
        if (settled || finished) {
          _stuckReloadTimer?.cancel();
          _stuckReloadTimer = null;
        }
        ref.read(mediaDetailCacheProvider).clear();
        widget.invalidateLibraryCards?.call();
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (!settled &&
            !finished &&
            (lifecycle == AppLifecycleState.hidden ||
                lifecycle == AppLifecycleState.paused)) {
          // A terminal event supersedes intermediate progress. If the window
          // returns first, load the latest state even if the job is still active.
          _pendingJobRefresh ??= AppLifecycleListener(onShow: _refreshForJob);
        } else {
          _refreshForJob();
        }
      }
    });
    if (!widget.active) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }

    _checkStuckReload(ref.read(jobsClientProvider));
    final settings = ref.watch(uiSettingsProvider);
    final countMembers =
        ref.watch(franchiseCountingProvider).value?.mode ==
        FranchiseCountingMode.countMembers;
    final promoted = ref.watch(navigationCategoriesProvider);
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final status = MediaStatus.tryValue(
      int.tryParse(settings.statusFilter) ?? -1,
    )?.value;
    final selectedStatus = status == null
        ? const StatusFilter.all()
        : StatusFilter.status(status);
    final group = settings.defaultGroupBy;
    final columns = columnsForWidth(MediaQuery.sizeOf(context).width);
    final compact = widget.selectedCategory == null
        ? settings.homeClampRows
        : _compactCategory;
    final limit = compact ? columns * _compactRows : null;
    final viewKey = (
      _items,
      _partial,
      _search,
      _searchType,
      _searchSource,
      _searchIds,
      _groupScope,
      widget.selectedCategory,
      promoted,
      selectedStatus,
      group,
      settings.sortPriorities,
      settings.statusGroupOrder,
      limit,
      _timeBudget,
      settings.bookPageMinutes,
      settings.mangaChapterMinutes,
      countMembers,
      t,
      th,
    );
    if (_viewKey != viewKey) {
      _viewKey = viewKey;
      _deriveSections(
        t,
        th,
        settings,
        promoted,
        selectedStatus,
        group,
        limit,
        countMembers,
      );
      _eligibleIds = null;
      if (_selection case final ids? when ids.isNotEmpty) {
        ids.retainAll(_visibleIndividuals);
      }
    }

    final pending =
        _partial || (_items.isEmpty && (_loading || _loadError != null));
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: FilterBar(
            // A reset also discards pending input and debounce timers.
            key: ValueKey(_filterReset),
            status: selectedStatus,
            search: _search,
            groupBy: group,
            sortPriorities: settings.sortPriorities,
            counts: pending ? const {} : _counts,
            totalCount: pending ? null : _counts[const StatusFilter.all()] ?? 0,
            shownCount: pending ? null : _shown,
            onStatusChange: (value) => unawaited(
              ref
                  .read(uiSettingsProvider.notifier)
                  .setStatusFilter(value.status?.toString() ?? 'all'),
            ),
            onGroupByChange: (value) => unawaited(
              ref.read(uiSettingsProvider.notifier).setDefaultGroupBy(value),
            ),
            onSortPrioritiesChange: (value) => unawaited(
              ref.read(uiSettingsProvider.notifier).setSortPriorities(value),
            ),
            onSearchChange: _updateSearch,
            onSearchCommand: _applySearchCommand,
            onSearchCommandSettings: widget.onSearchCommandSettings,
            footer: _tools(t, th, compact),
          ),
        ),
        if (_selection case final ids?)
          PinnedHeaderSliver(
            child: Material(
              color: th.bgSurface,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(t.selectFlow.selected(count: ids.length)),
                    ),
                    FilledButton(
                      key: const ValueKey('selection-add'),
                      onPressed: ids.isEmpty ? null : _addSelection,
                      child: Text(t.selectFlow.add),
                    ),
                    IconButton(
                      key: const ValueKey('selection-cancel'),
                      tooltip: t.common.cancel,
                      onPressed: () => setState(_endSelection),
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_partial && _loading)
          SliverToBoxAdapter(
            child: LinearProgressIndicator(
              minHeight: 2,
              semanticsLabel: t.common.loading,
            ),
          ),
        if (_loadError != null && _sections.isNotEmpty)
          SliverToBoxAdapter(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(errorMessage(_loadError!, ref.watch(i18nProvider))),
                TextButton(
                  key: const ValueKey('library-retry'),
                  onPressed: _refresh,
                  child: Text(t.common.retry),
                ),
              ],
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        if (!_partial && _timeBudget != null && _fits + _unknownPace > 0) ...[
          SliverToBoxAdapter(
            child: _TimeBudgetSummary(
              t: t,
              th: th,
              totalFitting: _fits,
              unknownPace: _unknownPace,
              totalFinishable: _finishable,
              onReset: () => setState(() => _timeBudget = null),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
        MediaGrid(
          items: const [],
          sections: _sections,
          selectedIds: _selection ?? const {},
          onToggleSelection: _selection == null ? null : _toggleSelection,
          loading: _loading,
          error: _loadError,
          emptyContent: _sections.isEmpty && !pending && _loadError == null
              ? _emptyContent(t, th, status, promoted)
              : null,
          timeBudget: _timeBudget,
          onRetry: _refresh,
          onOpen: widget.onOpen,
          onProgress: _updateProgress,
          onProgressCommitted: widget.onMediaChanged,
          onStatusChange: (item, status) {
            if (!isCurrentServerData ||
                !_items.any(
                  (row) =>
                      row.id == item.id && row.cycleToken == item.cycleToken,
                )) {
              return;
            }
            var updated = item.copyWithFields(status: status);
            if (item.status == MediaStatus.completed &&
                status != MediaStatus.completed) {
              updated = writeCardProgress(updated, 0);
            }
            _replaceItem(item.id, updated);
          },
          onDelete: _removeItem,
          onEdit: widget.onEdit,
          onGroupCreated: widget.onGroupCreated,
          onEpisodeStep: (item, watched) => ref
              .read(optimisticProgressProvider.notifier)
              .reconcile(item.id, watched, cycleToken: item.cycleToken),
        ),
      ],
    );
  }

  // Only allocate the index in selection mode. Include the displayed sections
  // after filtering and row limits, never the full library or group members.
  Set<String> get _visibleIndividuals => _eligibleIds ??= {
    for (final section in _sections)
      for (final item in section.items)
        if (!item.isGroup) item.id,
  };

  void _endSelection() {
    _selection = null;
    _eligibleIds = null;
  }

  void _toggleSelection(String id) {
    final ids = _selection;
    if (!isCurrentServerData ||
        ids == null ||
        !_visibleIndividuals.contains(id)) {
      return;
    }
    setState(() {
      if (!ids.add(id)) ids.remove(id);
    });
  }

  Future<void> _addSelection() async {
    final ids = _selection;
    if (!isCurrentServerData || ids == null || ids.isEmpty) return;
    final snapshot = Set<String>.unmodifiable(ids);
    final confirmed = await pickListForSelection(
      context,
      mediaIds: snapshot,
      // The dialog blocks edits. Background refreshes can still hide titles.
      isCurrent: () =>
          isCurrentServerData &&
          identical(_selection, ids) &&
          ids.length == snapshot.length,
    );
    if (!isCurrentServerData || confirmed.isEmpty) return;
    if (identical(_selection, ids)) {
      setState(() {
        ids.removeAll(confirmed);
        if (ids.isEmpty) _endSelection();
      });
    }
    widget.onListsChanged?.call();
  }

  void _clearFilters() {
    if (!isCurrentServerData || !widget.active) return;
    _setSearch('', null, null);
    setState(() {
      _filterReset++;
      _timeBudget = null;
    });
    unawaited(ref.read(uiSettingsProvider.notifier).setStatusFilter('all'));
    if (widget.selectedCategory != null) widget.onClearCategory?.call();
  }

  Widget _emptyContent(
    Translations t,
    TsundokuTheme th,
    int? status,
    List<PromotedSubcategory> promoted,
  ) {
    final empty = _items.isEmpty;
    final budget = _timeBudget;
    if (!empty && budget != null && !_hasSearch && status == null) {
      return _TimeBudgetEmpty(
        t: t,
        th: th,
        label: formatTimeBudgetChip(budget, t: t),
        onReset: () => setState(() => _timeBudget = null),
      );
    }
    final category = widget.selectedCategory;
    final filters = [
      if (category != null)
        promoted.where((sub) => sub.id == category).firstOrNull?.label ??
            (searchCategoryTargets.contains(category)
                ? searchCategoryLabel(t, category)
                : category),
      if (status != null) statusLabel(MediaStatus.fromValue(status), t),
      ...searchCommandTargetLabels(t, _searchType, _searchSource),
      if (_search.trim().isNotEmpty) '"${_search.trim()}"',
      if (budget != null) formatTimeBudgetChip(budget, t: t),
    ];
    return Container(
      padding: const EdgeInsets.all(24),
      constraints: const BoxConstraints(minHeight: 240),
      decoration: BoxDecoration(
        color: th.bgSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Icon(
              empty ? LucideIcons.inbox : LucideIcons.search,
              color: th.textMuted,
            ),
            Semantics(
              liveRegion: true,
              child: Text(
                empty ? t.gridFlow.emptyLibrary : t.library.emptyTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: th.textPrimary,
                ),
              ),
            ),
            if (filters.isNotEmpty)
              Text(
                filters.join(' · '),
                textAlign: TextAlign.center,
                style: TextStyle(color: th.textSecondary),
              ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (empty && widget.onSearchLibrary != null)
                  FilledButton(
                    onPressed: widget.onSearchLibrary,
                    child: Text(t.gridFlow.findTitle),
                  ),
                if (empty && widget.onImportLibrary != null)
                  OutlinedButton(
                    onPressed: widget.onImportLibrary,
                    child: Text(t.gridFlow.importTitles),
                  ),
                if (filters.isNotEmpty)
                  TextButton(
                    onPressed: _clearFilters,
                    child: Text(t.gridFlow.clearFilters),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _deriveSections(
    Translations t,
    TsundokuTheme th,
    UiSettingsState settings,
    List<PromotedSubcategory> promoted,
    StatusFilter status,
    GroupBy group,
    int? limit,
    bool countMembers,
  ) {
    final selected = widget.selectedCategory;
    final selectedSub = promoted
        .where((category) => category.id == selected)
        .firstOrNull;
    final needle = _search.trim().toLowerCase();
    final matching = <MediaItem>[];
    final counts = <StatusFilter, int>{
      for (final status in MediaStatus.values) StatusFilter.of(status): 0,
    };
    final typeKeys = <String, String>{};
    final finishes = <String>{};
    final unknown = <MediaItem>[];
    int itemCount(MediaItem item, [int? matchingStatus]) {
      if (!countMembers || !item.isGroup) {
        return matchingStatus == null || item.status.value == matchingStatus
            ? 1
            : 0;
      }
      final size = item.memberCount > 0 ? item.memberCount : 1;
      if (matchingStatus == null) return size;
      if (item.memberStatusCounts.isNotEmpty) {
        return item.memberStatusCounts[matchingStatus] ?? 0;
      }
      return item.status.value == matchingStatus ? size : 0;
    }

    int visibleCount(Iterable<MediaItem> items) =>
        items.fold(0, (total, item) => total + itemCount(item, status.status));

    var total = 0;
    for (final item in _items) {
      if (_searchIds case final ids?) {
        if (!ids.contains(item.id)) continue;
      } else {
        if (_searchSource != null &&
            item.externalSource?.toLowerCase() != _searchSource) {
          continue;
        }
        if (_searchType == 'anime' && item.isAnime != true) continue;
        if (_searchType != null &&
            _searchType != 'anime' &&
            item.type.wire != _searchType) {
          continue;
        }
        if (needle.isNotEmpty &&
            !(item.title.toLowerCase().contains(needle) ||
                (item.romajiTitle?.toLowerCase().contains(needle) ?? false) ||
                (item.franchiseName?.toLowerCase().contains(needle) ??
                    false))) {
          continue;
        }
      }

      String? typeKey;
      if (selected != null || group == groupByType) {
        typeKey =
            promotedCategoryOfItem(item, promoted)?.id ??
            ((item.isAnime ?? false) ? searchTypeAnime : item.type.wire);
        final scoped = _groupScope;
        final scopedGroupMatch = item.isGroup && selected == scoped?.category
            ? scoped?.ids.contains(item.id)
            : null;
        final matches =
            scopedGroupMatch ??
            switch (selected) {
              null => true,
              searchTypeAnime => item.isAnime ?? false,
              _ when selectedSub != null => matchesSubcategory(
                item,
                selectedSub,
              ),
              _ => typeKey == selected,
            };
        if (!matches) continue;
        if (selectedSub != null || scopedGroupMatch == true) typeKey = selected;
      }

      final size = itemCount(item);
      total += size;
      if (countMembers && item.isGroup && item.memberStatusCounts.isNotEmpty) {
        for (final entry in item.memberStatusCounts.entries) {
          counts.update(
            StatusFilter.status(entry.key),
            (count) => count + entry.value,
            ifAbsent: () => entry.value,
          );
        }
      } else {
        counts.update(StatusFilter.of(item.status), (count) => count + size);
      }
      if (itemCount(item, status.status) == 0) continue;
      if (_timeBudget case final budget?) {
        if (item.status != MediaStatus.inProgress &&
            item.status != MediaStatus.planned) {
          continue;
        }
        final fit = evaluateTimeFit(
          item,
          budget,
          settings.bookPageMinutes,
          settings.mangaChapterMinutes,
          t: t,
        );
        if (fit.unknownPace) {
          unknown.add(item);
          if (typeKey != null) typeKeys[item.id] = typeKey;
          continue;
        }
        if (!fit.fits) continue;
        if (fit.canFinishNow) finishes.add(item.id);
      }
      matching.add(item);
      if (typeKey != null) typeKeys[item.id] = typeKey;
    }

    final sorted = sortMediaItems(matching, settings.sortPriorities);
    final ordered = finishes.isEmpty
        ? sorted
        : [
            ...sorted.where((item) => finishes.contains(item.id)),
            ...sorted.where((item) => !finishes.contains(item.id)),
          ];
    _counts = {...counts, const StatusFilter.all(): total};
    _fits = _timeBudget == null ? 0 : ordered.length;
    _finishable = finishes.length;
    _unknownPace = unknown.length;
    _randomPool = ordered;
    // Keep unestimated novels accessible, after known fits in each section.
    final results = unknown.isEmpty
        ? ordered
        : [...ordered, ...sortMediaItems(unknown, settings.sortPriorities)];

    List<MediaItem> clamp(List<MediaItem> items) =>
        limit != null && items.length > limit ? items.sublist(0, limit) : items;
    MediaGridSection section(
      Key key,
      String title,
      List<MediaItem> items, {
      bool inProgress = false,
    }) {
      final stale = inProgress ? items.where(isStaleInProgress).length : 0;
      return (
        key: key,
        heading: Builder(
          builder: (_) => Row(
            children: [
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      color: th.textPrimary,
                    ),
                  ),
                ),
              ),
              if (!_partial) ...[
                const SizedBox(width: 8),
                Badge(
                  backgroundColor: th.bgCard,
                  textColor: th.textMuted,
                  label: Text(
                    '${countMembers && status.isAll && group == groupByStatus ? items.length : visibleCount(items)}',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
              if (!_partial && stale > 0 && widget.onOpenStaleBacklog != null)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: _StaleBadge(
                      t: t,
                      th: th,
                      count: stale,
                      onTap: widget.onOpenStaleBacklog,
                    ),
                  ),
                ),
            ],
          ),
        ),
        items: clamp(items),
      );
    }

    if (group == groupByStatus) {
      final buckets = <MediaStatus, List<MediaItem>>{};
      for (final item in results) {
        final bucket = countMembers && status.status != null
            ? MediaStatus.fromValue(status.status!)
            : item.status;
        buckets.putIfAbsent(bucket, () => []).add(item);
      }
      _sections = [
        for (final status in settings.statusGroupOrder)
          if (buckets[status] case final items?)
            section(
              ValueKey(status),
              statusLabel(status, t),
              items,
              inProgress: status == MediaStatus.inProgress,
            ),
      ];
    } else if (group == groupByType) {
      final buckets = <String, List<MediaItem>>{};
      final labels = {for (final sub in promoted) sub.id: sub.label};
      for (final item in results) {
        buckets.putIfAbsent(typeKeys[item.id]!, () => []).add(item);
      }
      _sections = [
        for (final entry in buckets.entries)
          section(
            ValueKey((group, entry.key)),
            labels[entry.key] ?? t['navigation.${entry.key}'] as String,
            entry.value,
          ),
      ];
    } else if (group == groupByFranchise) {
      // A shared title prefix is not a franchise identity. Keep consolidated
      // cards intact and use the name only for older responses without IDs.
      final buckets = <(bool, String), List<MediaItem>>{};
      final ungrouped = <MediaItem>[];
      for (final item in results) {
        final id = item.franchiseId?.trim();
        final title = item.franchiseName?.trim();
        if (id != null && id.isNotEmpty) {
          buckets.putIfAbsent((true, id), () => []).add(item);
        } else if (title != null && title.isNotEmpty) {
          buckets.putIfAbsent((false, title), () => []).add(item);
        } else {
          ungrouped.add(item);
        }
      }
      _sections = [
        for (final entry in buckets.entries)
          section(
            ValueKey((group, entry.key)),
            entry.value
                    .map((item) => item.franchiseName?.trim())
                    .whereType<String>()
                    .where((title) => title.isNotEmpty)
                    .firstOrNull ??
                entry.value.first.title,
            entry.value,
          ),
        if (ungrouped.isNotEmpty)
          section(ValueKey((group, null)), t.grouping.noFranchise, ungrouped),
      ];
    } else {
      _sections = [
        if (results.isNotEmpty)
          (key: null, heading: null, items: clamp(results)),
      ];
    }
    _shown = _sections.fold(
      0,
      (total, section) => total + visibleCount(section.items),
    );
  }

  Widget _tools(Translations t, TsundokuTheme th, bool compact) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      TsundokuPopoverMenu<int?>(
        id: 'library-time-budget',
        options: [
          PopoverOption(value: null, label: t.timeBudget.options.all),
          PopoverOption(value: 15, label: t.timeBudget.options.m15),
          PopoverOption(value: 30, label: t.timeBudget.options.m30),
          PopoverOption(value: 45, label: t.timeBudget.options.m45),
          PopoverOption(value: 60, label: t.timeBudget.options.h1),
          PopoverOption(value: 90, label: t.timeBudget.options.h1_5),
          PopoverOption(value: 120, label: t.timeBudget.options.h2_plus),
        ],
        selected: _timeBudget,
        onSelect: (value) => setState(() => _timeBudget = value),
        label: t.timeBudget.filterTitle,
        placement: PopoverPlacement.bottomStart,
        openOnHover: true,
        closeDelay: 220,
        initiallyOpen: widget.initiallyOpenTimeBudget,
        footer: (_, footer) => _CustomTimeBudget(
          t: t,
          onApply: (value) {
            setState(() => _timeBudget = value);
            footer.close();
          },
        ),
        trigger: (context, ctx) => _timeBudget == null
            ? _PanelIconButton(
                tooltip: t.timeBudget.filterTitle,
                icon: LucideIcons.clock3,
                th: th,
                showTooltip: !ctx.isOpen,
              )
            : _PanelTextButton(
                label: formatTimeBudgetChip(_timeBudget!, t: t),
                icon: LucideIcons.clock3,
                th: th,
              ),
      ),
      _PanelIconButton(
        tooltip: t.home.randomPick,
        icon: LucideIcons.dices,
        th: th,
        onPressed: _partial ? null : _pickRandomTitle,
      ),
      _PanelIconButton(
        key: const ValueKey('library-row-limit'),
        tooltip: compact ? t.home.showAllRows : t.home.limitToSixRows,
        icon: LucideIcons.layoutGrid,
        th: th,
        selected: !compact,
        onPressed: () {
          if (widget.selectedCategory == null) {
            unawaited(
              ref.read(uiSettingsProvider.notifier).setHomeClampRows(!compact),
            );
          } else {
            setState(() => _compactCategory = !compact);
          }
        },
      ),
      if (widget.onListsChanged != null &&
          _selection == null &&
          _sections.isNotEmpty)
        TextButton.icon(
          key: const ValueKey('library-select'),
          onPressed: () => setState(() => _selection = <String>{}),
          icon: const Icon(LucideIcons.squareCheck, size: 16),
          label: Text(t.selectFlow.select),
        ),
      if (_selection != null)
        Text(t.selectFlow.individual, style: TextStyle(color: th.textMuted)),
      if (_searchType != null || _searchSource != null)
        SearchFilterChips(
          category: _searchType,
          source: _searchSource,
          onRemoveCategory: () => _setSearch(_search, null, _searchSource),
          onRemoveSource: () => _setSearch(_search, _searchType, null),
        ),
      if (_search.trim().isNotEmpty)
        InputChip(
          label: Text('"${_search.trim()}"'),
          onDeleted: () => _updateSearch(''),
          deleteIcon: const Icon(LucideIcons.x, size: 14),
        ),
    ],
  );

  void _replaceItem(String id, MediaItem? updated) {
    if (!isCurrentServerData) return;
    setState(() {
      _items = [
        for (final item in _items)
          if (item.id != id) item else ?updated,
      ];
      if (_partial) {
        _previewEdits[id] = updated;
      } else {
        _homeCache.set(homeKey, _items);
      }
    });
  }

  // Repeat writes are sent directly by CardProgressState with the originating
  // token. This legacy callback must never acquire a token from a newer row.
  Future<void> _updateProgress(String id, int value) async {
    if (!isCurrentServerData) return;
    for (final item in _items) {
      if (item.id == id && item.cycleToken == null) {
        _replaceItem(id, writeCardProgress(item, value));
        break;
      }
    }
    await ref.read(apiClientProvider).setProgress(id, value);
  }

  Future<void> _removeItem(MediaItem item) async {
    _replaceItem(item.id, null);
    final t = ref.read(tProvider);
    try {
      await ref.read(apiClientProvider).deleteMedia(item.id);
      widget.onMediaChanged();
    } catch (_) {
      if (!isCurrentServerData) return;
      if (!_items.any((current) => current.id == item.id)) {
        setState(() {
          _items = [..._items, item];
          if (_partial) {
            _previewEdits.remove(item.id);
          } else {
            _homeCache.set(homeKey, _items);
          }
        });
      }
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

  void _pickRandomTitle() {
    if (_partial) return;
    final t = ref.read(tProvider);
    final active = _randomPool
        .where(
          (item) =>
              item.status == MediaStatus.inProgress ||
              item.status == MediaStatus.planned,
        )
        .toList();
    final pool = active.isEmpty ? _randomPool : active;
    if (pool.isEmpty) {
      showToast(
        ref,
        ToastOptions(
          title: t.home.randomEmpty,
          description: t.toast.descNoItems,
          type: ToastType.warning,
        ),
      );
      return;
    }
    final pick = pool[math.Random().nextInt(pool.length)];
    showToast(
      ref,
      ToastOptions(
        title: t.home.randomPickToast(title: pick.title),
        description: t.toast.descActionDone,
      ),
    );
    widget.onOpen(pick);
  }
}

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
            horizontal: 10,
            vertical: 4,
          ), // px-2.5 py-1
          decoration: BoxDecoration(
            color: const Color(0x1AF59E0B), // bg-amber-500/10
            borderRadius: BorderRadius.circular(999), // rounded-full
            border: Border.all(
              color: const Color(0x4DF59E0B),
            ), // border-amber-500/30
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

/// Time summary with an accent border and a reset action.
class _TimeBudgetSummary extends StatelessWidget {
  final Translations t;
  final TsundokuTheme th;
  final int totalFitting;
  final int unknownPace;
  final int totalFinishable;
  final VoidCallback onReset;

  const _TimeBudgetSummary({
    required this.t,
    required this.th,
    required this.totalFitting,
    required this.unknownPace,
    required this.totalFinishable,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 10,
        ), // px-4 py-2.5
        decoration: BoxDecoration(
          color: th.accent.withAlpha(26), // bg-accent/10
          borderRadius: BorderRadius.circular(12), // rounded-xl
          border: Border.all(
            color: th.accent.withAlpha(77),
          ), // border-accent/30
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
              child: const Icon(
                LucideIcons.clock3,
                size: 14,
                color: Color(0xFFA5B4FC),
              ),
            ),
            const SizedBox(width: 8), // gap-2
            Expanded(
              child: Text(
                [
                  if (totalFitting > 0)
                    t.timeBudget.summary(
                      fitting: totalFitting,
                      finishable: totalFinishable,
                    ),
                  if (unknownPace > 0)
                    t.gridFlow.unknownCount(count: unknownPace),
                ].join('\n'),
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w500, // font-medium
                  color: th.textPrimary, // text-ink
                ),
              ),
            ),
            TextButton(
              onPressed: onReset,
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

/// Empty state for the time budget.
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
          FilledButton(onPressed: onReset, child: Text(t.timeBudget.reset)),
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

class _PanelIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final TsundokuTheme th;
  final bool showTooltip;
  final bool? selected;
  final VoidCallback? onPressed;

  const _PanelIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.th,
    this.showTooltip = true,
    this.selected,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final active = selected == true;
    final radius = BorderRadius.circular(8);
    final square = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: active ? th.accent.withAlpha(32) : th.bgElevated,
        borderRadius: radius,
        border: Border.all(
          color: active ? th.accent.withAlpha(102) : Colors.white.withAlpha(26),
        ),
      ),
      child: Icon(icon, size: 16, color: active ? th.accentSoft : th.textMuted),
    );
    final body = onPressed == null
        ? IgnorePointer(child: square)
        : Semantics(
            button: true,
            selected: selected,
            child: InkWell(
              onTap: onPressed,
              borderRadius: radius,
              child: square,
            ),
          );
    if (showTooltip && tooltip.isNotEmpty) {
      return Tooltip(message: tooltip, child: body);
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
