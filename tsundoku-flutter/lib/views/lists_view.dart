import 'dart:async';
import 'dart:convert';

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

  Color? _parseColor(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    final cleaned = hex.replaceFirst('#', '');
    if (cleaned.length != 6) return null;
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return null;
    return Color(0xFF000000 | value);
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
            child: _buildSelectedView(_selected!, t, locale, tokens),
          )
        : KeyedSubtree(
            key: const ValueKey('lists-overview'),
            child: widget.scrollController == null
                ? _buildListsView(t, locale, tokens)
                : SingleChildScrollView(
                    controller: widget.scrollController,
                    padding: const EdgeInsets.all(24),
                    child: _buildListsView(t, locale, tokens),
                  ),
          );

    if (widget.scrollController != null) return child;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: child,
    );
  }

  // ── Selected List View ───────────────────────────────────────────────────
  Widget _buildSelectedView(
    CustomListDetail selected,
    Translations t,
    Locale locale,
    TsundokuTheme tokens,
  ) {
    final listColor = _parseColor(selected.color) ?? tokens.accent;
    final selectedIcon = _listIcon(selected.icon);
    final summary = _lists.where((l) => l.id == selected.id).firstOrNull;
    final smartQuery = _SmartQueryData.tryParse(selected.smartQueryJson);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top row: Back button & Info
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.start,
          spacing: 16,
          runSpacing: 16,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TsundokuButton(
                  variant: ButtonVariant.ghost,
                  size: ButtonSize.sm,
                  onPressed: closeList,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [const Text('← '), Text(t.views.listBack)],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: listColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(selectedIcon, size: 23, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected.name,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          t.views.listTitles(count: selected.items.length),
                          style: TextStyle(
                            fontSize: 14,
                            color: tokens.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (selected.description != null &&
                    selected.description!.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Text(
                      selected.description!,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ),

            // Edit & Delete actions
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TsundokuButton(
                    variant: ButtonVariant.secondary,
                    size: ButtonSize.lg,
                    onPressed: () => openCreate(summary),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.pencil, size: 15),
                        const SizedBox(width: 8),
                        Text(t.views.listEdit),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TsundokuButton(
                    variant: ButtonVariant.danger,
                    size: ButtonSize.lg,
                    onPressed: summary != null
                        ? () => removeList(summary)
                        : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.trash2, size: 15),
                        const SizedBox(width: 8),
                        Text(t.views.listDelete),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // Smart List rules banner
        if (selected.isSmart && smartQuery != null) ...[
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFA78BFA).withAlpha(13),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFA78BFA).withAlpha(51)),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.zap,
                          size: 12,
                          color: Color(0xFFC4B5FD),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          t.views.smartBadge,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFC4B5FD),
                          ),
                        ),
                      ],
                    ),
                    if (smartQuery.categories.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFA78BFA).withAlpha(38),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          smartQuery.categories.join(' · '),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFDDD6FE),
                          ),
                        ),
                      ),
                    if (smartQuery.statuses.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFA78BFA).withAlpha(38),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          smartQuery.statuses
                              .map(
                                (s) => statusLabel(
                                  MediaStatus.tryValue(s) ??
                                      MediaStatus.planned,
                                  t,
                                ),
                              )
                              .join(' · '),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFDDD6FE),
                          ),
                        ),
                      ),
                    if (smartQuery.maxEpisodes != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFA78BFA).withAlpha(38),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          t.views.listMaxEpisodes(
                            count: smartQuery.maxEpisodes!,
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFDDD6FE),
                          ),
                        ),
                      ),
                    if (smartQuery.maxDurationMinutes != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFA78BFA).withAlpha(38),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          t.views.listMaxDuration(
                            count: smartQuery.maxDurationMinutes!,
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFDDD6FE),
                          ),
                        ),
                      ),
                    if (smartQuery.maxPages != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFA78BFA).withAlpha(38),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          t.views.listMaxPages(count: smartQuery.maxPages!),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFDDD6FE),
                          ),
                        ),
                      ),
                    if (smartQuery.minScore != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFA78BFA).withAlpha(38),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '★${smartQuery.minScore}+',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFDDD6FE),
                          ),
                        ),
                      ),
                  ],
                ),
                InkWell(
                  onTap: () => openCreate(summary),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFA78BFA).withAlpha(26),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFA78BFA).withAlpha(76),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.pencil,
                          size: 12,
                          color: Color(0xFFE9D5FF),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          t.views.smartEditRules,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFFE9D5FF),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 24),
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
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          sliver: SliverToBoxAdapter(child: header),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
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
          spacing: 8,
          runSpacing: 8,
          children: [
            TsundokuButton(
              variant: ButtonVariant.secondary,
              size: ButtonSize.lg,
              onPressed: openImport,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.layers, size: 16),
                  const SizedBox(width: 8),
                  Text(t.importModal.start),
                ],
              ),
            ),
            if (_lists.isNotEmpty)
              TsundokuButton(
                variant: ButtonVariant.primary,
                size: ButtonSize.lg,
                onPressed: () => openCreate(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.plus, size: 16),
                    const SizedBox(width: 8),
                    Text(t.views.listCreate),
                  ],
                ),
              ),
          ],
        ),

        const SizedBox(height: 24),

        // Main content
        if (_loading)
          _buildLoadingGrid(tokens)
        else if (_error.isNotEmpty)
          _buildErrorBox(t, tokens)
        else if (_lists.isEmpty)
          _buildEmptyBox(t, tokens)
        else
          _buildListsGrid(t, locale, tokens),
      ],
    );
  }

  Widget _buildLoadingGrid(TsundokuTheme tokens) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth >= 1280
            ? 4
            : constraints.maxWidth >= 1024
            ? 3
            : constraints.maxWidth >= 640
            ? 2
            : 1;

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 4,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: 1.1,
          ),
          itemBuilder: (context, index) {
            return Container(
              height: 224,
              decoration: BoxDecoration(
                color: tokens.bgCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withAlpha(15)),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildErrorBox(Translations t, TsundokuTheme tokens) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFFB7185).withAlpha(13),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFB7185).withAlpha(51)),
      ),
      child: Center(
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(
              _error,
              style: const TextStyle(fontSize: 14, color: Color(0xFFFECDD3)),
            ),
            TextButton(
              onPressed: _loadLists,
              child: Text(
                t.common.retry,
                style: const TextStyle(
                  decoration: TextDecoration.underline,
                  color: Color(0xFFFECDD3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyBox(Translations t, TsundokuTheme tokens) {
    return Container(
      constraints: const BoxConstraints(minHeight: 288),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: tokens.bgCard,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                LucideIcons.sparkles,
                size: 22,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t.views.listsEmptyTitle,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Text(
                t.views.listsEmptyHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: tokens.textMuted,
                ),
              ),
            ),
            const SizedBox(height: 20),
            IntrinsicWidth(
              child: TsundokuButton(
                variant: ButtonVariant.primary,
                size: ButtonSize.lg,
                onPressed: () => openCreate(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.plus, size: 16),
                    const SizedBox(width: 8),
                    Text(t.views.listCreateFirst),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListsGrid(Translations t, Locale locale, TsundokuTheme tokens) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth >= 1280
            ? 4
            : constraints.maxWidth >= 1024
            ? 3
            : constraints.maxWidth >= 640
            ? 2
            : 1;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _lists.length; i += crossAxisCount) ...[
              if (i > 0) const SizedBox(height: 16),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < crossAxisCount; c++) ...[
                      if (c > 0) const SizedBox(width: 16),
                      if (i + c < _lists.length)
                        Expanded(
                          child: _buildListCard(
                            _lists[i + c],
                            t,
                            locale,
                            tokens,
                          ),
                        )
                      else
                        const Expanded(child: SizedBox.shrink()),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildListCard(
    CustomListSummary list,
    Translations t,
    Locale locale,
    TsundokuTheme tokens,
  ) {
    final listColor = _parseColor(list.color) ?? tokens.accent;
    final icon = _listIcon(list.icon);
    final smartQuery = _SmartQueryData.tryParse(list.smartQueryJson);
    bool isHovered = false;

    return StatefulBuilder(
      builder: (context, setCardState) {
        return MouseRegion(
          onEnter: (_) => setCardState(() => isHovered = true),
          onExit: (_) => setCardState(() => isHovered = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: tokens.bgCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isHovered
                    ? TsundokuTheme.of(context).borderHover
                    : Colors.white.withAlpha(18),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Clickable top area (Covers + details)
                InkWell(
                  onTap: () => openList(list),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Cover area (height 176)
                      SizedBox(
                        height: 176,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _buildCardCovers(list, listColor, icon, tokens),
                            // Gradient shadow at bottom of cover
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: 64,
                              child: Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Color(0xB3000000),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            // Smart badge
                            if (list.isSmart)
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xCC1E1B4B),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: const Color(0xFFA78BFA)
                                          .withAlpha(76),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.zap,
                                        size: 11,
                                        color: Color(0xFFDDD6FE),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        t.views.smartBadge,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFFDDD6FE),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),

                      // Info area (Name, description, chips)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              list.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: tokens.textPrimary,
                              ),
                            ),
                            if (list.description != null &&
                                list.description!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                list.description!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ],
                            if (list.isSmart && smartQuery != null) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  if (smartQuery.categories.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFA78BFA)
                                            .withAlpha(26),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        smartQuery.categories.join(', '),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w500,
                                          color: Color(0xFFC4B5FD),
                                        ),
                                      ),
                                    ),
                                  if (smartQuery.minScore != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFBBF24)
                                            .withAlpha(26),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '★${smartQuery.minScore}+',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w500,
                                          color: Color(0xFFFCD34D),
                                        ),
                                      ),
                                    ),
                                  if (smartQuery.maxEpisodes != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withAlpha(26),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        t.views.listMaxEpisodes(
                                          count: smartQuery.maxEpisodes!,
                                        ),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w500,
                                          color: tokens.textMuted,
                                        ),
                                      ),
                                    ),
                                  if (smartQuery.maxDurationMinutes != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withAlpha(26),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        t.views.listMaxDurationCompact(
                                          count: smartQuery.maxDurationMinutes!,
                                        ),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w500,
                                          color: tokens.textMuted,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Bottom card footer with metadata and actions
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          t.views.listMetaUpdated(
                            titles: t.views.listTitles(count: list.itemsCount),
                            date: _formatUpdatedDate(list.updatedAt, locale),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        curve: Curves.easeOutCubic,
                        opacity: isHovered ? 1.0 : 0.0,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(LucideIcons.pencil, size: 15),
                              tooltip: t.views.listEdit,
                              onPressed: () => openCreate(list),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(LucideIcons.trash2, size: 15),
                              tooltip: t.views.listDelete,
                              onPressed: () => removeList(list),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCardCovers(
    CustomListSummary list,
    Color listColor,
    IconData icon,
    TsundokuTheme tokens,
  ) {
    final covers = list.previewCovers.whereType<String>().toList();

    if (covers.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [listColor.withAlpha(69), Colors.transparent],
          ),
        ),
        child: Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: listColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withAlpha(26)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(76),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, size: 27, color: Colors.white),
          ),
        ),
      );
    }

    if (covers.length == 1) {
      final cover = covers[0];
      return Stack(
        fit: StackFit.expand,
        children: [
          if (!_brokenCovers.contains(cover)) ...[
            Opacity(
              opacity: 0.25,
              child: TsundokuImage(
                src: fullSizeCoverUrl(cover),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  _markBroken(cover);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ],
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 144,
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: !_brokenCovers.contains(cover)
                      ? TsundokuImage(
                          src: fullSizeCoverUrl(cover),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const MediaCoverPlaceholder(),
                          placeholder: const MediaCoverPlaceholder(),
                        )
                      : const MediaCoverPlaceholder(),
                ),
              ),
            ),
          ),
        ],
      );
    }

    // 2 or more covers: overlapping row
    return Center(
      child: SizedBox(
        height: 144,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(covers.length, (i) {
            final cover = covers[i];
            return Transform.translate(
              offset: Offset(i * -20.0, 0),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(128),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: !_brokenCovers.contains(cover)
                        ? TsundokuImage(
                            src: fullSizeCoverUrl(cover),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                const MediaCoverPlaceholder(),
                            placeholder: const MediaCoverPlaceholder(),
                          )
                        : const MediaCoverPlaceholder(),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
