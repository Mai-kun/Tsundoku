/// Displays the media timeline and the activity log.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../entities/media/model/chronicle_timeline.dart';
import '../shared/api/api.dart';
import '../shared/api/server_session.dart';
import '../shared/i18n/index.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/types/enums.dart';
import '../shared/types/models.dart';
import '../shared/ui/confirm_dialog.dart';
import '../shared/ui/segmented_control.dart';
import '../shared/ui/toast.dart';
import '../shared/ui/tsundoku_image.dart';
import '../shared/utils/history_formatters.dart';
import '../shared/utils/swr_cache.dart';

final _historyChronicleSwrProvider = serverSwrCacheProvider<_ChroniclePage>();
final _historyEventsSwrProvider = serverSwrCacheProvider<List<HistoryEvent>>();

class _ChroniclePage {
  final List<MediaItem> items;
  final Set<(String, int)> archived;
  final Set<String> cycleIds;
  final bool hasMore;
  final int? version;

  const _ChroniclePage(
    this.items, {
    this.archived = const {},
    this.cycleIds = const {},
    this.hasMore = false,
    this.version,
  });

  factory _ChroniclePage.fromJson(Map<String, dynamic> body) {
    final items = <MediaItem>[];
    final archived = <(String, int)>{};
    final ids = <String>{};
    for (final row in (body['rows'] as List).cast<Map<String, dynamic>>()) {
      final item = MediaItem.fromJson(row);
      items.add(item);
      ids.add(row['cycleId'] as String);
      if (row['isCurrent'] == false) {
        archived.add((item.id, item.cycleOrdinal));
      }
    }
    return _ChroniclePage(
      items,
      archived: archived,
      cycleIds: ids,
      hasMore: body['hasMore'] as bool,
      version: body['version'] as int,
    );
  }
}

class HistoryView extends ConsumerStatefulWidget {
  final int refreshKey;
  final ValueChanged<String>? onOpenMedia;

  const HistoryView({super.key, required this.refreshKey, this.onOpenMedia});

  @override
  ConsumerState<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends ConsumerState<HistoryView>
    with ServerDataState<HistoryView> {
  // ── Tab state ──────────────────────────────────────────────────────────
  String _activeTab = 'chronicle'; // 'chronicle' | 'activity'

  // ── Activity tab state ─────────────────────────────────────────────────
  String _selectedDate = ''; // 'yyyy-MM-dd' or ''
  List<HistoryEvent> _events = const [];
  bool _loadingEvents = true;
  Object? _loadEventsError;
  bool _clearing = false;
  String? _deletingId;
  int _eventsSequence = 0;
  final Set<String> _loadedEventsKeys = <String>{};

  // ── Chronicle tab state ────────────────────────────────────────────────
  TimelineScale _scale = 'months'; // 'months' | 'years'
  TimelineCategoryFilter _categoryFilter = 'all';
  bool _includeInProgress = false;

  _ChroniclePage _page = const _ChroniclePage([]);
  List<MediaItem> get _allItems => _page.items;
  bool _fetching = false;
  bool _loadingItems = true;
  Object? _loadItemsError;
  int _itemsSequence = 0;
  ChronicleResult? _memoChronicle;
  List<MediaItem>? _memoChronicleItems;
  TimelineCategoryFilter? _memoChronicleCategory;
  bool? _memoChronicleInProgress;

  bool _undatedExpanded = false;
  bool _showAllEvents = false;
  final Map<int, GlobalKey> _yearKeys = {};
  final Set<int> _expandedYears = <int>{};
  final Set<int> _expandedMonthYears = <int>{};
  int? _autoExpandedLatestYear;

  @override
  void initState() {
    super.initState();
    _loadAllItems(++_itemsSequence);
  }

  @override
  void didUpdateWidget(covariant HistoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey) {
      _loadedEventsKeys.clear();
      _loadAllItems(++_itemsSequence);
      if (_activeTab == 'activity') {
        _loadEvents(++_eventsSequence, forceRefresh: true);
      }
    }
  }

