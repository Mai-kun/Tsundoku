/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "search").
///
/// Вкладка «Поиск»:
/// - Порядок категорий в общем поиске (drag-and-drop / кнопки вверх-вниз + сохранение).
/// - Вынесенные категории навигации: быстрые пресеты (Комиксы, Ранобэ), форма кастомной категории,
///   список активных подкатегорий с удалением.
/// - Приоритет источников поиска по категориям: упорядочивание провайдеров (Основной / Резервный N).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/navigation_categories.dart';
import '../../../shared/api/offline_mode.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/dtos.dart';
import '../../../shared/types/enums.dart';
import '../../../shared/types/models.dart';
import '../../../shared/ui/badge.dart';
import '../../../shared/ui/popover_menu.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/ui/tsundoku_scroll.dart';

class SearchTab extends ConsumerStatefulWidget {
  const SearchTab({super.key});

  @override
  ConsumerState<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends ConsumerState<SearchTab> {
  // Category Order State
  List<String> _categoryOrder = ['anime', 'manga', 'movie', 'tvshow', 'game', 'book'];
  bool _orderLoading = false;
  bool _orderSaving = false;
  bool _orderSuccess = false;

  // Promoted Categories State
  bool _showPromotedForm = false;
  String _promotedSaving = '';
  final TextEditingController _promotedLabelController = TextEditingController();
  final TextEditingController _promotedValueController = TextEditingController();
  String _newPromotedIcon = 'bookmark';
  String _newPromotedParent = 'Book';
  String _newPromotedKind = 'format'; // 'format' | 'genre' | 'tag'

  // Source Priority State
  Map<String, List<String>> _sourcePriority = {};
  bool _priorityLoading = false;
  bool _prioritySaving = false;

  // Sources cache for labels, disabled badges and offline DB availability
  List<SourceInfo> _sources = [];
  OfflineDatabasesSummaryDto? _offlineSummary;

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
    'book': ['sociallib', 'shikimori', 'anilist', 'kitsu', 'openlibrary', 'livelib'],
  };

