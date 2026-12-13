/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "search").
///
/// Configure category order, promoted navigation categories, and source priority.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/navigation_categories.dart';
import '../../../shared/api/offline_mode.dart';
import '../../../shared/api/server_session.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/dtos.dart';
import '../../../shared/types/enums.dart';
import '../../../shared/ui/badge.dart';
import '../../../shared/ui/popover_menu.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/utils/ui_settings.dart';
import '../settings_layout.dart';
import 'search_aliases_section.dart';

enum SearchTabSection { all, order, sidebar }

class SearchTab extends ConsumerStatefulWidget {
  const SearchTab({
    super.key,
    this.embedded = false,
    this.section = SearchTabSection.all,
  });

  final bool embedded;
  final SearchTabSection section;

  @override
  ConsumerState<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends ConsumerState<SearchTab> {
  // Category Order State
  List<String> _categoryOrder = _defaultCategories;
  bool _orderLoading = true;
  String? _orderError;
  bool _orderSaving = false;
  bool _orderSuccess = false;

  // Promoted Categories State
  bool _showPromotedForm = false;
  bool _promotedLoading = true;
  String? _promotedError;
  final TextEditingController _promotedLabelController =
      TextEditingController();
  final TextEditingController _promotedValueController =
      TextEditingController();
  String _newPromotedIcon = 'bookmark';
  String _newPromotedParent = 'Book';
  String _newPromotedKind = 'format'; // 'format' | 'genre' | 'tag'

  // Source Priority State
  Map<String, List<String>> _sourcePriority = {};
  bool _priorityLoading = true;
  bool _prioritySaving = false;
  String? _priorityError;

  // Sources cache for labels, disabled badges and offline DB availability
  Map<String, SourceInfo> _sources = {};
  bool _offlineAvailable = false;

  static const List<String> _defaultCategories = [
    'anime',
    'manga',
    'movie',
    'tvshow',
    'game',
    'book',
  ];

  static const Map<String, List<String>> _defaultPriority = {
    'anime': ['shikimori', 'anilist', 'kitsu'],
    'manga': ['sociallib', 'anilist', 'shikimori'],
    'movie': ['tmdb', 'kinopoisk'],
    'tvshow': ['tmdb', 'kinopoisk'],
    'game': ['rawg'],
    'book': [
      'sociallib',
      'shikimori',
      'anilist',
      'kitsu',
      'openlibrary',
      'livelib',
    ],
  };

  @override
  void initState() {
    super.initState();
    if (widget.section != SearchTabSection.order) {
      _promotedLoading = !ref
          .read(navigationCategoriesProvider.notifier)
          .isLoaded;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadAll();
    });
  }

  @override
  void dispose() {
    _promotedLabelController.dispose();
    _promotedValueController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait([
      if (widget.section != SearchTabSection.order) _loadPromotedCategories(),
      if (widget.section != SearchTabSection.sidebar) ...[
        _loadOrder(),
        _loadPriority(),
        _loadSources(),
      ],
    ]);
  }

  void _toast({
    required String title,
    required String description,
    ToastType type = ToastType.info,
  }) {
    if (!mounted) return;
    ref
        .read(toastStoreProvider.notifier)
        .show(ToastOptions(title: title, description: description, type: type));
  }

  // ── Category Order ──────────────────────────────────────────────────────────

  Future<void> _loadOrder() async {
    setState(() {
      _orderLoading = true;
      _orderError = null;
    });
    try {
      final res = await ref.read(apiClientProvider).getCategoryOrder();
      if (mounted) {
        setState(() {
          _categoryOrder = res.isNotEmpty ? res : [..._defaultCategories];
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _orderError = errorMessage(e, ref.read(i18nProvider)));
      }
    } finally {
      if (mounted) {
        setState(() => _orderLoading = false);
      }
    }
  }

  Future<void> _saveCategoryOrder(List<String> nextList, Translations t) async {
    final previous = _categoryOrder;
    setState(() {
      _categoryOrder = nextList;
      _orderSaving = true;
      _orderSuccess = false;
    });

    try {
      final saved = await ref
          .read(apiClientProvider)
          .saveCategoryOrder(nextList);
      if (mounted) {
        setState(() {
          _categoryOrder = saved;
          _orderSuccess = true;
        });
      }
      _toast(
        title: t.settingsModal.search.saved,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      if (mounted) setState(() => _categoryOrder = previous);
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _orderSaving = false);
      }
    }
  }