  // ── Network: Chronicle items ───────────────────────────────────────────
  Future<void> _loadAllItems(int sequence, {bool append = false}) async {
    final chronicleCache = ref.read(_historyChronicleSwrProvider);
    final cached = chronicleCache.peek('all');
    if (cached != null && _allItems.isEmpty) {
      _page = cached;
    }
    setState(() {
      _loadingItems = _allItems.isEmpty;
      _fetching = true;
      _loadItemsError = null;
    });

    try {
      final api = ref.read(apiClientProvider);
      final start = _page;
      _ChroniclePage page;
      try {
        final response = await api.requestJson<Map<String, dynamic>>(
          '$mediaEndpoint/cycle-chronicle',
          query: {'offset': append ? start.items.length : 0, 'limit': 200},
        );
        if (!isCurrentServerData || sequence != _itemsSequence) return;
        page = _ChroniclePage.fromJson(response);
      } on ApiError catch (e) {
        if (!isCurrentServerData || sequence != _itemsSequence) return;
        if (append || e.status != 404) rethrow;
        // A pre-cycle server exposes only the original library projection.
        page = _ChroniclePage(await api.getMedia());
      }
      if (!isCurrentServerData || sequence != _itemsSequence) return;
      if (append) {
        if (page.version != start.version ||
            page.cycleIds.any(start.cycleIds.contains)) {
          // A correction or deletion can move every offset in a later page.
          await _loadAllItems(++_itemsSequence);
          return;
        }
        page = _ChroniclePage(
          [...start.items, ...page.items],
          archived: {...start.archived, ...page.archived},
          cycleIds: {...start.cycleIds, ...page.cycleIds},
          hasMore: page.hasMore,
          version: page.version,
        );
      } else {
        // Keep only the first page in the profile-scoped cache.
        chronicleCache.set('all', page);
      }
      setState(() {
        _page = page;
        _fetching = false;
        _loadingItems = false;
      });
    } catch (err) {
      if (!isCurrentServerData) return;
      if (sequence == _itemsSequence) {
        setState(() {
          _loadItemsError = err;
          _fetching = false;
          _loadingItems = false;
        });
      }
    }
  }

  void _retryItems() {
    _loadAllItems(++_itemsSequence);
  }

  // ── Network: Activity events ───────────────────────────────────────────
  Future<void> _loadEvents(int sequence, {bool forceRefresh = false}) async {
    final eventsCache = ref.read(_historyEventsSwrProvider);
    final cacheKey = _selectedDate;
    final freshKey = '$cacheKey|${widget.refreshKey}';
    final cached = eventsCache.peek(cacheKey);
    final isFresh =
        !forceRefresh && cached != null && _loadedEventsKeys.contains(freshKey);
    if (cached != null) {
      _events = cached;
    }
    setState(() {
      _loadingEvents = cached == null && _events.isEmpty;
      _loadEventsError = null;
    });
    if (isFresh) return;

    try {
      final nextEvents = await ref
          .read(apiClientProvider)
          .getHistoryEvents(
            date: _selectedDate.isNotEmpty ? _selectedDate : null,
          );
      if (!isCurrentServerData || sequence != _eventsSequence) return;
      eventsCache.set(cacheKey, nextEvents);
      _loadedEventsKeys.add(freshKey);
      setState(() {
        _events = nextEvents;
        _loadingEvents = false;
      });
    } catch (error) {
      if (!isCurrentServerData) return;
      if (sequence == _eventsSequence) {
        setState(() {
          _loadEventsError = error;
          _loadingEvents = false;
        });
      }
    }
  }

  void _retryEvents() {
    _loadEvents(++_eventsSequence, forceRefresh: true);
  }

  void _switchTab(String tab) {
    if (_activeTab == tab) return;
    setState(() {
      _activeTab = tab;
    });
    if (tab == 'activity') {
      _loadEvents(++_eventsSequence);
    }
  }

