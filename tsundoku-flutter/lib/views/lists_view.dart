import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../entities/media/model/cover_url.dart';
import '../entities/media/model/media_labels.dart';
import '../features/lists/create_list_modal.dart';
import '../shared/api/api.dart';
import '../shared/api/server_session.dart';
import '../shared/i18n/index.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/types/dtos.dart';
import '../shared/types/enums.dart';
import '../shared/types/models.dart';
import '../shared/ui/button.dart';
import '../shared/ui/confirm_dialog.dart';
import '../shared/ui/media_cover_placeholder.dart';
import '../shared/ui/toast.dart';
import '../shared/ui/tsundoku_image.dart';
import '../shared/utils/swr_cache.dart';
import '../widgets/media-grid/media_grid.dart';

final _listsSummarySwrProvider =
    serverSwrCacheProvider<List<CustomListSummary>>();
final _listDetailSwrProvider = serverSwrCacheProvider<CustomListDetail>();

class _SmartQueryData {
  final List<String> categories;
  final List<int> statuses;
  final int? maxEpisodes;
  final int? maxDurationMinutes;
  final int? maxPages;
  final num? minScore;

  const _SmartQueryData({
    required this.categories,
    required this.statuses,
    this.maxEpisodes,
    this.maxDurationMinutes,
    this.maxPages,
    this.minScore,
  });

  static _SmartQueryData? tryParse(String? jsonStr) {
    if (jsonStr == null || jsonStr.isEmpty) return null;
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map<String, dynamic>) return null;
      return _SmartQueryData(
        categories:
            (decoded['categories'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        statuses:
            (decoded['statuses'] as List<dynamic>?)
                ?.map((e) => (e as num).toInt())
                .toList() ??
            const [],
        maxEpisodes: (decoded['maxEpisodes'] as num?)?.toInt(),
        maxDurationMinutes: (decoded['maxDurationMinutes'] as num?)?.toInt(),
        maxPages: (decoded['maxPages'] as num?)?.toInt(),
        minScore: decoded['minScore'] as num?,
      );
    } catch (_) {
      return null;
    }
  }
}

class ListsView extends ConsumerStatefulWidget {
  final String? selectedListId;
  final int refreshKey;
  final bool active;
  final ScrollController? scrollController;
  final ValueChanged<String?>? onListSelected;
  final ValueChanged<MediaItem>? onOpen;
  final VoidCallback? onImportCompleted;
  final void Function(CustomListSummary? list)? onOpenCreateList;
  final VoidCallback? onOpenImport;
  final Widget Function(
    BuildContext context,
    CustomListSummary? editing,
    VoidCallback onClose,
    VoidCallback onSaved,
  )?
  createListModalBuilder;
  final Widget Function(
    BuildContext context,
    VoidCallback onClose,
    VoidCallback onImportCompleted,
    ValueChanged<String>? onNavigateToList,
  )?
  importModalBuilder;

  const ListsView({
    super.key,
    this.selectedListId,
    this.refreshKey = 0,
    this.active = true,
    this.scrollController,
    this.onListSelected,
    this.onOpen,
    this.onImportCompleted,
    this.onOpenCreateList,
    this.onOpenImport,
    this.createListModalBuilder,
    this.importModalBuilder,
  });

  @override
  ConsumerState<ListsView> createState() => ListsViewState();
}

