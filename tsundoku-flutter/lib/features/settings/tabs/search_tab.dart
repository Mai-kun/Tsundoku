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
import '../../../shared/ui/segmented_control.dart';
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
      color: TsundokuTheme.of(context).bgElevated,
      borderRadius: BorderRadius.circular(Workspace.radius),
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
            const SizedBox(height: Workspace.section),
            _buildCategoryOrderSection(t, theme),
            const SizedBox(height: Workspace.section),
            _buildSourcePrioritySection(t, theme),
          ],
          if (widget.section == SearchTabSection.all)
            const SizedBox(height: Workspace.section),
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
    final theme = TsundokuTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: TextStyle(color: theme.danger, fontSize: 12)),
        TextButton(onPressed: retry, child: Text(t.common.retry)),
      ],
    );
  }

  Widget _buildCategoryOrderSection(Translations t, TsundokuTheme theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TsundokuSectionHeader(t.settingsModal.search.orderTitle),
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
          _rankedList(
            t,
            theme,
            items: _categoryOrder,
            saving: _orderSaving,
            onReorder: (from, to) => _reorderCategory(from, to, t),
          ),
        if (_orderSuccess)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              t.settingsModal.search.saved,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: theme.success,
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
          : BoxDecoration(
              border: Border(top: BorderSide(color: theme.borderSubtle)),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TsundokuSectionHeader(t.settingsModal.search.navCategories.title),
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
                    icon: Icon(
                      LucideIcons.plus,
                      size: Workspace.iconSmall,
                      color: theme.roles.info,
                    ),
                    label: Text(
                      preset.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.roles.info,
                      ),
                    ),
                  );
                }),
                OutlinedButton.icon(
                  onPressed: () =>
                      setState(() => _showPromotedForm = !_showPromotedForm),
                  icon: Icon(
                    _showPromotedForm ? LucideIcons.x : LucideIcons.plus,
                    size: Workspace.iconSmall,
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
                color: theme.bgHover,
                borderRadius: BorderRadius.circular(Workspace.panelRadius),
                border: Border.all(color: theme.borderSubtle),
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
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.textMuted,
                              ),
                            ),
                            const SizedBox(height: Workspace.related),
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
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.textMuted,
                              ),
                            ),
                            const SizedBox(height: Workspace.related),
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
                                fontSize: 12,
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
                                fontSize: 12,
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
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.textMuted,
                    ),
                  ),
                  const SizedBox(height: Workspace.related),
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
                        icon: const Icon(
                          LucideIcons.plus,
                          size: Workspace.iconSmall,
                        ),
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
                    color: theme.bgHover,
                    borderRadius: BorderRadius.circular(Workspace.radius),
                    border: Border.all(color: theme.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: theme.roles.subtle,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: theme.borderSubtle),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          iconData,
                          size: 14,
                          color: theme.roles.info,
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
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: theme.textPrimary,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.borderSubtle,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                _categoryLabel(promotedParentType(sub), t),
                                style: TextStyle(
                                  fontSize: 12,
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
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: Workspace.iconSmall,
                        ),
                        color: theme.danger,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TsundokuSectionHeader(t.settingsModal.search.sourcePriorityTitle),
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
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final gap = theme.padding;
              final scale = MediaQuery.textScalerOf(context);
              // Leave room for the grip, both actions, and the localized
              // priority and availability labels in each column.
              final minWidth =
                  3 * theme.target(context) +
                  2 * theme.padding +
                  Workspace.related +
                  scale.scale(216);
              final twoColumns = constraints.maxWidth >= minWidth * 2 + gap;
              final width = twoColumns
                  ? (constraints.maxWidth - gap) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final entry in priorityEntries)
                    SizedBox(
                      width: width,
                      child: _rankedList(
                        t,
                        theme,
                        mediaType: entry.key,
                        items: entry.value,
                        saving: _prioritySaving,
                        onReorder: (from, to) =>
                            _reorderSourcePriority(entry.key, from, to, t),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  /// Rank reflects the configured order. Source availability is independent
  /// and may be unknown if the providers request failed.
  Widget _rankedList(
    Translations t,
    TsundokuTheme theme, {
    String? mediaType,
    required List<String> items,
    required bool saving,
    required void Function(int, int) onReorder,
  }) {
    final text = Theme.of(context).textTheme;
    final labels = t.settingsModal.search;
    final sources = t.settingsModal.sources;
    final caption = text.bodySmall?.copyWith(color: theme.textMuted);
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mediaType != null) ...[
            Wrap(
              spacing: Workspace.related,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    _categoryLabel(mediaType, t),
                    key: ValueKey('priority-heading-$mediaType'),
                    style: text.titleSmall,
                  ),
                ),
                Text(
                  '· ${sources.providersCount(count: items.length)}',
                  style: caption,
                ),
              ],
            ),
            const SizedBox(height: Workspace.related),
          ],
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            proxyDecorator: _dragProxyDecorator,
            itemCount: items.length,
            onReorderItem: onReorder,
            itemBuilder: (context, index) {
              final id = items[index];
              final name = mediaType == null
                  ? _categoryLabel(id, t)
                  : _getSourceName(id, t);
              final source = mediaType == null ? null : _sources[id];
              final availability = switch (source) {
                null => null,
                SourceInfo(isEnabled: false) => sources.disabledBadge,
                SourceInfo(requiresApiKey: true, isConfigured: false) =>
                  sources.keyMissing,
                _ => sources.enabledBadge,
              };
              return _RankedRow(
                key: ValueKey(
                  mediaType == null ? 'cat-$id' : 'prio-$mediaType-$id',
                ),
                index: index,
                saving: saving,
                last: index == items.length - 1,
                onReorder: onReorder,
                name: name,
                disabled: source?.isEnabled == false,
                labels: t,
                priority: mediaType == null
                    ? null
                    : index == 0
                    ? labels.primary
                    : labels.fallback(order: index + 1),
                availability: availability,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RankedRow extends StatelessWidget {
  const _RankedRow({
    required super.key,
    required this.index,
    required this.saving,
    required this.last,
    required this.onReorder,
    required this.name,
    required this.disabled,
    required this.labels,
    this.priority,
    this.availability,
  });

  final int index;
  final bool saving;
  final bool last;
  final void Function(int, int) onReorder;
  final String name;
  final bool disabled;
  final Translations labels;
  final String? priority;
  final String? availability;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final target = theme.target(context);
    final text = Theme.of(context).textTheme;
    final caption = text.bodySmall?.copyWith(color: theme.textMuted);
    final label = Tooltip(
      message: name,
      excludeFromSemantics: true,
      child: Text(
        name,
        style: text.labelLarge?.copyWith(
          color: disabled ? theme.textMuted : theme.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: labels.settingsModal.search.moveUp,
          icon: const Icon(LucideIcons.chevronUp, size: Workspace.iconSmall),
          onPressed: index == 0 || saving
              ? null
              : () => onReorder(index, index - 1),
        ),
        IconButton(
          tooltip: labels.settingsModal.search.moveDown,
          icon: const Icon(LucideIcons.chevronDown, size: Workspace.iconSmall),
          onPressed: last || saving ? null : () => onReorder(index, index + 1),
        ),
      ],
    );
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // Move actions below the name when the scaled label
            // would have less than a short word of space.
            final scale = MediaQuery.textScalerOf(context);
            final stacked =
                constraints.maxWidth <
                target * 3 + scale.scale(112) + Workspace.related;
            final touch = switch (Theme.of(context).platform) {
              TargetPlatform.android || TargetPlatform.iOS => true,
              _ => false,
            };
            Widget draggable(Widget child) => ReorderableDragStartListener(
              index: index,
              enabled: !saving,
              child: child,
            );
            final grip = SizedBox.square(
              dimension: target,
              child: Icon(
                LucideIcons.gripVertical,
                size: Workspace.iconSmall,
                color: theme.textMuted,
              ),
            );
            final body = MouseRegion(
              cursor: saving
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.grab,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: theme.rowHeight + Workspace.tight,
                ),
                child: Row(
                  children: [
                    if (touch) draggable(grip) else grip,
                    SizedBox(
                      width: scale.scale(Workspace.group),
                      child: Text(
                        '${index + 1}',
                        style: text.labelMedium?.copyWith(
                          color: theme.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (priority == null)
                      Expanded(child: label)
                    else if (constraints.maxWidth >=
                        3 * target + scale.scale(408)) ...[
                      Expanded(flex: 3, child: label),
                      Expanded(
                        flex: 2,
                        child: Text(priority!, style: caption),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          availability ?? '',
                          style: caption,
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ] else
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: Workspace.tight,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              label,
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: Workspace.related,
                                children: [
                                  Text(priority!, style: caption),
                                  if (availability case final state?)
                                    Text(state, style: caption),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
            final content = touch ? body : draggable(body);
            return stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [content, actions],
                  )
                : Row(
                    spacing: Workspace.related,
                    children: [
                      Expanded(child: content),
                      actions,
                    ],
                  );
          },
        ),
      ],
    );
  }
}