  // ── Actions ────────────────────────────────────────────────────────────
  Future<void> _handleDeleteEvent(HistoryEvent event) async {
    if (_deletingId != null) return;
    final t = ref.read(tProvider);
    final confirmed = await confirmAction(
      ref,
      ConfirmRequest(
        key: 'delete-history-entry',
        title: t.views.confirmDeleteHistoryEntry,
        confirmLabel: t.views.historyConfirmDeleteBtn,
        danger: true,
      ),
    );
    if (!confirmed || !isCurrentServerData) return;

    final prevEvents = List<HistoryEvent>.from(_events);
    setState(() {
      _deletingId = event.id;
      _events = _events.where((x) => x.id != event.id).toList();
    });

    final locale = ref.read(i18nProvider);
    try {
      await ref.read(apiClientProvider).deleteHistoryEvent(event.id);
      if (!isCurrentServerData) return;
      ref.read(_historyEventsSwrProvider).clear();
      _loadedEventsKeys.clear();
      showToast(
        ref,
        ToastOptions(
          title: t.views.historyEntryDeleted,
          description: t.toast.descDeleted,
        ),
      );
    } catch (err) {
      if (!isCurrentServerData) return;
      setState(() => _events = prevEvents);
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(err, locale),
          type: ToastType.error,
        ),
      );
    } finally {
      if (isCurrentServerData) setState(() => _deletingId = null);
    }
  }

  Future<void> _handleClearAll() async {
    if (_events.isEmpty) return;
    final t = ref.read(tProvider);
    final confirmed = await confirmAction(
      ref,
      ConfirmRequest(
        key: 'clear-history',
        title: t.views.confirmClearHistory,
        confirmLabel: t.views.historyConfirmDeleteBtn,
        danger: true,
      ),
    );
    if (!confirmed || !isCurrentServerData) return;

    setState(() => _clearing = true);
    final prevEvents = List<HistoryEvent>.from(_events);
    setState(() => _events = const []);

    final locale = ref.read(i18nProvider);
    try {
      await ref.read(apiClientProvider).clearAllHistory();
      if (!isCurrentServerData) return;
      // Only current dates were cleared. Re-read the surviving archives and
      // reject any in-flight event page from before the clear operation.
      _eventsSequence++;
      _loadedEventsKeys.clear();
      ref.read(_historyEventsSwrProvider).clear();
      ref.read(_historyChronicleSwrProvider).clear();
      setState(() {
        _events = const [];
        _loadingEvents = false;
        _page = const _ChroniclePage([]);
      });
      _loadAllItems(++_itemsSequence);
      showToast(
        ref,
        ToastOptions(
          title: t.views.historyCleared,
          description: t.toast.descDeleted,
        ),
      );
    } catch (err) {
      if (!isCurrentServerData) return;
      setState(() => _events = prevEvents);
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(err, locale),
          type: ToastType.error,
        ),
      );
    } finally {
      if (isCurrentServerData) setState(() => _clearing = false);
    }
  }

  void _scrollToYear(int year) {
    setState(() => _expandedYears.add(year));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final key = _yearKeys[year];
      if (key?.currentContext != null) {
        Scrollable.ensureVisible(
          key!.currentContext!,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          alignment: 0.0,
        );
      }
    });
  }

  // Cached per-locale formatters so row/month rendering avoids repeated intl setup.
  static final Set<String> _initializedLocales = <String>{};
  static final Map<
    String,
    ({DateFormat yMMMd, DateFormat hm, DateFormat mmmm, DateFormat mmmD})
  >
  _localeFormats =
      <
        String,
        ({DateFormat yMMMd, DateFormat hm, DateFormat mmmm, DateFormat mmmD})
      >{};

  static ({DateFormat yMMMd, DateFormat hm, DateFormat mmmm, DateFormat mmmD})
  _formatsFor(Locale locale) {
    final loc = locale.wire;
    return _localeFormats.putIfAbsent(loc, () {
      if (_initializedLocales.add(loc)) {
        initializeDateFormatting(loc, null);
      }
      return (
        yMMMd: DateFormat.yMMMd(loc),
        hm: DateFormat.Hm(loc),
        mmmm: DateFormat.MMMM(loc),
        mmmD: DateFormat.MMMd(loc),
      );
    });
  }

  // ── Formatters ─────────────────────────────────────────────────────────
  String _formatDate(String value, Locale locale) {
    try {
      final fmt = _formatsFor(locale);
      final dt = DateTime.parse(value).toLocal();
      return '${fmt.yMMMd.format(dt)}, ${fmt.hm.format(dt)}';
    } catch (_) {
      return value;
    }
  }

  String _monthName(int month, Locale locale) {
    final raw = _formatsFor(locale).mmmm.format(DateTime(2000, month + 1, 1));
    if (raw.isEmpty) return raw;
    return raw[0].toUpperCase() + raw.substring(1);
  }

  String _shortDate(DateTime date, Locale locale) {
    return _formatsFor(locale).mmmD.format(date);
  }

  String _typeLabel(MediaItem item, Translations t) {
    final isAnime = item.isAnime == true;
    if (isAnime &&
        (item.type == MediaType.tvshow || item.type == MediaType.movie)) {
      return t.navigation.anime;
    }
    return t['types.${item.type.wire}'] as String;
  }

  String? _cycleLabel(MediaItem item, Translations t) {
    if (_page.archived.contains((item.id, item.cycleOrdinal))) {
      return t.cycles.past(number: item.cycleOrdinal);
    }
    if (item.cycleOrdinal > 1) {
      return t.cycles.current(number: item.cycleOrdinal);
    }
    return null;
  }

  ChronicleResult _chronicleForBuild() {
    if (_memoChronicle == null ||
        !identical(_memoChronicleItems, _allItems) ||
        _memoChronicleCategory != _categoryFilter ||
        _memoChronicleInProgress != _includeInProgress) {
      _memoChronicleItems = _allItems;
      _memoChronicleCategory = _categoryFilter;
      _memoChronicleInProgress = _includeInProgress;
      _memoChronicle = buildChronicle(
        _allItems,
        legacy: _page.version == null,
        category: _categoryFilter,
        includeInProgress: _includeInProgress,
      );
    }
    return _memoChronicle!;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final tokens = Theme.of(context).extension<TsundokuTheme>()!;

    final chronicle = _activeTab == 'chronicle' ? _chronicleForBuild() : null;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1024), // max-w-5xl
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bounded = constraints.hasBoundedHeight;
            return CustomScrollView(
              shrinkWrap: !bounded,
              physics: bounded ? null : const NeverScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _buildTopBar(context, t, tokens)),
                const SliverToBoxAdapter(child: SizedBox(height: 20)),
                if (chronicle != null)
                  ..._buildChronicleSlivers(t, locale, tokens, chronicle)
                else
                  SliverToBoxAdapter(
                    child: _buildActivityTab(t, locale, tokens),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Top bar ───────────────────────────────────────────────────────────────
  Widget _buildTopBar(
    BuildContext context,
    Translations t,
    TsundokuTheme tokens,
  ) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        TsundokuSegmentedControl<String>(
          value: _activeTab,
          options: [
            SegmentedOption(
              value: 'chronicle',
              label: t.views.tabChronicle,
              icon: LucideIcons.calendarDays,
            ),
            SegmentedOption(
              value: 'activity',
              label: t.views.tabActivity,
              icon: LucideIcons.history,
            ),
          ],
          onChanged: _switchTab,
        ),
        if (_activeTab == 'activity')
          _buildActivityControls(context, t, tokens),
      ],
    );
  }

  Widget _buildActivityControls(
    BuildContext context,
    Translations t,
    TsundokuTheme tokens,
  ) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        // Date picker button
        InkWell(
          onTap: () async {
            DateTime initial = DateTime.now();
            if (_selectedDate.isNotEmpty) {
              try {
                initial = DateTime.parse(_selectedDate);
              } catch (_) {}
            }
            final picked = await showDatePicker(
              context: context,
              initialDate: initial,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              setState(() {
                _selectedDate = DateFormat('yyyy-MM-dd').format(picked);
              });
              _loadEvents(++_eventsSequence, forceRefresh: true);
            }
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: tokens.bgSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white.withAlpha(26)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.calendar,
                  size: 14,
                  color: Colors.white70,
                ),
                const SizedBox(width: 6),
                Text(
                  _selectedDate.isNotEmpty
                      ? _selectedDate
                      : t.views.filterByDate,
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                ),
              ],
            ),
          ),
        ),

        // Reset date button
        if (_selectedDate.isNotEmpty)
          InkWell(
            onTap: () {
              setState(() => _selectedDate = '');
              _loadEvents(++_eventsSequence, forceRefresh: true);
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: tokens.bgSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withAlpha(26)),
              ),
              alignment: Alignment.center,
              child: Text(
                t.views.resetDate,
                style: TextStyle(fontSize: 12, color: tokens.textMuted),
              ),
            ),
          ),

        // Clear all button
        if (_events.isNotEmpty)
          InkWell(
            onTap: _clearing ? null : _handleClearAll,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: tokens.bgSurface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white.withAlpha(26)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.trash2,
                    size: 13,
                    color: Color(0xFFFB7185), // rose-400
                  ),
                  const SizedBox(width: 6),
                  Text(
                    t.views.clearHistory,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFFB7185), // rose-400
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // CHRONICLE TAB
  // ══════════════════════════════════════════════════════════════════════════
  List<Widget> _buildChronicleSlivers(
    Translations t,
    Locale locale,
    TsundokuTheme tokens,
    ChronicleResult chronicle,
  ) {
    if (_loadingItems) {
      return [
        SliverToBoxAdapter(
          child: Column(
            children: List.generate(
              3,
              (i) => Container(
                margin: const EdgeInsets.only(bottom: 16),
                height: 160,
                decoration: BoxDecoration(
                  color: tokens.bgCard,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
      ];
    }

    if (_loadItemsError != null && _allItems.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Container(
            constraints: const BoxConstraints(minHeight: 288),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFFFB7185).withAlpha(13), // rose-400/5
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    errorMessage(_loadItemsError!, locale),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFFFECDD3), // rose-200
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _retryItems,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    icon: const Icon(LucideIcons.refreshCw, size: 15),
                    label: Text(t.common.retry),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    final categoryChips = <({TimelineCategoryFilter key, String label})>[
      (key: 'all', label: t.status.all),
      (key: 'game', label: t.navigation.game),
      (key: 'anime', label: t.navigation.anime),
      (key: 'manga', label: t.navigation.manga),
      (key: 'movie', label: t.navigation.movie),
      (key: 'tvshow', label: t.navigation.tvshow),
      (key: 'book', label: t.navigation.book),
    ];

    return [
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Chronicle controls (Scale toggle + Category chips + In-progress toggle)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                // Scale toggle
                TsundokuSegmentedControl<TimelineScale>(
                  value: _scale,
                  padding: const EdgeInsets.all(2),
                  fontSize: 12,
                  activeColor: tokens.accent.withAlpha(51), // accent/20
                  activeTextColor: tokens.accentSoft,
                  options: [
                    SegmentedOption(
                      value: 'months',
                      label: t.views.scaleMonths,
                    ),
                    SegmentedOption(value: 'years', label: t.views.scaleYears),
                  ],
                  onChanged: (val) => setState(() => _scale = val),
                ),

                // Category chips
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: categoryChips.map((chip) {
                    final isSelected = _categoryFilter == chip.key;
                    return InkWell(
                      onTap: () => setState(() => _categoryFilter = chip.key),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? tokens.accent.withAlpha(38)
                              : tokens.bgSurface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isSelected
                                ? tokens.accent.withAlpha(128)
                                : Colors.white.withAlpha(26),
                          ),
                        ),
                        child: Text(
                          chip.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? tokens.accentSoft
                                : tokens.textMuted,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),

                // In-progress toggle
                InkWell(
                  onTap: () =>
                      setState(() => _includeInProgress = !_includeInProgress),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: Checkbox(
                            value: _includeInProgress,
                            onChanged: (v) =>
                                setState(() => _includeInProgress = v ?? false),
                            activeColor: tokens.accent,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          t.views.includeInProgress,
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_page.archived.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  t.chronicleCycles.editHint,
                  style: TextStyle(color: tokens.textMuted),
                ),
              ),
            if (_loadItemsError != null)
              TextButton.icon(
                onPressed: _retryItems,
                icon: const Icon(LucideIcons.refreshCw),
                label: Text('${t.cycles.loadFailed} ${t.common.retry}'),
              )
            else if (_page.hasMore)
              TextButton(
                onPressed: _fetching
                    ? null
                    : () => _loadAllItems(++_itemsSequence, append: true),
                child: Text(
                  _fetching ? t.common.loading : t.chronicleCycles.more,
                ),
              ),

            // Year anchors
            if (chronicle.years.length > 1) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: chronicle.years.map((yg) {
                  return InkWell(
                    onTap: () => _scrollToYear(yg.year),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.bgSurface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white.withAlpha(26)),
                      ),
                      child: Text(
                        yg.year.toString(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: tokens.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
            ],

            // Empty state
            if (!_page.hasMore &&
                chronicle.years.isEmpty &&
                chronicle.undatedCompleted.isEmpty)
              Container(
                constraints: const BoxConstraints(minHeight: 288),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: tokens.bgSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: tokens.bgCard,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          LucideIcons.calendarDays,
                          size: 22,
                          color: tokens.textMuted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        t.views.emptyChronicleTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t.views.emptyChronicleHint,
                        style: TextStyle(fontSize: 14, color: tokens.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      if (chronicle.years.isNotEmpty || chronicle.undatedCompleted.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.only(left: 12),
          sliver: DecoratedSliver(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: tokens.accent.withAlpha(76), width: 2),
              ),
            ),
            sliver: SliverPadding(
              padding: const EdgeInsets.only(left: 20),
              sliver: SliverMainAxisGroup(
                slivers: [
                  for (
                    var index = 0;
                    index < chronicle.years.length;
                    index++
                  ) ...[
                    _buildYearSection(
                      chronicle.years[index],
                      t,
                      locale,
                      tokens,
                      isFirstYear: index == 0,
                      lazyCollapseOlderYears: _allItems.length > 120,
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 40)),
                  ],
                  if (chronicle.undatedCompleted.isNotEmpty)
                    _buildUndatedSection(chronicle.undatedCompleted, t, tokens),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  Widget _buildYearSection(
    ChronicleYearGroup yg,
    Translations t,
    Locale locale,
    TsundokuTheme tokens, {
    bool isFirstYear = false,
    bool lazyCollapseOlderYears = false,
  }) {
    final key = _yearKeys.putIfAbsent(yg.year, () => GlobalKey());
    if (isFirstYear && _autoExpandedLatestYear != yg.year) {
      _autoExpandedLatestYear = yg.year;
      _expandedYears.add(yg.year);
    }
    final isExpanded =
        !lazyCollapseOlderYears || _expandedYears.contains(yg.year);

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Stack(
            key: key,
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -27,
                top: 8,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tokens.accent,
                    border: Border.all(color: tokens.bgCanvas, width: 2.5),
                  ),
                ),
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    yg.year.toString(),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                      color: Colors.white,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.bgSurface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white.withAlpha(26)),
                    ),
                    child: Text(
                      t.views.yearSummaryCount(count: yg.totalCount),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                  if (yg.averageScore != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFBBF24)
                            .withAlpha(26), // amber-400/10
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFFFBBF24).withAlpha(51),
                        ),
                      ),
                      child: Text(
                        t.views.yearAvgScore(score: yg.averageScore.toString()),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFCD34D), // amber-300
                        ),
                      ),
                    ),
                  if (yg.topRatedItem != null)
                    InkWell(
                      onTap: () =>
                          widget.onOpenMedia?.call(yg.topRatedItem!.id),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.bgSurface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: Colors.white.withAlpha(26)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.trophy,
                              size: 11,
                              color: Color(0xFFFBBF24),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                t.views.yearFavorite(
                                  title: yg.topRatedItem!.title,
                                ),
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),

        if (!isExpanded)
          SliverToBoxAdapter(
            child: Align(
              alignment: Alignment.centerLeft,
              child: _HistoryExpandChip(
                label: t.views.yearSummaryCount(count: yg.totalCount),
                icon: LucideIcons.chevronDown,
                tokens: tokens,
                onTap: () => setState(() => _expandedYears.add(yg.year)),
              ),
            ),
          )
        else if (_scale == 'months') ...[
          Builder(
            builder: (context) {
              final showMonthLimit =
                  lazyCollapseOlderYears &&
                      yg.months.length > 3 &&
                      !_expandedMonthYears.contains(yg.year)
                  ? 3
                  : yg.months.length;
              final visibleMonths = yg.months.take(showMonthLimit).toList();
              return SliverMainAxisGroup(
                slivers: [
                  for (final mg in visibleMonths) ...[
                    SliverToBoxAdapter(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: -25,
                            top: 4,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: tokens.accent.withAlpha(150),
                                border: Border.all(
                                  color: tokens.bgCanvas,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Text(
                                _monthName(mg.month, locale),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: tokens.textPrimary.withAlpha(204),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.bgSurface,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Colors.white.withAlpha(26),
                                  ),
                                ),
                                child: Text(
                                  mg.entries.length.toString(),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.textMuted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 12)),
                    SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.crossAxisExtent;
                        final crossAxisCount = width >= 900
                            ? 6
                            : width >= 650
                            ? 4
                            : width >= 450
                            ? 3
                            : 2;
                        return SliverGrid.builder(
                          itemCount: mg.entries.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                                childAspectRatio: 2 / 3.8,
                              ),
                          itemBuilder: (context, index) {
                            final entry = mg.entries[index];
                            return _ChronicleCard(
                              entry: entry,
                              cycleLabel: _cycleLabel(entry.item, t),
                              typeLabel: _typeLabel(entry.item, t),
                              shortDate: _shortDate(entry.date, locale),
                              inProgressText: t.status.inProgress,
                              onTap: () =>
                                  widget.onOpenMedia?.call(entry.item.id),
                              tokens: tokens,
                            );
                          },
                        );
                      },
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 24)),
                  ],
                  if (showMonthLimit < yg.months.length)
                    SliverToBoxAdapter(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _HistoryExpandChip(
                          label: '+${yg.months.length - showMonthLimit}',
                          tokens: tokens,
                          onTap: () =>
                              setState(() => _expandedMonthYears.add(yg.year)),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ] else
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.crossAxisExtent;
              final crossAxisCount = width >= 900
                  ? 9
                  : width >= 700
                  ? 7
                  : width >= 500
                  ? 5
                  : 3;
              return SliverGrid.builder(
                itemCount: yg.entries.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 2 / 3,
                ),
                itemBuilder: (context, index) {
                  final entry = yg.entries[index];
                  return _MiniCard(
                    item: entry.item,
                    cycleLabel: _cycleLabel(entry.item, t),
                    onTap: () => widget.onOpenMedia?.call(entry.item.id),
                    tokens: tokens,
                  );
                },
              );
            },
          ),
      ],
    );
  }

  // ── Undated completed section ─────────────────────────────────────────────
  Widget _buildUndatedSection(
    List<MediaItem> undated,
    Translations t,
    TsundokuTheme tokens,
  ) {
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: InkWell(
            onTap: () => setState(() => _undatedExpanded = !_undatedExpanded),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: _undatedExpanded ? 0.25 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: const Text('▶', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t.views.undatedCompletedTitle(count: undated.length),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_undatedExpanded) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.crossAxisExtent;
              final crossAxisCount = width >= 900
                  ? 9
                  : width >= 700
                  ? 7
                  : width >= 500
                  ? 5
                  : 3;
              return SliverGrid.builder(
                itemCount: undated.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 2 / 3,
                ),
                itemBuilder: (context, index) {
                  final item = undated[index];
                  return _MiniCard(
                    item: item,
                    cycleLabel: _cycleLabel(item, t),
                    onTap: () => widget.onOpenMedia?.call(item.id),
                    tokens: tokens,
                  );
                },
              );
            },
          ),
        ],
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // ACTIVITY TAB
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildActivityTab(
    Translations t,
    Locale locale,
    TsundokuTheme tokens,
  ) {
    if (_loadingEvents) {
      return Container(
        decoration: BoxDecoration(
          color: tokens.bgSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Column(
          children: List.generate(
            5,
            (index) => Container(
              height: 44,
              decoration: BoxDecoration(
                border: index > 0
                    ? Border(top: BorderSide(color: Colors.white.withAlpha(13)))
                    : null,
              ),
            ),
          ),
        ),
      );
    }

    if (_loadEventsError != null) {
      return Container(
        constraints: const BoxConstraints(minHeight: 288),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFFFB7185).withAlpha(13),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                errorMessage(_loadEventsError!, locale),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Color(0xFFFECDD3)),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _retryEvents,
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                icon: const Icon(LucideIcons.refreshCw, size: 15),
                label: Text(t.common.retry),
              ),
            ],
          ),
        ),
      );
    }

    if (_events.isEmpty) {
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
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: tokens.bgCard,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  LucideIcons.history,
                  size: 22,
                  color: tokens.textMuted,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _selectedDate.isNotEmpty
                    ? t.views.noActivityForDate
                    : t.common.noData,
                style: TextStyle(fontSize: 14, color: tokens.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    final visibleCount = _showAllEvents || _events.length <= 50
        ? _events.length
        : 50;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: tokens.borderSubtle),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visibleCount,
            separatorBuilder: (context, index) => Divider(
              height: 1,
              thickness: 1,
              color: Colors.white.withAlpha(13), // white/5
            ),
            itemBuilder: (context, index) {
              final event = _events[index];
              return _ActivityLogRow(
                event: event,
                eventLabel: formatHistoryEventLabel(event, t),
                dateLabel: _formatDate(event.createdAt, locale),
                isDeleting: _deletingId == event.id,
                disableDelete: _deletingId != null,
                onOpenMedia: widget.onOpenMedia,
                onDelete: () => _handleDeleteEvent(event),
                tokens: tokens,
              );
            },
          ),
        ),
        if (!_showAllEvents && _events.length > 50)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(
              alignment: Alignment.center,
              child: _HistoryExpandChip(
                label: '+${_events.length - 50}',
                tokens: tokens,
                onTap: () => setState(() => _showAllEvents = true),
              ),
            ),
          ),
      ],
    );
  }
}