class ListsViewState extends ConsumerState<ListsView>
    with ServerDataState<ListsView> {
  List<CustomListSummary> _lists = const [];
  CustomListDetail? _selected;
  bool _loading = true;
  int _loadVersion = 0;
  int? _loadedRefreshKey;
  String _error = '';
  OverlayEntry? _createOverlay;
  OverlayEntry? _importOverlay;
  CustomListSummary? _editing;
  final Set<String> _brokenCovers = {};

  @override
  void initState() {
    super.initState();
    if (widget.active) _loadLists();
  }

  @override
  void didUpdateWidget(covariant ListsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final listChanged = widget.selectedListId != oldWidget.selectedListId;
    if (widget.active && _loadedRefreshKey != widget.refreshKey) {
      if (listChanged && _selected?.id != widget.selectedListId) {
        _selected = null;
      }
      unawaited(_loadLists());
    } else if (listChanged) {
      final targetId = widget.selectedListId;
      if (targetId == null) {
        _loadVersion++;
        _selected = null;
        if (_loading) unawaited(_loadLists());
      } else if (_selected?.id != targetId) {
        unawaited(_openListById(targetId));
      }
    }
  }

  @override
  void dispose() {
    _closeCreateOverlay();
    _closeImportOverlay();
    super.dispose();
  }

  void _closeCreateOverlay() {
    _createOverlay?.remove();
    _createOverlay = null;
  }

  void _closeImportOverlay() {
    _importOverlay?.remove();
    _importOverlay = null;
  }

  void _markBroken(String url) {
    _brokenCovers.add(url);
  }

  IconData _listIcon(String? icon) {
    switch (icon) {
      case 'bookmark':
        return LucideIcons.bookmark;
      case 'heart':
        return LucideIcons.heart;
      case 'star':
        return LucideIcons.star;
      case 'sparkles':
        return LucideIcons.sparkles;
      case 'flame':
        return LucideIcons.flame;
      case 'list':
      default:
        return LucideIcons.list;
    }
  }

  String _formatUpdatedDate(String value, Locale locale) {
    try {
      final date = DateTime.parse(value);
      initializeDateFormatting(locale.wire);
      return DateFormat.yMMMd(locale.wire).format(date);
    } catch (_) {
      return value;
    }
  }

  Future<void> _loadLists() async {
    final version = ++_loadVersion;
    _loadedRefreshKey = widget.refreshKey;
    final listsCache = ref.read(_listsSummarySwrProvider);
    final cachedLists = listsCache.peek('all');
    if (cachedLists != null && _lists.isEmpty) {
      _lists = cachedLists;
    }
    setState(() {
      _loading = _lists.isEmpty;
      _error = '';
    });

    final locale = ref.read(i18nProvider);

    try {
      final lists = await ref.read(apiClientProvider).getLists();
      if (!isCurrentServerData || version != _loadVersion) return;
      listsCache.set('all', lists);

      CustomListDetail? selected = _selected;
      final requestedId = selected?.id ?? widget.selectedListId;
      if (requestedId != null) {
        try {
          selected = await ref
              .read(apiClientProvider)
              .getListDetail(requestedId);
          if (!isCurrentServerData || version != _loadVersion) return;
          ref.read(_listDetailSwrProvider).set(requestedId, selected);
        } catch (_) {
          selected = null;
        }
      }

      if (!isCurrentServerData || version != _loadVersion) return;
      setState(() {
        _lists = lists;
        _selected = selected;
        _loading = false;
      });
    } catch (caught) {
      if (!isCurrentServerData || version != _loadVersion) return;
      setState(() {
        _error = errorMessage(caught, locale);
        _loading = false;
      });
    }
  }

  Future<void> refreshLists() => _loadLists();

  Future<void> _openListById(String id, {bool notify = false}) async {
    final version = ++_loadVersion;
    final cachedDetail = ref.read(_listDetailSwrProvider).peek(id);
    setState(() {
      if (cachedDetail != null) _selected = cachedDetail;
      _loading = cachedDetail == null;
      _error = '';
    });

    final locale = ref.read(i18nProvider);

    try {
      final detail = await ref.read(apiClientProvider).getListDetail(id);
      if (!isCurrentServerData || version != _loadVersion) return;
      ref.read(_listDetailSwrProvider).set(id, detail);
      setState(() {
        _selected = detail;
        _loading = false;
      });
      if (notify) widget.onListSelected?.call(detail.id);
    } catch (caught) {
      if (!isCurrentServerData || version != _loadVersion) return;
      setState(() {
        _error = errorMessage(caught, locale);
        _loading = false;
      });
    }
  }

  Future<void> openList(CustomListSummary list) =>
      _openListById(list.id, notify: true);

  void closeList() {
    _loadVersion++;
    setState(() => _selected = null);
    widget.onListSelected?.call(null);
  }

  void openCreate([CustomListSummary? list]) {
    if (widget.onOpenCreateList != null) {
      widget.onOpenCreateList!(list);
      return;
    }
    _closeCreateOverlay();
    _editing = list;
    final entry = OverlayEntry(
      builder: (overlayContext) => Positioned.fill(
        child: Material(
          type: MaterialType.transparency,
          child: widget.createListModalBuilder != null
              ? widget.createListModalBuilder!(
                  overlayContext,
                  _editing,
                  _closeCreateOverlay,
                  () {
                    _closeCreateOverlay();
                    _loadLists();
                  },
                )
              : CreateListModal(
                  isOpen: true,
                  list: _editing,
                  onClose: _closeCreateOverlay,
                  onSaved: () {
                    _closeCreateOverlay();
                    _loadLists();
                  },
                ),
        ),
      ),
    );
    _createOverlay = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
  }

  void openImport() {
    if (widget.onOpenImport != null) {
      widget.onOpenImport!();
      return;
    }
    if (widget.importModalBuilder == null) return;
    _closeImportOverlay();
    final entry = OverlayEntry(
      builder: (overlayContext) => Positioned.fill(
        child: Material(
          type: MaterialType.transparency,
          child: widget.importModalBuilder!(
            overlayContext,
            _closeImportOverlay,
            () {
              widget.onImportCompleted?.call();
              _loadLists();
            },
            (id) => showImportedList(id),
          ),
        ),
      ),
    );
    _importOverlay = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
  }

  Future<void> removeList(CustomListSummary list) async {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);

    final confirmed = await confirmAction(
      ref,
      ConfirmRequest(
        key: 'delete-list',
        title: t.views.listConfirmDelete(name: list.name),
        confirmLabel: t.views.listConfirmDeleteBtn,
        danger: true,
      ),
    );

    if (!confirmed) return;

    final prevLists = _lists;
    final prevSelected = _selected;
    setState(() {
      _lists = _lists.where((l) => l.id != list.id).toList();
      if (_selected?.id == list.id) _selected = null;
      ref.read(_listsSummarySwrProvider).set('all', _lists);
      ref.read(_listDetailSwrProvider).invalidate(list.id);
    });

    try {
      await ref.read(apiClientProvider).deleteList(list.id);
      if (!isCurrentServerData) return;

      showToast(
        ref,
        ToastOptions(
          title: t.views.listDeleted,
          description: t.toast.descDeleted,
        ),
      );

      await _loadLists();
    } catch (caught) {
      if (!isCurrentServerData) return;
      setState(() {
        _lists = prevLists;
        _selected = prevSelected;
        ref.read(_listsSummarySwrProvider).set('all', prevLists);
      });
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(caught, locale),
          type: ToastType.error,
        ),
      );
    }
  }

  Future<void> removeItem(MediaItem item) async {
    final active = _selected;
    if (active == null) return;

    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);

    // Optimistic remove: patch both detail view and summary SWR cache immediately.
    final nextItems = active.items.where((v) => v.id != item.id).toList();
    final updatedDetail = CustomListDetail(
      id: active.id,
      name: active.name,
      description: active.description,
      icon: active.icon,
      color: active.color,
      createdAt: active.createdAt,
      items: nextItems,
      isSmart: active.isSmart,
      smartQueryJson: active.smartQueryJson,
    );
    final updatedSummaries = [
      for (final l in _lists)
        if (l.id == active.id)
          CustomListSummary(
            id: l.id,
            name: l.name,
            description: l.description,
            icon: l.icon,
            color: l.color,
            itemsCount: nextItems.length,
            updatedAt: l.updatedAt,
            previewCovers: nextItems
                .take(4)
                .map((item) => item.isCoverBlurred ? null : item.coverUrl)
                .toList(),
            isSmart: l.isSmart,
            smartQueryJson: l.smartQueryJson,
          )
        else
          l,
    ];
    ref.read(_listDetailSwrProvider).set(active.id, updatedDetail);
    ref.read(_listsSummarySwrProvider).set('all', updatedSummaries);
    setState(() {
      _selected = updatedDetail;
      _lists = updatedSummaries;
    });

    try {
      await ref.read(apiClientProvider).removeMediaFromList(active.id, item.id);
      if (!isCurrentServerData) return;

      showToast(
        ref,
        ToastOptions(
          title: t.views.listRemoved(name: active.name),
          description: t.toast.descDeleted,
        ),
      );

      await _loadLists();
    } catch (caught) {
      if (!isCurrentServerData) return;
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(caught, locale),
          type: ToastType.error,
        ),
      );

      // Revert from server
      try {
        final reloaded = await ref
            .read(apiClientProvider)
            .getListDetail(active.id);
        if (isCurrentServerData) setState(() => _selected = reloaded);
      } catch (_) {}
    }
  }

  Future<void> showImportedList(String id) async {
    await _loadLists();
    if (!isCurrentServerData) return;
    await _openListById(id, notify: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final tokens = TsundokuTheme.of(context);

    final Widget child = _selected != null
        ? KeyedSubtree(
            key: ValueKey('list-detail-${_selected!.id}'),
            child: _buildSelectedView(_selected!, t, tokens),
          )
        : KeyedSubtree(
            key: const ValueKey('lists-overview'),
            child: widget.scrollController == null
                ? _buildListsView(t, locale, tokens)
                : SingleChildScrollView(
                    controller: widget.scrollController,
                    padding: EdgeInsets.all(
                      Workspace.margin(MediaQuery.sizeOf(context).width),
                    ),
                    child: _buildListsView(t, locale, tokens),
                  ),
          );

    if (widget.scrollController != null) return child;
    final animated = AnimatedSwitcher(
      duration: tokens.reducedMotion || MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : Workspace.settle,
      switchInCurve: Workspace.curve,
      switchOutCurve: Curves.easeInCubic,
      child: child,
    );
    // Standalone routes may already live inside another vertical scroll view.
    return LayoutBuilder(
      builder: (context, constraints) => constraints.hasBoundedHeight
          ? SingleChildScrollView(child: animated)
          : animated,
    );
  }

  // ── Selected List View ───────────────────────────────────────────────────
  Widget _buildSelectedView(
    CustomListDetail selected,
    Translations t,
    TsundokuTheme tokens,
  ) {
    final listColor = customListColor(selected.color);
    final summary = _lists.where((l) => l.id == selected.id).firstOrNull;
    final type = Theme.of(context).textTheme;
    final margin = Workspace.margin(MediaQuery.sizeOf(context).width);
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.gap,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Workspace.related,
          runSpacing: Workspace.related,
          children: [
            TextButton.icon(
              icon: const Icon(LucideIcons.arrowLeft),
              label: Text(t.views.listBack),
              onPressed: closeList,
            ),
            Wrap(
              spacing: Workspace.related,
              runSpacing: Workspace.related,
              children: [
                OutlinedButton.icon(
                  onPressed: summary == null ? null : () => openCreate(summary),
                  icon: const Icon(LucideIcons.pencil),
                  label: Text(t.views.listEdit),
                ),
                TsundokuButton(
                  variant: ButtonVariant.danger,
                  onPressed: summary != null ? () => removeList(summary) : null,
                  disabled: summary == null,
                  child: Text(t.views.listDelete),
                ),
              ],
            ),
          ],
        ),
        Row(
          spacing: Workspace.field,
          children: [
            CircleAvatar(
              backgroundColor: listColor,
              foregroundColor: customListForeground(listColor),
              child: Icon(_listIcon(selected.icon)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(selected.name, style: type.titleLarge),
                  ),
                  Text(
                    t.views.listTitles(count: selected.items.length),
                    style: type.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (selected.description?.isNotEmpty ?? false)
          Text(selected.description!, style: type.bodyMedium),
        if (selected.isSmart)
          Wrap(
            spacing: Workspace.field,
            runSpacing: Workspace.related,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _ruleSummary(t, tokens, selected.smartQueryJson, compact: false),
              TextButton.icon(
                onPressed: summary == null ? null : () => openCreate(summary),
                icon: const Icon(LucideIcons.pencil),
                label: Text(t.views.smartEditRules),
              ),
            ],
          ),
        const SizedBox(height: Workspace.related),
      ],
    );
    final grid = MediaGrid(
      items: selected.items,
      showProgress: false,
      loading: _loading,
      error: _error.isNotEmpty ? _error : null,
      onRetry: summary != null ? () => openList(summary) : null,
      onOpen: widget.onOpen,
      onRemoveFromList: selected.isSmart ? null : removeItem,
    );
    final controller = widget.scrollController;
    if (controller == null) {
      return Column(
        children: [
          header,
          MediaGridView(grid: grid),
        ],
      );
    }
    return CustomScrollView(
      controller: controller,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(margin, margin, margin, 0),
          sliver: SliverToBoxAdapter(child: header),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(margin, 0, margin, margin),
          sliver: grid,
        ),
      ],
    );
  }

  // ── Lists Gallery View ───────────────────────────────────────────────────
  Widget _buildListsView(Translations t, Locale locale, TsundokuTheme tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Bar
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Workspace.related,
          runSpacing: Workspace.related,
          children: [
            OutlinedButton.icon(
              onPressed: openImport,
              icon: const Icon(LucideIcons.layers),
              label: Text(t.importModal.start),
            ),
            if (_lists.isNotEmpty)
              FilledButton.icon(
                onPressed: () => openCreate(),
                icon: const Icon(LucideIcons.plus),
                label: Text(t.views.listCreate),
              ),
          ],
        ),

        const SizedBox(height: Workspace.group),

        // Main content
        if (_loading)
          _buildLoadingGrid()
        else if (_error.isNotEmpty)
          _buildErrorBox(t, tokens)
        else if (_lists.isEmpty)
          _buildEmptyBox(t, tokens)
        else
          _buildListsGrid(t, locale, tokens),
      ],
    );
  }

  Widget _buildLoadingGrid() => const Padding(
    padding: EdgeInsets.all(Workspace.group),
    child: Center(child: CircularProgressIndicator()),
  );

  Widget _buildErrorBox(Translations t, TsundokuTheme tokens) => Semantics(
    liveRegion: true,
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Workspace.field,
      children: [
        Text(_error, style: TextStyle(color: tokens.dangerText)),
        TextButton(onPressed: _loadLists, child: Text(t.common.retry)),
      ],
    ),
  );

  Widget _buildEmptyBox(Translations t, TsundokuTheme tokens) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Workspace.section),
    child: Column(
      spacing: tokens.gap,
      children: [
        Text(
          t.views.listsEmptyTitle,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          t.views.listsEmptyHint,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: tokens.textMuted),
        ),
        FilledButton.icon(
          onPressed: () => openCreate(),
          icon: const Icon(LucideIcons.plus),
          label: Text(t.views.listCreateFirst),
        ),
      ],
    ),
  );

  Widget _ruleSummary(
    Translations t,
    TsundokuTheme tokens,
    String? raw, {
    required bool compact,
  }) {
    final query = _SmartQueryData.tryParse(raw);
    final labels = t.views;
    String category(String value) => switch (value) {
      'game' => labels.smartCategoryGame,
      'anime' => labels.smartCategoryAnime,
      'manga' => labels.smartCategoryManga,
      'movie' => labels.smartCategoryMovie,
      'tvshow' => labels.smartCategoryTvShow,
      'book' => labels.smartCategoryBook,
      _ => value,
    };
    final details = <String>[
      if (query != null) ...[
        ...query.categories.map(category),
        if (!compact)
          for (final code in query.statuses)
            if (MediaStatus.tryValue(code) case final status?)
              statusLabel(status, t),
        if (query.minScore case final score?) '\u2605$score+',
        if (query.maxEpisodes case final count?)
          labels.listMaxEpisodes(count: count),
        if (query.maxDurationMinutes case final minutes?)
          compact
              ? labels.listMaxDurationCompact(count: minutes)
              : labels.listMaxDuration(count: minutes),
        if (!compact && query.maxPages != null)
          labels.listMaxPages(count: query.maxPages!),
      ],
    ];
    return Wrap(
      spacing: Workspace.related,
      runSpacing: Workspace.tight,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Workspace.tight,
          children: [
            Icon(
              LucideIcons.zap,
              size: Workspace.iconSmall,
              color: tokens.accentSoft,
            ),
            Flexible(
              child: Text(
                labels.smartBadge,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
          ],
        ),
        for (final label in details)
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: tokens.textMuted),
          ),
      ],
    );
  }

  Widget _buildListsGrid(Translations t, Locale locale, TsundokuTheme tokens) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final minimum = 300 * scale.clamp(1.0, double.infinity);
        final crossAxisCount =
            ((constraints.maxWidth + tokens.padding) /
                    (minimum + tokens.padding))
                .floor()
                .clamp(1, 4)
                .toInt();
        Widget buildRow(List<CustomListSummary> row) {
          // Share the preview slot only when a neighbor needs real artwork.
          final hasArtwork = row.any(
            (list) => list.previewCovers.any((url) => url?.isNotEmpty ?? false),
          );
          return IntrinsicHeight(
            child: Row(
              spacing: tokens.padding,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final list in row)
                  Expanded(
                    child: _buildListCard(
                      list,
                      t,
                      locale,
                      tokens,
                      hasArtwork: hasArtwork,
                    ),
                  ),
                for (var c = row.length; c < crossAxisCount; c++)
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          spacing: tokens.padding,
          children: [
            for (final row in _lists.slices(crossAxisCount)) buildRow(row),
          ],
        );
      },
    );
  }

  Widget _buildListCard(
    CustomListSummary list,
    Translations t,
    Locale locale,
    TsundokuTheme tokens, {
    required bool hasArtwork,
  }) {
    final listColor = customListColor(list.color);
    final type = Theme.of(context).textTheme;
    return Card(
      key: ValueKey(list.id),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(Workspace.panelRadius),
            onTap: () => openList(list),
            child: Padding(
              padding: EdgeInsets.all(tokens.padding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: tokens.gap,
                children: [
                  _buildCardCovers(list, listColor, hasArtwork: hasArtwork),
                  Text(list.name, style: type.titleMedium),
                  if (list.description?.isNotEmpty ?? false)
                    Text(
                      list.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: type.bodyMedium?.copyWith(color: tokens.textMuted),
                    ),
                  if (list.isSmart)
                    _ruleSummary(t, tokens, list.smartQueryJson, compact: true),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.padding,
              vertical: Workspace.tight,
            ),
            child: Row(
              spacing: Workspace.related,
              children: [
                Expanded(
                  child: Text(
                    t.views.listMetaUpdated(
                      titles: t.views.listTitles(count: list.itemsCount),
                      date: _formatUpdatedDate(list.updatedAt, locale),
                    ),
                    style: type.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.pencil),
                  tooltip: t.views.listEdit,
                  onPressed: () => openCreate(list),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.trash2),
                  tooltip: t.views.listDelete,
                  onPressed: () => removeList(list),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardCovers(
    CustomListSummary list,
    Color listColor, {
    required bool hasArtwork,
  }) {
    final covers = list.previewCovers
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    // Bound artwork to a 2:3 slot. Each cover uses one image instance, even
    // when the list has only one cover. Never overflow a narrow card.
    return SizedBox(
      height: hasArtwork ? 144 : null,
      child: Center(
        child: covers.isEmpty
            ? CircleAvatar(
                radius: Workspace.group,
                backgroundColor: listColor,
                foregroundColor: customListForeground(listColor),
                child: Icon(_listIcon(list.icon)),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Workspace.tight,
                children: [
                  for (final cover in covers)
                    Flexible(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(Workspace.radius),
                        child: AspectRatio(
                          aspectRatio: 2 / 3,
                          child: !_brokenCovers.contains(cover)
                              ? TsundokuImage(
                                  src: fullSizeCoverUrl(cover),
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) {
                                    _markBroken(cover);
                                    return const MediaCoverPlaceholder();
                                  },
                                  placeholder: const MediaCoverPlaceholder(),
                                )
                              : const MediaCoverPlaceholder(),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