  @override
  void initState() {
    super.initState();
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
      _loadOrder(),
      _loadPromotedCategories(),
      _loadPriority(),
      _loadSources(),
      _loadOfflineDatabases(),
    ]);
  }

  void _toast({required String title, required String description, ToastType type = ToastType.info}) {
    ref.read(toastStoreProvider.notifier).show(
          ToastOptions(title: title, description: description, type: type),
        );
  }

  // ── Category Order ──────────────────────────────────────────────────────────

  Future<void> _loadOrder() async {
    setState(() => _orderLoading = true);
    try {
      final res = await ref.read(apiClientProvider).getCategoryOrder();
      if (mounted) {
        setState(() {
          _categoryOrder = res.isNotEmpty ? res : [..._defaultCategories];
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _categoryOrder = [..._defaultCategories]);
      }
    } finally {
      if (mounted) {
        setState(() => _orderLoading = false);
      }
    }
  }

  Future<void> _saveCategoryOrder(List<String> nextList, Translations t) async {
    setState(() {
      _categoryOrder = nextList;
      _orderSaving = true;
      _orderSuccess = false;
    });

    try {
      await ref.read(apiClientProvider).saveCategoryOrder(_categoryOrder);
      if (mounted) {
        setState(() => _orderSuccess = true);
      }
      _toast(
        title: t.settingsModal.search.saved,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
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

  Future<void> _moveCategory(int index, String direction, Translations t) async {
    if (_orderSaving) return;
    final nextList = [..._categoryOrder];
    final targetIndex = direction == 'up' ? index - 1 : index + 1;
    if (targetIndex < 0 || targetIndex >= nextList.length) return;

    final temp = nextList[index];
    nextList[index] = nextList[targetIndex];
    nextList[targetIndex] = temp;

    await _saveCategoryOrder(nextList, t);
  }

  Future<void> _reorderCategory(int oldIndex, int newIndex, Translations t) async {
    if (_orderSaving) return;
    final nextList = [..._categoryOrder];
    if (oldIndex == newIndex || oldIndex < 0 || newIndex < 0 ||
        oldIndex >= nextList.length || newIndex >= nextList.length) {
      return;
    }
    final moved = nextList.removeAt(oldIndex);
    nextList.insert(newIndex, moved);
    await _saveCategoryOrder(nextList, t);
  }

  // ── Promoted Categories ─────────────────────────────────────────────────────

  Future<void> _loadPromotedCategories() async {
    try {
      await ref.read(navigationCategoriesProvider.notifier).loadNavigationCategories();
    } catch (_) {
      // Handled silently
    }
  }

  bool _isPresetAdded(String presetId, List<PromotedSubcategory> categories) {
    return categories.any((c) => c.id == presetId);
  }

  Future<void> _handleAddPromotedPreset(PromotedSubcategory preset, Translations t) async {
    setState(() => _promotedSaving = preset.id);
    final current = ref.read(navigationCategoriesProvider);
    final next = [...current, preset];
    try {
      await ref.read(navigationCategoriesProvider.notifier).saveNavigationCategories(next);
      _toast(
        title: t.settingsModal.search.saved,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _promotedSaving = '');
      }
    }
  }

  Future<void> _handleAddCustomPromoted(Translations t) async {
    final label = _promotedLabelController.text.trim();
    final value = _promotedValueController.text.trim();
    if (label.isEmpty || value.isEmpty) return;

    final current = ref.read(navigationCategoriesProvider);
    final ascii = label.toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final hash = label.runes.fold<int>(
      0, (hash, rune) => (hash * 31 + rune).toUnsigned(32),
    );
    final base = ascii.length >= 2
        ? ascii.substring(0, ascii.length.clamp(0, 40)).replaceFirst(RegExp(r'-+$'), '')
        : 'cat-${hash.toRadixString(36)}';
    final taken = { ...AppViews.builtin, 'anime', ...current.map((entry) => entry.id) };
    var id = base;
    for (var suffix = 2; taken.contains(id); suffix++) {
      final ending = '-$suffix';
      final prefix = base.substring(0, base.length.clamp(0, 40 - ending.length));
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

    setState(() => _promotedSaving = id);
    final next = [...current, newSub];

    try {
      await ref.read(navigationCategoriesProvider.notifier).saveNavigationCategories(next);
      if (mounted) {
        setState(() {
          _showPromotedForm = false;
          _promotedLabelController.clear();
          _promotedValueController.clear();
        });
      }
      _toast(
        title: t.settingsModal.search.saved,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _promotedSaving = '');
      }
    }
  }

  Future<void> _handleRemovePromoted(String id, Translations t) async {
    setState(() => _promotedSaving = id);
    final current = ref.read(navigationCategoriesProvider);
    final next = current.where((c) => c.id != id).toList();

    try {
      await ref.read(navigationCategoriesProvider.notifier).saveNavigationCategories(next);
      _toast(
        title: t.toast.descDeleted,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _promotedSaving = '');
      }
    }
  }

  // ── Source Priority ─────────────────────────────────────────────────────────

  Future<void> _loadPriority() async {
    setState(() => _priorityLoading = true);
    try {
      final res = await ref.read(apiClientProvider).getSourcePriority();
      if (mounted) {
        setState(() {
          _sourcePriority = res.isNotEmpty ? res : Map.of(_defaultPriority);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _sourcePriority = Map.of(_defaultPriority));
      }
    } finally {
      if (mounted) {
        setState(() => _priorityLoading = false);
      }
    }
  }

  Future<void> _loadSources() async {
    try {
      final res = await ref.read(apiClientProvider).getSources();
      if (mounted) {
        setState(() => _sources = res);
      }
    } catch (_) {}
  }

  Future<void> _loadOfflineDatabases() async {
    try {
      final summary = await ref.read(apiClientProvider).getOfflineDatabases();
      if (mounted) {
        setState(() => _offlineSummary = summary);
      }
    } catch (_) {}
    try {
      await ref.read(offlineModeProvider.notifier).init();
    } catch (_) {}
  }

  bool get _hasOfflineDatabases {
    if (_offlineSummary != null && _offlineSummary!.databases.isNotEmpty) {
      return true;
    }
    if (ref.read(offlineModeProvider).hasDatabases) {
      return true;
    }
    return _sources.any(
      (s) => s.id.startsWith('offline:') || (s.id == 'offline' && s.isConfigured),
    );
  }

  List<String> _visibleProviders(List<String> providers) {
    if (_hasOfflineDatabases) return providers;
    return providers
        .where((id) => id != 'offline' && !id.startsWith('offline:'))
        .toList();
  }

  Future<void> _saveSourcePriority(
    String mediaType,
    List<String> nextProviders,
    Translations t,
  ) async {
    final nextMap = Map<String, List<String>>.from(_sourcePriority);
    nextMap[mediaType] = nextProviders;

    setState(() {
      _sourcePriority = nextMap;
      _prioritySaving = true;
    });

    try {
      await ref.read(apiClientProvider).saveSourcePriority(nextMap);
      _toast(
        title: t.settingsModal.search.saved,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _prioritySaving = false);
      }
    }
  }

  Future<void> _moveSourcePriority(String mediaType, int index, String direction, Translations t) async {
    if (_prioritySaving) return;
    final rawList = _sourcePriority[mediaType] ?? const <String>[];
    final currentList = _visibleProviders(rawList);
    final targetIndex = direction == 'up' ? index - 1 : index + 1;
    if (targetIndex < 0 || targetIndex >= currentList.length) return;

    final temp = currentList[index];
    currentList[index] = currentList[targetIndex];
    currentList[targetIndex] = temp;

    final hiddenOffline = _hasOfflineDatabases
        ? const <String>[]
        : rawList.where((id) => id == 'offline' || id.startsWith('offline:')).toList();
    await _saveSourcePriority(mediaType, [...currentList, ...hiddenOffline], t);
  }

  Future<void> _reorderSourcePriority(
    String mediaType,
    int oldIndex,
    int newIndex,
    Translations t,
  ) async {
    if (_prioritySaving) return;
    final rawList = _sourcePriority[mediaType] ?? const <String>[];
    final currentList = _visibleProviders(rawList);
    if (oldIndex == newIndex || oldIndex < 0 || newIndex < 0 ||
        oldIndex >= currentList.length || newIndex >= currentList.length) {
      return;
    }
    final moved = currentList.removeAt(oldIndex);
    currentList.insert(newIndex, moved);
    final hiddenOffline = _hasOfflineDatabases
        ? const <String>[]
        : rawList.where((id) => id == 'offline' || id.startsWith('offline:')).toList();
    await _saveSourcePriority(mediaType, [...currentList, ...hiddenOffline], t);
  }

  Widget _dragProxyDecorator(Widget child, int index, Animation<double> animation) {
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

  String _getSourceName(String provId) {
    final match = _sources.where((s) => s.id == provId).firstOrNull;
    if (match != null) return match.name;
    return switch (provId) {
      'shikimori' => 'Shikimori',
      'anilist' => 'AniList',
      'mal' => 'MyAnimeList',
      'mangalib' => 'MangaLib',
      'tmdb' => 'TMDB',
      'kinopoisk' => 'Кинопоиск',
      'rawg' => 'RAWG',
      'googlebooks' => 'Google Books',
      'openlibrary' => 'Open Library',
      'sociallib' => 'SocialLib',
      'simkl' => 'Simkl',
      'offline' => 'Offline Database',
      _ => provId,
    };
  }

  bool _isSourceDisabled(String provId) {
    final match = _sources.where((s) => s.id == provId).firstOrNull;
    return match != null && !match.isEnabled;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final promoted = ref.watch(navigationCategoriesProvider);
    ref.watch(offlineModeProvider);

    return TsundokuSmoothScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── 1. Category Order in All Search ───────────────────────────────
              _buildCategoryOrderSection(t, theme),
              const SizedBox(height: 28),

              // ── 2. Promoted Navigation Categories ─────────────────────────────
              _buildPromotedCategoriesSection(t, theme, promoted),
              const SizedBox(height: 28),

              // ── 3. Source Search Priority by Category ─────────────────────────
              _buildSourcePrioritySection(t, theme),
            ],
          ),
        ),
      ),
    );
  }

  // ── Sections ────────────────────────────────────────────────────────────────

  Widget _buildCategoryOrderSection(Translations t, TsundokuTheme theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.settingsModal.search.orderTitle,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
        ),
        const SizedBox(height: 2),
        Text(
          t.settingsModal.search.orderHint,
          style: TextStyle(fontSize: 12, color: theme.textMuted),
        ),
        const SizedBox(height: 12),
        if (_orderLoading)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            proxyDecorator: _dragProxyDecorator,
            itemCount: _categoryOrder.length,
            onReorderItem: (oldIndex, newIndex) => _reorderCategory(oldIndex, newIndex, t),
            itemBuilder: (context, index) {
              final cat = _categoryOrder[index];
              return Padding(
                key: ValueKey('cat-$cat'),
                padding: EdgeInsets.only(bottom: index == _categoryOrder.length - 1 ? 0 : 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0x05FFFFFF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x1AFFFFFF)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: ReorderableDragStartListener(
                          index: index,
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
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        color: index == 0 || _orderSaving ? theme.textMuted.withAlpha(60) : theme.textMuted,
                        onPressed: index == 0 || _orderSaving ? null : () => _moveCategory(index, 'up', t),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.chevronDown, size: 16),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        color: index == _categoryOrder.length - 1 || _orderSaving
                            ? theme.textMuted.withAlpha(60)
                            : theme.textMuted,
                        onPressed:
                            index == _categoryOrder.length - 1 || _orderSaving ? null : () => _moveCategory(index, 'down', t),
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
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF34D399)),
            ),
          ),
      ],
    );
  }

  Widget _buildPromotedCategoriesSection(
    Translations t,
    TsundokuTheme theme,
    List<PromotedSubcategory> promoted,
  ) {
    return Container(
      padding: const EdgeInsets.only(top: 20),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x14FFFFFF))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.settingsModal.search.navCategories.title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          const SizedBox(height: 2),
          Text(
            t.settingsModal.search.navCategories.hint,
            style: TextStyle(fontSize: 12, color: theme.textMuted),
          ),
          const SizedBox(height: 12),

          // Quick Preset Buttons + Add Custom button
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...promotedPresets.map((preset) {
                final added = _isPresetAdded(preset.id, promoted);
                if (added) return const SizedBox.shrink();
                return OutlinedButton.icon(
                  onPressed: _promotedSaving.isNotEmpty ? null : () => _handleAddPromotedPreset(preset, t),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0x1A0284C7),
                    side: const BorderSide(color: Color(0x4D0284C7)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  ),
                  icon: const Icon(LucideIcons.plus, size: 13, color: Color(0xFF38BDF8)),
                  label: Text(
                    preset.label,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF38BDF8)),
                  ),
                );
              }),
              OutlinedButton.icon(
                onPressed: () => setState(() => _showPromotedForm = !_showPromotedForm),
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0x05FFFFFF),
                  side: const BorderSide(color: Color(0x1AFFFFFF)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
                icon: Icon(_showPromotedForm ? LucideIcons.x : LucideIcons.plus, size: 13, color: theme.textMuted),
                label: Text(
                  t.settingsModal.search.navCategories.customOpen,
                  style: TextStyle(fontSize: 12, color: theme.textMuted),
                ),
              ),
            ],
          ),

          // Custom Subcategory Form
          if (_showPromotedForm) ...[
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
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.textMuted),
                            ),
                            const SizedBox(height: 6),
                            TsundokuTextField(
                              controller: _promotedLabelController,
                              placeholder: t.settingsModal.search.navCategories.titleLabelPlaceholder,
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
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.textMuted),
                            ),
                            const SizedBox(height: 6),
                            TsundokuSelect<String>(
                              id: 'promoted-icon',
                              width: double.infinity,
                              height: 36,
                              value: _newPromotedIcon,
                              options: promotedIcons.keys.map((k) => PopoverOption(value: k, label: k)).toList(),
                              onChange: (val) => setState(() => _newPromotedIcon = val),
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
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.textMuted),
                            ),
                            const SizedBox(height: 4),
                            TsundokuSelect<String>(
                              id: 'promoted-parent',
                              width: double.infinity,
                              height: 36,
                              value: _newPromotedParent,
                              options: [
                                PopoverOption(value: 'Book', label: t.types.book),
                                PopoverOption(value: 'Manga', label: t.types.manga),
                                PopoverOption(value: 'Game', label: t.types.game),
                                PopoverOption(value: 'TvShow', label: t.types.tvshow),
                                PopoverOption(value: 'Movie', label: t.types.movie),
                              ],
                              onChange: (val) => setState(() {
                                _newPromotedParent = val;
                                if (val != 'Book' && val != 'Manga' && _newPromotedKind == 'format') {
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
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.textMuted),
                            ),
                            const SizedBox(height: 4),
                            TsundokuSelect<String>(
                              id: 'promoted-kind',
                              width: double.infinity,
                              height: 36,
                              value: _newPromotedKind,
                              options: [
                                if (_newPromotedParent == 'Book' || _newPromotedParent == 'Manga')
                                  PopoverOption(value: 'format', label: t.settingsModal.search.navCategories.kindFormat),
                                PopoverOption(value: 'genre', label: t.settingsModal.search.navCategories.kindGenre),
                                PopoverOption(value: 'tag', label: t.settingsModal.search.navCategories.kindTag),
                              ],
                              onChange: (val) => setState(() => _newPromotedKind = val),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    t.settingsModal.search.navCategories.valueLabel,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.textMuted),
                  ),
                  const SizedBox(height: 6),
                  TsundokuTextField(
                    controller: _promotedValueController,
                    placeholder: t.settingsModal.search.navCategories.valuePlaceholder,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        onPressed: _promotedSaving.isNotEmpty ? null : () => _handleAddCustomPromoted(t),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.accent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                        icon: const Icon(LucideIcons.plus, size: 13),
                        label: Text(
                          t.settingsModal.search.navCategories.addBtn,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => setState(() => _showPromotedForm = false),
                        child: Text(t.settingsModal.search.navCategories.cancel, style: TextStyle(fontSize: 12, color: theme.textMuted)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // Active Promoted Categories List
          const SizedBox(height: 12),
          if (promoted.isEmpty)
            Text(
              t.settingsModal.search.navCategories.emptyText,
              style: TextStyle(fontSize: 12, color: theme.textMuted),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: promoted.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final sub = promoted[index];
                final iconData = promotedIcon(sub.icon);
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                        child: Icon(iconData, size: 14, color: const Color(0xFF38BDF8)),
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
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0x0DFFFFFF),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                _categoryLabel(promotedParentType(sub), t),
                                style: TextStyle(fontSize: 10, color: theme.textMuted),
                              ),
                            ),
                            TsundokuBadge(
                              tone: BadgeTone.info,
                              size: BadgeSize.xs,
                              child: Text('${sub.matchKind}: ${sub.matchValue}'),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.trash2, size: 15),
                        color: const Color(0xFFFB7185),
                        onPressed: _promotedSaving.isNotEmpty ? null : () => _handleRemovePromoted(sub.id, t),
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

    return Container(
      padding: const EdgeInsets.only(top: 20),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x14FFFFFF))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.settingsModal.search.sourcePriorityTitle,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          const SizedBox(height: 2),
          Text(
            t.settingsModal.search.sourcePriorityHint,
            style: TextStyle(fontSize: 12, color: theme.textMuted),
          ),
          const SizedBox(height: 16),
          if (_priorityLoading)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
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
      ),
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
              padding: EdgeInsets.only(bottom: pIdx == providers.length - 1 ? 0 : 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: disabled ? const Color(0x05FFFFFF) : const Color(0x0FFFFFFF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x14FFFFFF)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: ReorderableDragStartListener(
                        index: pIdx,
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
                                  _getSourceName(provId),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: disabled ? theme.textMuted : Colors.white,
                                  ),
                                ),
                              ),
                              if (disabled) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0x2671717A), // zinc-500/15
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
                                  child: Text(t.settingsModal.search.fallback(order: pIdx + 1)),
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
                      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                      color: pIdx == 0 || _prioritySaving ? theme.textMuted.withAlpha(60) : theme.textMuted,
                      onPressed: pIdx == 0 || _prioritySaving
                          ? null
                          : () => _moveSourcePriority(mediaType, pIdx, 'up', t),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.chevronDown, size: 14),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                      color: pIdx == providers.length - 1 || _prioritySaving
                          ? theme.textMuted.withAlpha(60)
                          : theme.textMuted,
                      onPressed: pIdx == providers.length - 1 || _prioritySaving
                          ? null
                          : () => _moveSourcePriority(mediaType, pIdx, 'down', t),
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