class _ActivityLogRow extends StatefulWidget {
  final HistoryEvent event;
  final String eventLabel;
  final String dateLabel;
  final bool isDeleting;
  final bool disableDelete;
  final ValueChanged<String>? onOpenMedia;
  final VoidCallback onDelete;
  final TsundokuTheme tokens;

  const _ActivityLogRow({
    required this.event,
    required this.eventLabel,
    required this.dateLabel,
    required this.isDeleting,
    required this.disableDelete,
    required this.onOpenMedia,
    required this.onDelete,
    required this.tokens,
  });

  @override
  State<_ActivityLogRow> createState() => _ActivityLogRowState();
}

class _ActivityLogRowState extends State<_ActivityLogRow> {
  bool _trashHovered = false;

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final tokens = widget.tokens;
    final icon = historyEventIcons[event.type] ?? LucideIcons.flag;
    final isDeleted = event.type == HistoryEventType.deleted;
    final hasMedia = event.title != null && !isDeleted;

    final titleWidget = hasMedia
        ? InkWell(
            onTap: () => widget.onOpenMedia?.call(event.mediaId),
            borderRadius: BorderRadius.circular(4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    event.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  LucideIcons.arrowUpRight,
                  size: 12,
                  color: tokens.accentSoft,
                ),
              ],
            ),
          )
        : Text(
            event.title ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: tokens.textMuted,
            ),
          );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isDeleted ? tokens.textMuted : tokens.accentSoft,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 2,
                children: [
                  titleWidget,
                  Text(
                    widget.eventLabel,
                    style: TextStyle(fontSize: 12.5, color: tokens.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              widget.dateLabel,
              style: TextStyle(
                fontSize: 12,
                color: tokens.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 6),
            MouseRegion(
              onEnter: (_) => setState(() => _trashHovered = true),
              onExit: (_) => setState(() => _trashHovered = false),
              child: IconButton(
                onPressed: widget.disableDelete ? null : widget.onDelete,
                iconSize: 14,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                icon: widget.isDeleting
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        LucideIcons.trash2,
                        color: _trashHovered
                            ? const Color(0xFFFB7185)
                            : tokens.textMuted.withAlpha(140),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Chronicle Card (Months scale) ───────────────────────────────────────────
class _ChronicleCard extends StatelessWidget {
  final ChronicleEntry entry;
  final String? cycleLabel;
  final String typeLabel;
  final String shortDate;
  final String inProgressText;
  final VoidCallback onTap;
  final TsundokuTheme tokens;

  const _ChronicleCard({
    required this.entry,
    required this.cycleLabel,
    required this.typeLabel,
    required this.shortDate,
    required this.inProgressText,
    required this.onTap,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Poster
          AspectRatio(
            aspectRatio: 2 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (entry.item.coverUrl != null &&
                      entry.item.coverUrl!.isNotEmpty)
                    TsundokuImage(
                      src: entry.item.coverUrl,
                      blurred: entry.item.isCoverBlurred,
                      fit: BoxFit.cover,
                      errorBuilder: (_, error, stackTrace) => _fallbackCover(),
                    )
                  else
                    _fallbackCover(),

                  if (cycleLabel != null) _CycleLabel(cycleLabel!, tokens),
                  // Badge: score or in-progress
                  Positioned(
                    top: 6,
                    left: 6,
                    child: !entry.isCompleted
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF3B82F6)
                                  .withAlpha(204), // blue-500/80
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              inProgressText,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          )
                        : (entry.item.score != null && entry.item.score! > 0)
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withAlpha(178),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '★ ${entry.item.score}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFFCD34D), // amber-300
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),

          // Title
          Text(
            entry.item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary.withAlpha(230),
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),

          // Footer info
          Text(
            '$typeLabel · $shortDate',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: tokens.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallbackCover() {
    return Container(
      decoration: BoxDecoration(color: tokens.bgElevated),
      padding: const EdgeInsets.all(4),
      alignment: Alignment.center,
      child: Text(
        entry.item.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: tokens.textMuted),
      ),
    );
  }
}

// ── Mini Card (Years scale & Undated mosaic) ─────────────────────────────────
class _MiniCard extends StatelessWidget {
  final MediaItem item;
  final String? cycleLabel;
  final VoidCallback onTap;
  final TsundokuTheme tokens;

  const _MiniCard({
    required this.item,
    required this.cycleLabel,
    required this.onTap,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (item.coverUrl != null && item.coverUrl!.isNotEmpty)
              TsundokuImage(
                src: item.coverUrl,
                blurred: item.isCoverBlurred,
                fit: BoxFit.cover,
                errorBuilder: (_, error, stackTrace) => _fallbackCover(),
              )
            else
              _fallbackCover(),

            if (cycleLabel != null) _CycleLabel(cycleLabel!, tokens),
            if (item.score != null && item.score! > 0)
              Positioned(
                right: 2,
                bottom: 2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(178),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '★${item.score}',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFFCD34D), // amber-300
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackCover() {
    return Container(
      decoration: BoxDecoration(color: tokens.bgElevated),
      padding: const EdgeInsets.all(2),
      alignment: Alignment.center,
      child: Text(
        item.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 8, color: tokens.textMuted),
      ),
    );
  }
}

class _CycleLabel extends StatelessWidget {
  final String label;
  final TsundokuTheme tokens;
  const _CycleLabel(this.label, this.tokens);

  @override
  Widget build(BuildContext context) => Positioned(
    bottom: 0,
    left: 0,
    right: 0,
    child: ColoredBox(
      color: tokens.bgCard.withAlpha(235),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(color: tokens.textPrimary, fontSize: 11),
        ),
      ),
    ),
  );
}

class _HistoryExpandChip extends StatefulWidget {
  final String label;
  final IconData? icon;
  final TsundokuTheme tokens;
  final VoidCallback onTap;

  const _HistoryExpandChip({
    required this.label,
    required this.tokens,
    required this.onTap,
    this.icon,
  });

  @override
  State<_HistoryExpandChip> createState() => _HistoryExpandChipState();
}

class _HistoryExpandChipState extends State<_HistoryExpandChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.tokens;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? t.bgHover : t.bgSurface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _hovered
                  ? t.accent.withAlpha(102)
                  : Colors.white.withAlpha(26),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 14, color: t.accentSoft),
                const SizedBox(width: 8),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: widget.icon != null ? t.textPrimary : t.accentSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