  Future<void> _moveCategory(
    int index,
    String direction,
    Translations t,
  ) async {
    if (_orderSaving) return;
    final nextList = [..._categoryOrder];
    final targetIndex = direction == 'up' ? index - 1 : index + 1;
    if (targetIndex < 0 || targetIndex >= nextList.length) return;

    final temp = nextList[index];
    nextList[index] = nextList[targetIndex];
    nextList[targetIndex] = temp;

    await _saveCategoryOrder(nextList, t);
  }

  Future<void> _reorderCategory(
    int oldIndex,
    int newIndex,
    Translations t,
  ) async {
    if (_orderSaving) return;
    final nextList = [..._categoryOrder];
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= nextList.length ||
        newIndex >= nextList.length) {
      return;
    }
    final moved = nextList.removeAt(oldIndex);
    nextList.insert(newIndex, moved);
    await _saveCategoryOrder(nextList, t);
  }

  // ── Promoted Categories ─────────────────────────────────────────────────────

  Future<void> _loadPromotedCategories() async {
    final controller = ref.read(navigationCategoriesProvider.notifier);
    if (controller.isLoaded) {
      setState(() {
        _promotedLoading = false;
        _promotedError = null;
      });
      return;
    }
    setState(() {
      _promotedLoading = true;
      _promotedError = null;
    });
    try {
      await controller.loadNavigationCategories();
    } catch (e) {
      if (mounted) {
        setState(
          () => _promotedError = errorMessage(e, ref.read(i18nProvider)),
        );
      }
    } finally {
      if (mounted) setState(() => _promotedLoading = false);
    }
  }

  Future<void> _handleAddPromotedPreset(
    PromotedSubcategory preset,
    Translations t,
  ) async {
    final current = ref.read(navigationCategoriesProvider);
    if (current.any((entry) => entry.id == preset.id)) return;
    await _savePromotedCategories([...current, preset], t);
  }

  Future<void> _handleAddCustomPromoted(Translations t) async {
    final label = _promotedLabelController.text.trim();
    final value = _promotedValueController.text.trim();
    if (label.isEmpty || value.isEmpty) return;

    final current = ref.read(navigationCategoriesProvider);
    final ascii = label
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final hash = label.runes.fold<int>(
      0,
      (hash, rune) => (hash * 31 + rune).toUnsigned(32),
    );
    final base = ascii.length >= 2
        ? ascii
              .substring(0, ascii.length.clamp(0, 40))
              .replaceFirst(RegExp(r'-+$'), '')
        : 'cat-${hash.toRadixString(36)}';
    final taken = {
      ...AppViews.builtin,
      'anime',
      ...current.map((entry) => entry.id),
    };
    var id = base;
    for (var suffix = 2; taken.contains(id); suffix++) {
      final ending = '-$suffix';
      final prefix = base.substring(
        0,
        base.length.clamp(0, 40 - ending.length),
      );
      id = '${prefix.replaceFirst(RegExp(r'-+$'), '')}$ending';
    }
    final newSub = PromotedSubcategory(
      id: id,
      label: label,
      icon: _newPromotedIcon,
      parentType: _newPromotedParent,
      matchKind: _newPromotedKind,
      matchValue: value,
    );

    final saved = await _savePromotedCategories([...current, newSub], t);
    if (saved &&
        mounted &&
        label == _promotedLabelController.text.trim() &&
        value == _promotedValueController.text.trim() &&
        newSub.icon == _newPromotedIcon &&
        newSub.parentType == _newPromotedParent &&
        newSub.matchKind == _newPromotedKind) {
      setState(() {
        _showPromotedForm = false;
        _promotedLabelController.clear();
        _promotedValueController.clear();
      });
    }
  }

  Future<void> _handleRemovePromoted(String id, Translations t) async {
    final current = ref.read(navigationCategoriesProvider);
    final next = current.where((c) => c.id != id).toList();
    if (next.length == current.length) return;
    await _savePromotedCategories(next, t, deleting: true);
  }

  Future<bool> _savePromotedCategories(
    List<PromotedSubcategory> next,
    Translations t, {
    bool deleting = false,
  }) async {
    if (_promotedLoading ||
        _promotedError != null ||
        ref.read(navigationCategoriesSavingProvider)) {
      return false;
    }
    final api = ref.read(apiClientProvider);
    try {
      await ref
          .read(navigationCategoriesProvider.notifier)
          .saveNavigationCategories(next);
      if (!mounted || !identical(ref.read(apiClientProvider), api)) {
        return false;
      }
      _toast(
        title: deleting ? t.toast.descDeleted : t.settingsModal.search.saved,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
      return true;
    } catch (e) {
      if (!mounted || !identical(ref.read(apiClientProvider), api)) {
        return false;
      }
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
      return false;
    }
  }

  // ── Source Priority ─────────────────────────────────────────────────────────

  Future<void> _loadPriority() async {
    final epoch = ref.read(serverSessionEpochProvider);
    setState(() {
      _priorityLoading = true;
      _priorityError = null;
    });
    try {
      final res = await ref.read(apiClientProvider).getSourcePriority();
      if (mounted && epoch == ref.read(serverSessionEpochProvider)) {
        setState(() {
          _sourcePriority = res.isNotEmpty ? res : _defaultPriority;
        });
        if (_sourcePriority.values.any(
          (providers) => providers.any(_isOfflineSource),
        )) {
          await _loadOfflineAvailability();
        }
      }
    } catch (e) {
      if (mounted && epoch == ref.read(serverSessionEpochProvider)) {
        setState(
          () => _priorityError = errorMessage(e, ref.read(i18nProvider)),
        );
      }
    } finally {
      if (mounted && epoch == ref.read(serverSessionEpochProvider)) {
        setState(() => _priorityLoading = false);
      }
    }
  }

  Future<void> _loadSources() async {
    try {
      final res = await ref.read(apiClientProvider).getSources();
      if (mounted) {
        setState(
          () => _sources = {for (final source in res) source.id: source},
        );
      }
    } catch (_) {}
  }

  Future<void> _loadOfflineAvailability() async {
    if (_hasOfflineDatabases) return;
    final api = ref.read(apiClientProvider);
    final bool available;
    try {
      available = (await api.getOfflineMode()).hasDatabases;
    } catch (_) {
      if (!mounted) return;
      try {
        final summary = await api.getOfflineDatabases();
        if (mounted) {
          setState(() => _offlineAvailable = summary.databases.isNotEmpty);
        }
      } catch (_) {}
      return;
    }
    if (mounted) setState(() => _offlineAvailable = available);
  }

  static bool _isOfflineSource(String id) =>
      id == 'offline' || id.startsWith('offline:');

  bool get _hasOfflineDatabases =>
      _offlineAvailable ||
      ref.read(offlineModeProvider).hasDatabases ||
      _sources.values.any(
        (source) => _isOfflineSource(source.id) && source.isConfigured,
      );

  List<String> _visibleProviders(List<String> providers) => _hasOfflineDatabases
      ? providers
      : providers.where((id) => !_isOfflineSource(id)).toList();

  Future<void> _saveSourcePriority(
    String mediaType,
    List<String> nextProviders,
    Translations t,
  ) async {
    final epoch = ref.read(serverSessionEpochProvider);
    bool current() => mounted && epoch == ref.read(serverSessionEpochProvider);
    final previous = _sourcePriority;
    final next = {...previous, mediaType: nextProviders};

    setState(() {
      _sourcePriority = next;
      _prioritySaving = true;
    });

    try {
      final saved = await ref
          .read(uiSettingsProvider.notifier)
          .saveSourcePriority(mediaType, nextProviders);
      if (!current()) return;
      if (saved == null) {
        setState(() => _sourcePriority = previous);
        _toast(
          title: t.toast.actionFailed,
          description: t.toast.descRetry,
          type: ToastType.error,
        );
        return;
      }
      setState(() => _sourcePriority = {...previous, mediaType: saved});
      _toast(
        title: t.settingsModal.search.saved,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      if (!current()) return;
      setState(() => _sourcePriority = previous);
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (current()) {
        setState(() => _prioritySaving = false);
      }
    }
  }

  Future<void> _moveSourcePriority(
    String mediaType,
    int index,
    String direction,
    Translations t,
  ) async {
    if (_prioritySaving) return;
    final rawList = _sourcePriority[mediaType] ?? const <String>[];
    final currentList = [..._visibleProviders(rawList)];
    final targetIndex = direction == 'up' ? index - 1 : index + 1;
    if (targetIndex < 0 || targetIndex >= currentList.length) return;

    final temp = currentList[index];
    currentList[index] = currentList[targetIndex];
    currentList[targetIndex] = temp;

    await _saveSourcePriority(
      mediaType,
      _restoreHiddenProviders(rawList, currentList),
      t,
    );
  }

  Future<void> _reorderSourcePriority(
    String mediaType,
    int oldIndex,
    int newIndex,
    Translations t,
  ) async {
    if (_prioritySaving) return;
    final rawList = _sourcePriority[mediaType] ?? const <String>[];
    final currentList = [..._visibleProviders(rawList)];
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= currentList.length ||
        newIndex >= currentList.length) {
      return;
    }
    final moved = currentList.removeAt(oldIndex);
    currentList.insert(newIndex, moved);
    await _saveSourcePriority(
      mediaType,
      _restoreHiddenProviders(rawList, currentList),
      t,
    );
  }

  List<String> _restoreHiddenProviders(
    List<String> previous,
    List<String> visible,
  ) {
    if (previous.length == visible.length) return visible;
    var index = 0;
    return [
      for (final id in previous) _isOfflineSource(id) ? id : visible[index++],
    ];
  }

  Widget _dragProxyDecorator(
    Widget child,
    int index,
    Animation<double> animation,
  ) {
    return Material(
      color: Colors.transparent,
      elevation: 6,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(10),
      child: child,
    );
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  String _categoryLabel(String key, Translations t) {
    return switch (key.toLowerCase()) {
      'anime' => t.navigation.anime,
      'manga' => t.types.manga,
      'movie' => t.types.movie,
      'tvshow' => t.types.tvshow,
      'game' => t.types.game,
      'book' => t.types.book,
      _ => key,
    };
  }

  String _getSourceName(String provId, Translations t) {
    final match = _sources[provId];
    if (match != null) return match.name;
    return switch (provId) {
      'shikimori' => 'Shikimori',
      'anilist' => 'AniList',
      'mal' => 'MyAnimeList',
      'mangalib' => 'MangaLib',
      'tmdb' => 'TMDB',
      'kinopoisk' => t.settingsModal.search.kinopoisk,
      'rawg' => 'RAWG',
      'googlebooks' => 'Google Books',
      'openlibrary' => 'Open Library',
      'sociallib' => 'SocialLib',
      'simkl' => 'Simkl',
      'offline' => t.settingsModal.search.offlineDatabase,
      _ => provId,
    };
  }

  bool _isSourceDisabled(String provId) {
    return _sources[provId]?.isEnabled == false;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    if (widget.section != SearchTabSection.sidebar) {
      ref.watch(offlineModeProvider.select((state) => state.hasDatabases));
    }

    return SettingsTabLayout(
      embedded: widget.embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.section != SearchTabSection.sidebar) ...[
            const SearchAliasesSection(),
            const SizedBox(height: 24),
            _buildCategoryOrderSection(t, theme),
            const Divider(height: 32),
            _buildSourcePrioritySection(t, theme),
          ],
          if (widget.section == SearchTabSection.all)
            const SizedBox(height: 28),
          if (widget.section != SearchTabSection.order)
            _buildPromotedCategoriesSection(
              t,
              theme,
              ref.watch(navigationCategoriesPreviewProvider),
              ref.watch(navigationCategoriesSavingProvider),
            ),
        ],
      ),
    );
  }

  // ── Sections ────────────────────────────────────────────────────────────────

  Widget _buildLoadError(String message, Translations t, VoidCallback retry) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: const TextStyle(color: Color(0xFFFDA4AF), fontSize: 12),
        ),
        TextButton(onPressed: retry, child: Text(t.common.retry)),
      ],
    );
  }

  Widget _buildCategoryOrderSection(Translations t, TsundokuTheme theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.settingsModal.search.orderTitle,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          t.settingsModal.search.orderHint,
          style: TextStyle(fontSize: 12, color: theme.textMuted),
        ),
        const SizedBox(height: 12),
        if (_orderLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_orderError case final error?)
          _buildLoadError(error, t, _loadOrder)
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            proxyDecorator: _dragProxyDecorator,
            itemCount: _categoryOrder.length,
            onReorderItem: (oldIndex, newIndex) =>
                _reorderCategory(oldIndex, newIndex, t),
            itemBuilder: (context, index) {
              final cat = _categoryOrder[index];
              return Padding(
                key: ValueKey('cat-$cat'),
                padding: EdgeInsets.only(
                  bottom: index == _categoryOrder.length - 1
                      ? 0
                      : SettingsListRow.spacing,
                ),
                child: SettingsListRow(
                  child: Row(
                    children: [
                      Expanded(
                        child: ReorderableDragStartListener(
                          index: index,
                          enabled: !_orderSaving,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: Row(
                              children: [
                                Icon(
                                  LucideIcons.gripVertical,
                                  size: 16,
                                  color: theme.textMuted.withAlpha(140),
                                ),
                                const SizedBox(width: 10),
                                // Position number
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: const Color(0x0DFFFFFF),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF94A3B8),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                // Category title
                                Expanded(
                                  child: Text(
                                    _categoryLabel(cat, t),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Up/Down action buttons
                      IconButton(
                        icon: const Icon(LucideIcons.chevronUp, size: 16),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        color: index == 0 || _orderSaving
                            ? theme.textMuted.withAlpha(60)
                            : theme.textMuted,
                        onPressed: index == 0 || _orderSaving
                            ? null
                            : () => _moveCategory(index, 'up', t),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.chevronDown, size: 16),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        color:
                            index == _categoryOrder.length - 1 || _orderSaving
                            ? theme.textMuted.withAlpha(60)
                            : theme.textMuted,
                        onPressed:
                            index == _categoryOrder.length - 1 || _orderSaving
                            ? null
                            : () => _moveCategory(index, 'down', t),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        if (_orderSuccess)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              t.settingsModal.search.saved,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFF34D399),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPromotedCategoriesSection(
    Translations t,
    TsundokuTheme theme,
    List<PromotedSubcategory> promoted,
    bool saving,
  ) {
    final ready = !_promotedLoading && _promotedError == null;
    return Container(
      padding: widget.embedded
          ? EdgeInsets.zero
          : const EdgeInsets.only(top: 20),
      decoration: widget.embedded
          ? null
          : const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0x14FFFFFF))),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.settingsModal.search.navCategories.title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            t.settingsModal.search.navCategories.hint,
            style: TextStyle(fontSize: 12, color: theme.textMuted),
          ),
          const SizedBox(height: 12),

          if (_promotedLoading)
            const LinearProgressIndicator()
          else if (_promotedError case final error?)
            _buildLoadError(error, t, _loadPromotedCategories),
          // Quick Preset Buttons + Add Custom button
          if (ready)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ...promotedPresets(t).map((preset) {
                  final added = promoted.any(
                    (category) => category.id == preset.id,
                  );
                  if (added) return const SizedBox.shrink();
                  return OutlinedButton.icon(
                    onPressed: saving
                        ? null
                        : () => _handleAddPromotedPreset(preset, t),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0x1A0284C7),
                      side: const BorderSide(color: Color(0x4D0284C7)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(
                      LucideIcons.plus,
                      size: 13,
                      color: Color(0xFF38BDF8),
                    ),
                    label: Text(
                      preset.label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF38BDF8),
                      ),
                    ),
                  );
                }),
                OutlinedButton.icon(
                  onPressed: () =>
                      setState(() => _showPromotedForm = !_showPromotedForm),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0x05FFFFFF),
                    side: const BorderSide(color: Color(0x1AFFFFFF)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                  ),
                  icon: Icon(
                    _showPromotedForm ? LucideIcons.x : LucideIcons.plus,
                    size: 13,
                    color: theme.textMuted,
                  ),
                  label: Text(
                    t.settingsModal.search.navCategories.customOpen,
                    style: TextStyle(fontSize: 12, color: theme.textMuted),
                  ),
                ),
              ],
            ),

          // Custom Subcategory Form
          if (ready && _showPromotedForm) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0x0AFFFFFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x1AFFFFFF)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.settingsModal.search.navCategories.titleLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: theme.textMuted,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TsundokuTextField(
                              controller: _promotedLabelController,
                              placeholder: t
                                  .settingsModal
                                  .search
                                  .navCategories
                                  .titleLabelPlaceholder,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.settingsModal.search.navCategories.iconLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: theme.textMuted,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TsundokuSelect<String>(
                              id: 'promoted-icon',
                              width: double.infinity,
                              height: 36,
                              value: _newPromotedIcon,
                              options: promotedIcons.keys
                                  .map((k) => PopoverOption(value: k, label: k))
                                  .toList(),
                              onChange: (val) =>
                                  setState(() => _newPromotedIcon = val),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.settingsModal.search.navCategories.parentLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: theme.textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            TsundokuSelect<String>(
                              id: 'promoted-parent',
                              width: double.infinity,
                              height: 36,
                              value: _newPromotedParent,
                              options: [
                                PopoverOption(
                                  value: 'Book',
                                  label: t.types.book,
                                ),
                                PopoverOption(
                                  value: 'Manga',
                                  label: t.types.manga,
                                ),
                                PopoverOption(
                                  value: 'Game',
                                  label: t.types.game,
                                ),
                                PopoverOption(
                                  value: 'TvShow',
                                  label: t.types.tvshow,
                                ),
                                PopoverOption(
                                  value: 'Movie',
                                  label: t.types.movie,
                                ),
                              ],
                              onChange: (val) => setState(() {
                                _newPromotedParent = val;
                                if (val != 'Book' &&
                                    val != 'Manga' &&
                                    _newPromotedKind == 'format') {
                                  _newPromotedKind = 'genre';
                                }
                              }),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.settingsModal.search.navCategories.kindLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: theme.textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            TsundokuSelect<String>(
                              id: 'promoted-kind',
                              width: double.infinity,
                              height: 36,
                              value: _newPromotedKind,
                              options: [
                                if (_newPromotedParent == 'Book' ||
                                    _newPromotedParent == 'Manga')
                                  PopoverOption(
                                    value: 'format',
                                    label: t
                                        .settingsModal
                                        .search
                                        .navCategories
                                        .kindFormat,
                                  ),
                                PopoverOption(
                                  value: 'genre',
                                  label: t
                                      .settingsModal
                                      .search
                                      .navCategories
                                      .kindGenre,
                                ),
                                PopoverOption(
                                  value: 'tag',
                                  label: t
                                      .settingsModal
                                      .search
                                      .navCategories
                                      .kindTag,
                                ),
                              ],
                              onChange: (val) =>
                                  setState(() => _newPromotedKind = val),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    t.settingsModal.search.navCategories.valueLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TsundokuTextField(
                    controller: _promotedValueController,
                    placeholder:
                        t.settingsModal.search.navCategories.valuePlaceholder,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        onPressed: saving
                            ? null
                            : () => _handleAddCustomPromoted(t),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.accent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        ),
                        icon: const Icon(LucideIcons.plus, size: 13),
                        label: Text(
                          t.settingsModal.search.navCategories.addBtn,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () =>
                            setState(() => _showPromotedForm = false),
                        child: Text(
                          t.settingsModal.search.navCategories.cancel,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // Active Promoted Categories List
          if (ready) const SizedBox(height: 12),
          if (ready && promoted.isEmpty)
            Text(
              t.settingsModal.search.navCategories.emptyText,
              style: TextStyle(fontSize: 12, color: theme.textMuted),
            )
          else if (ready)
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: promoted.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final sub = promoted[index];
                final iconData = promotedIcon(sub.icon);
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x05FFFFFF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x1AFFFFFF)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: const Color(0x260284C7),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0x4D0284C7)),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          iconData,
                          size: 14,
                          color: const Color(0xFF38BDF8),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              sub.label,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x0DFFFFFF),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                _categoryLabel(promotedParentType(sub), t),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: theme.textMuted,
                                ),
                              ),
                            ),
                            TsundokuBadge(
                              tone: BadgeTone.info,
                              size: BadgeSize.xs,
                              child: Text(
                                '${sub.matchKind}: ${sub.matchValue}',
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.trash2, size: 15),
                        color: const Color(0xFFFB7185),
                        onPressed: saving
                            ? null
                            : () => _handleRemovePromoted(sub.id, t),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildSourcePrioritySection(Translations t, TsundokuTheme theme) {
    final priorityEntries = _sourcePriority.entries
        .map((e) => MapEntry(e.key, _visibleProviders(e.value)))
        .where((e) => e.value.length > 1)
        .toList();
    final isTwoColumns = MediaQuery.sizeOf(context).width >= 1024;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.settingsModal.search.sourcePriorityTitle,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          t.settingsModal.search.sourcePriorityHint,
          style: TextStyle(fontSize: 12, color: theme.textMuted),
        ),
        const SizedBox(height: 16),
        if (_priorityLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_priorityError case final error?)
          _buildLoadError(error, t, _loadPriority)
        else if (isTwoColumns) ...[
          for (int i = 0; i < priorityEntries.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _buildSourcePriorityCategoryBlock(
                    priorityEntries[i].key,
                    priorityEntries[i].value,
                    t,
                    theme,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: i + 1 < priorityEntries.length
                      ? _buildSourcePriorityCategoryBlock(
                          priorityEntries[i + 1].key,
                          priorityEntries[i + 1].value,
                          t,
                          theme,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ] else ...[
          for (int i = 0; i < priorityEntries.length; i++) ...[
            if (i > 0) const SizedBox(height: 20),
            _buildSourcePriorityCategoryBlock(
              priorityEntries[i].key,
              priorityEntries[i].value,
              t,
              theme,
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildSourcePriorityCategoryBlock(
    String mediaType,
    List<String> providers,
    Translations t,
    TsundokuTheme theme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              _categoryLabel(mediaType, t).toUpperCase(),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: Color(0xFFA5B4FC),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '· ${t.settingsModal.sources.providersCount(count: providers.length)}',
              style: TextStyle(fontSize: 11, color: theme.textMuted),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          proxyDecorator: _dragProxyDecorator,
          itemCount: providers.length,
          onReorderItem: (oldIndex, newIndex) =>
              _reorderSourcePriority(mediaType, oldIndex, newIndex, t),
          itemBuilder: (context, pIdx) {
            final provId = providers[pIdx];
            final isPrimary = pIdx == 0;
            final disabled = _isSourceDisabled(provId);

            return Padding(
              key: ValueKey('prio-$mediaType-$provId'),
              padding: EdgeInsets.only(
                bottom: pIdx == providers.length - 1 ? 0 : 6,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: disabled
                      ? const Color(0x05FFFFFF)
                      : const Color(0x0FFFFFFF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x14FFFFFF)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: ReorderableDragStartListener(
                        index: pIdx,
                        enabled: !_prioritySaving,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: Row(
                            children: [
                              Icon(
                                LucideIcons.gripVertical,
                                size: 14,
                                color: theme.textMuted.withAlpha(140),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: const Color(0x1AFFFFFF),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${pIdx + 1}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: theme.sourceTheme(provId).accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _getSourceName(provId, t),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: disabled
                                        ? theme.textMuted
                                        : Colors.white,
                                  ),
                                ),
                              ),
                              if (disabled) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0x2671717A,
                                    ), // zinc-500/15
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    t.settingsModal.sources.disabledBadge,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFA1A1AA), // zinc-400
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(width: 8),
                              if (isPrimary)
                                TsundokuBadge(
                                  tone: BadgeTone.success,
                                  size: BadgeSize.xs,
                                  child: Text(t.settingsModal.search.primary),
                                )
                              else
                                TsundokuBadge(
                                  tone: BadgeTone.neutral,
                                  size: BadgeSize.xs,
                                  child: Text(
                                    t.settingsModal.search.fallback(
                                      order: pIdx + 1,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(LucideIcons.chevronUp, size: 14),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      color: pIdx == 0 || _prioritySaving
                          ? theme.textMuted.withAlpha(60)
                          : theme.textMuted,
                      onPressed: pIdx == 0 || _prioritySaving
                          ? null
                          : () => _moveSourcePriority(mediaType, pIdx, 'up', t),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.chevronDown, size: 14),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      color: pIdx == providers.length - 1 || _prioritySaving
                          ? theme.textMuted.withAlpha(60)
                          : theme.textMuted,
                      onPressed: pIdx == providers.length - 1 || _prioritySaving
                          ? null
                          : () =>
                                _moveSourcePriority(mediaType, pIdx, 'down', t),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
