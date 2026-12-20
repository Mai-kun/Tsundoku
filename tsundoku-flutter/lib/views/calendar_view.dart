/// Calendar grid and upcoming feed for releases, episode schedules and backlog deadlines.
library;

import 'dart:math' as math;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/calendar/calendar_schedule_cache.dart';
import '../shared/api/api.dart';
import '../shared/api/server_session.dart';
import '../shared/i18n/index.dart';
import '../shared/platform/platform.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/types/dtos.dart';
import '../shared/ui/media_cover_placeholder.dart';
import '../shared/ui/tsundoku_image.dart';
import '../shared/ui/popover_menu.dart';
import '../shared/ui/toast.dart';
import '../shared/ui/tsundoku_scroll.dart';
import '../shared/utils/swr_cache.dart';

final _calendarDeadlinesSwrProvider =
    serverSwrCacheProvider<List<BacklogDeadlineDto>>();

class CalendarView extends ConsumerStatefulWidget {
  final bool active;
  final int refreshKey;
  final ValueChanged<String>? onOpenMedia;
  final ScrollController? feedScrollController;
  final EdgeInsetsGeometry padding;

  /// Fixed clock for deterministic goldens; defaults to the real current time.
  final DateTime? now;

  const CalendarView({
    super.key,
    this.active = true,
    this.refreshKey = 0,
    this.onOpenMedia,
    this.now,
    this.feedScrollController,
    this.padding = EdgeInsets.zero,
  });

  @override
  ConsumerState<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends ConsumerState<CalendarView>
    with ServerDataState<CalendarView> {
  static const _cellModeKey = 'calendar_cell_mode';
  String _mode = 'feed'; // 'feed' | 'grid'
  String _cellMode = 'posters'; // 'posters' | 'icons'

  late int _viewYear;
  late int _viewMonthIndex; // 0..11
  String? _selectedDay; // 'yyyy-MM-dd' or null

  String _kindFilter = 'all';
  String _typeFilter = 'all';

  CalendarScheduleDto? _schedule;
  bool _isLoading = false;
  Object? _loadError;

  List<BacklogDeadlineDto> _backlogItems = const [];
  bool _isExportingIcs = false;
  Set<String> _checkingIds = const {};
  final Set<String> _brokenCovers = {};
  final _dayScrollController = createTsundokuScrollController(
    keepScrollOffset: false,
  );

  bool _refreshPending = false;
  bool _deadlinesFailed = false;
  CancelToken? _deadlineRequest;
  CancelToken? _scheduleRequest;

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    final now = _now;
    _viewYear = now.year;
    _viewMonthIndex = now.month - 1;

    ref.listenManual(calendarScheduleCacheProvider, (_, _) {
      if (isCurrentServerData) _refreshCalendar();
    });
    _refreshCalendar();
    _restoreCellMode();
  }

  @override
  void didUpdateWidget(CalendarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!isCurrentServerData) return;
    if (!widget.active &&
        oldWidget.active &&
        (_deadlineRequest != null || _scheduleRequest != null)) {
      _deadlineRequest?.cancel();
      _scheduleRequest?.cancel();
      _refreshPending = true;
    }
    if (widget.refreshKey != oldWidget.refreshKey ||
        (widget.active && _refreshPending)) {
      _refreshCalendar();
    }
  }

  // The router retains this view. Coalesce changes made offstage and fetch
  // the latest revision only when the calendar is visible again.
  void _refreshCalendar() {
    _refreshPending = !widget.active;
    if (_refreshPending) return;
    _loadBacklogDeadlines();
    _loadSchedule(keepVisible: _schedule != null);
  }

  @override
  void dispose() {
    _deadlineRequest?.cancel();
    _scheduleRequest?.cancel();
    _dayScrollController.dispose();
    super.dispose();
  }

  Future<void> _restoreCellMode() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_cellModeKey);
    if (isCurrentServerData && saved == 'icons') {
      setState(() => _cellMode = 'icons');
    }
  }

  Future<void> _setCellMode(String mode) async {
    setState(() => _cellMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cellModeKey, mode);
  }

  static final DateFormat _isoDateFormat = DateFormat('yyyy-MM-dd');

  String get _todayStr {
    return _isoDateFormat.format(_now);
  }

  String get _tomorrowStr {
    final now = _now;
    return _isoDateFormat.format(DateTime(now.year, now.month, now.day + 1));
  }

  // ── Network: Backlog Deadlines ──────────────────────────────────────────
  Future<void> _loadBacklogDeadlines() async {
    _deadlineRequest?.cancel();
    final request = _deadlineRequest = CancelToken();
    final cache = ref.read(_calendarDeadlinesSwrProvider);
    final cached = cache.peek('deadlines');
    setState(() {
      _deadlinesFailed = false;
      if (cached != null && _backlogItems.isEmpty) _backlogItems = cached;
    });
    try {
      final items = await ref
          .read(apiClientProvider)
          .getBacklogDeadlines(cancelToken: request);
      if (!isCurrentServerData || request.isCancelled) return;
      cache.set('deadlines', items);
      setState(() => _backlogItems = items);
    } catch (_) {
      if (!isCurrentServerData || request.isCancelled) return;
      setState(() => _deadlinesFailed = true);
    } finally {
      if (_deadlineRequest == request) _deadlineRequest = null;
    }
  }

  // ── Network: Schedule ───────────────────────────────────────────────────
  Future<void> _loadSchedule({bool keepVisible = false}) async {
    _scheduleRequest?.cancel();
    final request = _scheduleRequest = CancelToken();
    final from = _isoDate(_viewYear, _viewMonthIndex, 1);
    final lastDay = DateTime(_viewYear, _viewMonthIndex + 2, 0).day;
    final to = _isoDate(_viewYear, _viewMonthIndex, lastDay);

    final cache = ref.read(calendarScheduleCacheProvider);
    final cacheKey = '$from:$to';
    final cached = cache.peek(cacheKey);
    if (cached != null) {
      setState(() {
        _schedule = cached;
        _isLoading = false;
        _loadError = null;
      });
      _autoSelectGridDay(cached, _viewYear, _viewMonthIndex);
    } else if (!keepVisible) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    try {
      final result = await ref
          .read(apiClientProvider)
          .getCalendar(from: from, to: to, cancelToken: request);
      if (!isCurrentServerData || request.isCancelled) return;
      cache.set(cacheKey, result);

      setState(() {
        _schedule = result;
        _isLoading = false;
        _loadError = null;
      });
      _autoSelectGridDay(result, _viewYear, _viewMonthIndex);
    } catch (err) {
      if (!isCurrentServerData || request.isCancelled) return;
      setState(() {
        if (!keepVisible) _loadError = err;
        _isLoading = false;
      });
    } finally {
      if (_scheduleRequest == request) _scheduleRequest = null;
    }
  }

  void _autoSelectGridDay(CalendarScheduleDto sched, int year, int monthIndex) {
    if (_mode != 'grid') return;
    final monthPrefix = '$year-${(monthIndex + 1).toString().padLeft(2, '0')}';

    if (_selectedDay != null && _selectedDay!.startsWith(monthPrefix)) {
      return;
    }

    final todayItems = sched.days
        .where((d) => d.date == _todayStr)
        .expand((d) => d.items)
        .where(_matchesFilters)
        .toList();

    if (_todayStr.startsWith(monthPrefix) && todayItems.isNotEmpty) {
      setState(() => _selectedDay = _todayStr);
      return;
    }

    final daysWithMatches =
        sched.days
            .where(
              (d) =>
                  d.date.startsWith(monthPrefix) &&
                  d.items.any(_matchesFilters),
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));

    if (daysWithMatches.isNotEmpty) {
      setState(() => _selectedDay = daysWithMatches.first.date);
      return;
    }

    if (_todayStr.startsWith(monthPrefix)) {
      setState(() => _selectedDay = _todayStr);
    } else {
      setState(() => _selectedDay = _isoDate(year, monthIndex, 1));
    }
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_viewYear, _viewMonthIndex + 1 + delta, 1);
    setState(() {
      _viewYear = next.year;
      _viewMonthIndex = next.month - 1;
      _selectedDay = null;
    });
    _loadSchedule();
  }

  void _goToday() {
    final now = _now;
    setState(() {
      _viewYear = now.year;
      _viewMonthIndex = now.month - 1;
      _selectedDay = _todayStr;
    });
    _loadSchedule();
  }

  void _resetFilters() {
    setState(() {
      _typeFilter = 'all';
      _kindFilter = 'all';
      _selectedDay = null;
    });
  }

  void _setMode(String newMode) {
    setState(() {
      _mode = newMode;
      if (newMode == 'feed') {
        _selectedDay = null;
      } else if (newMode == 'grid' && _schedule != null) {
        _autoSelectGridDay(_schedule!, _viewYear, _viewMonthIndex);
      }
    });
  }

  Future<void> _checkNow(CalendarItemDto item) async {
    if (_checkingIds.contains(item.mediaId)) return;
    setState(() => _checkingIds = {..._checkingIds, item.mediaId});
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);

    try {
      await ref.read(apiClientProvider).triggerAutoRefresh(item.mediaId);
      if (!isCurrentServerData) return;
      showToast(
        ref,
        ToastOptions(
          title: t.detail.autoRefreshDone,
          description: t.toast.descUpdated,
        ),
      );
      _refreshCalendar();
    } catch (error) {
      if (!isCurrentServerData) return;
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
        ),
      );
    } finally {
      if (isCurrentServerData) {
        setState(() {
          final next = Set<String>.from(_checkingIds)..remove(item.mediaId);
          _checkingIds = next;
        });
      }
    }
  }

  Future<void> _handleExportIcs() async {
    if (_isExportingIcs) return;
    setState(() => _isExportingIcs = true);
    final locale = ref.read(i18nProvider);

    try {
      final bytes = await ref.read(apiClientProvider).exportCalendarIcs();
      if (!isCurrentServerData) return;
      await platformService.saveFile(
        suggestedName: 'tsundoku-releases.ics',
        bytes: bytes,
      );
    } catch (error) {
      if (!isCurrentServerData) return;
      showToast(
        ref,
        ToastOptions(
          title: ref.read(tProvider).toast.actionFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
        ),
      );
    } finally {
      if (isCurrentServerData) setState(() => _isExportingIcs = false);
    }
  }

  // ── Filters & Formatting ────────────────────────────────────────────────
  bool _matchesFilters(CalendarItemDto item) {
    // Older servers can still return a scheduled check for a game.
    if (item.type == 'game' && item.kind == CalendarEventKind.autoRefresh) {
      return false;
    }
    if (_kindFilter == 'no_auto_refresh') {
      if (item.kind == CalendarEventKind.autoRefresh) return false;
    } else if (_kindFilter == 'auto_refresh') {
      if (item.kind != CalendarEventKind.autoRefresh) return false;
    } else if (_kindFilter == 'air_date') {
      if (item.kind != CalendarEventKind.airDate) return false;
    } else if (_kindFilter == 'release') {
      if (item.kind != CalendarEventKind.release) return false;
    }

    if (_typeFilter == 'all') return true;
    if (_typeFilter == 'anime') {
      return item.isAnime == true || item.type == 'anime';
    }
    if (_typeFilter == 'tvshow') {
      return item.type == 'tvshow' && item.isAnime != true;
    }
    if (_typeFilter == 'movie') {
      return item.type == 'movie' && item.isAnime != true;
    }
    return item.type == _typeFilter;
  }

  bool get _hasActiveFilters =>
      _typeFilter != 'all' || _kindFilter != 'all' || _selectedDay != null;

  Map<String, List<CalendarItemDto>> get _itemsByDate {
    final map = <String, List<CalendarItemDto>>{};
    for (final day in _schedule?.days ?? const <CalendarDayDto>[]) {
      final items = day.items.where(_matchesFilters).toList();
      if (items.isNotEmpty) map[day.date] = items;
    }
    return map;
  }

  List<MapEntry<String, List<CalendarItemDto>>> get _visibleDays {
    final entries = _itemsByDate.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (_selectedDay != null) {
      return entries.where((e) => e.key == _selectedDay).toList();
    }
    return entries;
  }

  String _isoDate(int year, int monthIndex, int day) {
    final month = (monthIndex + 1).toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$year-$month-$d';
  }

  String _monthLabel(Locale locale) {
    initializeDateFormatting(locale.wire, null);
    final dt = DateTime(_viewYear, _viewMonthIndex + 1, 1);
    final raw = DateFormat.yMMMM(locale.wire).format(dt);
    if (raw.isEmpty) return raw;
    return raw[0].toUpperCase() + raw.substring(1);
  }

  String _dayHeading(String dateStr, Locale locale) {
    try {
      initializeDateFormatting(locale.wire, null);
      final dt = DateTime.parse(dateStr);
      final raw = DateFormat('EEEE, d MMMM', locale.wire).format(dt);
      if (raw.isEmpty) return raw;
      return raw
          .split(' ')
          .map((w) => w.isNotEmpty ? (w[0].toUpperCase() + w.substring(1)) : '')
          .join(' ');
    } catch (_) {
      return dateStr;
    }
  }

  List<String> _weekdays(Locale locale) {
    initializeDateFormatting(locale.wire, null);
    return List.generate(7, (i) {
      final dt = DateTime(2023, 1, 2 + i);
      final raw = DateFormat.E(locale.wire).format(dt).replaceAll('.', '');
      if (raw.isEmpty) return raw;
      return raw[0].toUpperCase() + raw.substring(1);
    });
  }

  String _kindLabel(CalendarEventKind kind, Translations t) {
    switch (kind) {
      case CalendarEventKind.autoRefresh:
        return t.views.calendarFilterAutoRefresh;
      case CalendarEventKind.airDate:
        return t.views.calendarFilterAirDate;
      case CalendarEventKind.release:
        return t.views.calendarFilterRelease;
    }
  }

  String _typeLabel(CalendarItemDto item, Translations t) {
    if (item.isAnime == true || item.type == 'anime') {
      return t.navigation.anime;
    }
    switch (item.type) {
      case 'manga':
        return t.types.manga;
      case 'tvshow':
        return t.types.tvshow;
      case 'movie':
        return t.types.movie;
      case 'game':
        return t.types.game;
      case 'book':
        return t.types.book;
      default:
        return item.type;
    }
  }

  String _formatDaysLeft(int days, Translations t) {
    if (days <= 0) return t.views.calendarToday;
    if (days == 1) return t.views.calendarTomorrow;
    return t.views.calendarInDays(days: days);
  }

  String _backlogUnit(BacklogDeadlineDto item, Translations t) =>
      item.type == 'manga'
      ? t.views.calendarChapterUnit
      : t.views.calendarEpisodeUnit;

  String _backlogTypeLabel(String type, Translations t) {
    if (type == 'anime') return t.navigation.anime;
    switch (type) {
      case 'manga':
        return t.types.manga;
      case 'tvshow':
        return t.types.tvshow;
      case 'movie':
        return t.types.movie;
      case 'game':
        return t.types.game;
      case 'book':
        return t.types.book;
      default:
        return type;
    }
  }

  String? _formatBacklogBehind(BacklogDeadlineDto item, Translations t) {
    if (item.behindCount == null || item.behindCount! <= 0) return null;
    final unit = _backlogUnit(item, t);
    return t.views.calendarBacklogRemaining(
      count: item.behindCount!,
      unit: unit,
    );
  }

  String? _formatBacklogPace(BacklogDeadlineDto item, Translations t) {
    if (item.behindCount == null ||
        item.behindCount! <= 0 ||
        item.daysLeft <= 0) {
      return null;
    }
    final unit = _backlogUnit(item, t);
    final pacePerDay = item.behindCount! / item.daysLeft;
    if (pacePerDay >= 1) {
      final perDay = (pacePerDay * 10).ceil() / 10;
      final formatted = perDay.toStringAsFixed(
        perDay.truncateToDouble() == perDay ? 0 : 1,
      );
      return t.views.calendarBacklogPacePerDay(rate: formatted, unit: unit);
    }
    final daysPerUnit = (item.daysLeft / item.behindCount!).ceil();
    return t.views.calendarBacklogPaceEveryDays(unit: unit, days: daysPerUnit);
  }

  String? _formatBlockerProgress(BacklogDeadlineDto item, Locale locale) {
    final progress = item.blockerProgress;
    if (progress == null) return null;
    final format = NumberFormat.decimalPattern(locale.wire);
    final total = item.blockerTotalCount;
    return '${format.format(progress)} / ${total != null && total > 0 ? format.format(total) : '—'}';
  }

  Widget _buildBacklogSubtitle(
    BacklogDeadlineDto item,
    Translations t,
    Locale locale,
    TsundokuTheme tokens,
  ) {
    if (item.kind == CalendarEventKind.airDate) {
      final behind = _formatBacklogBehind(item, t);
      final pace = _formatBacklogPace(item, t);
      final hasEpisode =
          item.seasonNumber != null && item.episodeNumber != null;

      final spans = <InlineSpan>[];
      if (behind != null) {
        spans.add(TextSpan(text: behind));
        if (pace != null) {
          spans.add(
            TextSpan(
              text: ' • ',
              style: TextStyle(color: tokens.textMuted.withAlpha(128)),
            ),
          );
          spans.add(
            TextSpan(
              text: pace,
              style: const TextStyle(color: Color(0xFF6EE7B7)),
            ),
          );
        }
      }
      if (hasEpisode) {
        spans.add(
          TextSpan(
            text:
                ' · ${t.mediaDetailUi.seasonEpisodeNumber(season: item.seasonNumber!, episode: item.episodeNumber!)}',
            style: TextStyle(color: tokens.textMuted.withAlpha(153)),
          ),
        );
      }
      return Text.rich(
        TextSpan(
          style: TextStyle(fontSize: 11, color: tokens.textMuted),
          children: spans,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    } else {
      final blockerTitle = item.blockerTitle;
      if (blockerTitle != null) {
        final progress = _formatBlockerProgress(item, locale);
        return Text.rich(
          TextSpan(
            style: TextStyle(fontSize: 11, color: tokens.textMuted),
            children: [
              TextSpan(text: t.views.calendarFinishFirst(title: blockerTitle)),
              if (progress != null)
                TextSpan(
                  text: ' · $progress',
                  style: TextStyle(color: tokens.textMuted.withAlpha(153)),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      } else {
        return Text(
          _backlogTypeLabel(item.type, t),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: tokens.textMuted),
        );
      }
    }
  }

  String _formatEventsCount(int count, Translations t) =>
      t.views.calendarEventsCount(count: count);

  String? _formatItemProgress(
    CalendarItemDto item,
    Locale locale,
    Translations t,
  ) {
    if (item.currentProgress == null) return null;
    final format = NumberFormat.decimalPattern(locale.wire);
    final cur = format.format(item.currentProgress);
    final unit = item.type == 'manga'
        ? t.views.calendarChapterUnit
        : (item.type == 'tvshow' || item.isAnime == true)
        ? t.views.calendarSeriesUnit
        : (item.type == 'book')
        ? t.views.calendarPageUnit
        : '';

    if (item.totalCount != null && item.totalCount! > 0) {
      if (item.currentProgress! > item.totalCount!) {
        return unit.isNotEmpty ? '$cur $unit' : cur;
      }
      final tot = format.format(item.totalCount);
      return unit.isNotEmpty ? '$cur / $tot $unit' : '$cur / $tot';
    }
    return unit.isNotEmpty ? '$cur / — $unit' : '$cur / —';
  }

  String _formatEventShortLabel(CalendarItemDto item, Translations t) {
    if (item.kind == CalendarEventKind.release) {
      return t.views.calendarRelease;
    }
    if (item.kind == CalendarEventKind.airDate) {
      return item.details ??
          (item.seasonNumber != null && item.episodeNumber != null
              ? 'S${item.seasonNumber} E${item.episodeNumber}'
              : t.views.calendarEpisodeShort);
    }
    final days = _refreshInterval(item);
    return t.views.calendarEveryDays(days: days);
  }

  int _refreshInterval(CalendarItemDto item) {
    final match = RegExp(r'\d+').firstMatch(item.details ?? '');
    return int.tryParse(match?.group(0) ?? '') ?? 7;
  }

  List<({String date, int dayOfMonth, bool inMonth})> _computeGridCells() {
    final first = DateTime(_viewYear, _viewMonthIndex + 1, 1);
    final mondayOffset = (first.weekday - 1) % 7;
    final start = DateTime(_viewYear, _viewMonthIndex + 1, 1 - mondayOffset);

    final lastOfMonth = DateTime(_viewYear, _viewMonthIndex + 2, 0);
    final lastMondayOffset = (lastOfMonth.weekday - 1) % 7;
    final daysToSunday = (6 - lastMondayOffset) % 7;
    final totalDays = lastOfMonth.day + mondayOffset + daysToSunday;
    final cells = <({String date, int dayOfMonth, bool inMonth})>[];
    for (var i = 0; i < totalDays; i++) {
      final date = DateTime(start.year, start.month, start.day + i);
      cells.add((
        date: DateFormat('yyyy-MM-dd').format(date),
        dayOfMonth: date.day,
        inMonth: date.month == (_viewMonthIndex + 1),
      ));
    }
    return cells;
  }

  List<BacklogDeadlineDto> get _uniqueBacklogItems {
    final byMedia = <String, BacklogDeadlineDto>{};
    for (final item in _backlogItems) {
      final prev = byMedia[item.mediaId];
      if (prev == null || _isEarlierBacklog(item, prev)) {
        byMedia[item.mediaId] = item;
      }
    }
    final list = byMedia.values.toList()
      ..sort((a, b) {
        final daysCmp = a.daysLeft.compareTo(b.daysLeft);
        if (daysCmp != 0) return daysCmp;
        return a.deadlineDate.compareTo(b.deadlineDate);
      });
    return list;
  }

  bool _isEarlierBacklog(BacklogDeadlineDto a, BacklogDeadlineDto b) {
    if (a.daysLeft != b.daysLeft) return a.daysLeft < b.daysLeft;
    final dateCmp = a.deadlineDate.compareTo(b.deadlineDate);
    if (dateCmp != 0) return dateCmp < 0;
    final aSeason = a.seasonNumber ?? 0;
    final bSeason = b.seasonNumber ?? 0;
    if (aSeason != bSeason) return aSeason < bSeason;
    return (a.episodeNumber ?? 0) < (b.episodeNumber ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final tokens = Theme.of(context).extension<TsundokuTheme>()!;
    final controls = _buildControlPanel(t, locale, tokens);
    final Widget content;
    if (_isLoading) {
      content = _buildLoadingSkeleton(tokens);
    } else if (_loadError != null) {
      content = _buildErrorBox(t, locale, tokens);
    } else if (_mode == 'grid') {
      content = _buildGridMode(t, locale, tokens);
    } else if (_visibleDays.isEmpty) {
      content = _buildEmptyBox(t, tokens);
    } else {
      content = _buildFeedMode(t, locale, tokens);
    }

    if (_mode == 'grid') {
      return Padding(
        padding: widget.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            controls,
            Expanded(child: content),
          ],
        ),
      );
    }

    final backlogItems = _uniqueBacklogItems;
    return SingleChildScrollView(
      key: const ValueKey('scroll-calendar'),
      controller: widget.feedScrollController,
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          if (_deadlinesFailed)
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  t.calendarFlow.deadlinesFailed,
                  style: TextStyle(color: tokens.warningText),
                ),
                TextButton.icon(
                  onPressed: _loadBacklogDeadlines,
                  icon: const Icon(LucideIcons.refreshCw, size: 15),
                  label: Text(t.common.retry),
                ),
              ],
            ),
          if (backlogItems.isNotEmpty)
            _buildBacklogSection(backlogItems, t, locale, tokens),
          controls,
          content,
        ],
      ),
    );
  }

  // ── Backlog Deadlines Section ─────────────────────────────────────────────
  Widget _buildBacklogSection(
    List<BacklogDeadlineDto> backlogItems,
    Translations t,
    Locale locale,
    TsundokuTheme tokens,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(LucideIcons.clock3, size: 16, color: tokens.accentSoft),
              const SizedBox(width: 8),
              Text(
                t.views.backlogTitle,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: tokens.textPrimary,
                ),
              ),
              Text(
                ' · ${t.views.backlogSubtitle}',
                style: TextStyle(fontSize: 12, color: tokens.textMuted),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: tokens.bgCard,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Text(
                  backlogItems.length.toString(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: tokens.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount =
                  constraints.maxWidth >=
                      1536 // 2xl:grid-cols-3
                  ? 3
                  : constraints.maxWidth >=
                        1024 // lg:grid-cols-2
                  ? 2
                  : 1;

              final cellWidth =
                  (constraints.maxWidth - 8 * (crossAxisCount - 1)) /
                  crossAxisCount;
              final scaler = MediaQuery.textScalerOf(context);
              final minHeight = math.max(
                80.0,
                32.0 + 1.5 * (scaler.scale(14) + scaler.scale(11)),
              );
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: backlogItems.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: math.max(minHeight, cellWidth / 3.8),
                ),
                itemBuilder: (context, index) {
                  final item = backlogItems[index];
                  return InkWell(
                    onTap: () => widget.onOpenMedia?.call(item.mediaId),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: tokens.bgCard,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withAlpha(15)),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 40,
                              height: 60,
                              child:
                                  item.coverUrl != null &&
                                      !_brokenCovers.contains(item.coverUrl)
                                  ? TsundokuImage(
                                      src: item.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (
                                        context,
                                        error,
                                        stackTrace,
                                      ) => const MediaCoverPlaceholder(),
                                      placeholder:
                                          const MediaCoverPlaceholder(),
                                    )
                                  : const MediaCoverPlaceholder(),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFBBF24)
                                            .withAlpha(38),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: const Color(0xFFFBBF24)
                                              .withAlpha(76),
                                        ),
                                      ),
                                      child: Text(
                                        _formatDaysLeft(item.daysLeft, t),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFFCD34D),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                _buildBacklogSubtitle(item, t, locale, tokens),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  // ── Control Panel ─────────────────────────────────────────────────────────
  Widget _buildControlPanel(
    Translations t,
    Locale locale,
    TsundokuTheme tokens,
  ) {
    final categoryOptions = [
      PopoverOption(value: 'all', label: t.views.calendarFilterAllCategories),
      PopoverOption(value: 'manga', label: t.types.manga),
      PopoverOption(value: 'anime', label: t.navigation.anime),
      PopoverOption(value: 'tvshow', label: t.types.tvshow),
      PopoverOption(value: 'movie', label: t.types.movie),
      PopoverOption(value: 'game', label: t.types.game),
      PopoverOption(value: 'book', label: t.types.book),
    ];

    final eventKindOptions = [
      PopoverOption(value: 'all', label: t.views.calendarFilterAllEvents),
      PopoverOption(
        value: 'no_auto_refresh',
        label: t.views.calendarFilterNoAutoRefresh,
      ),
      PopoverOption(
        value: 'auto_refresh',
        label: t.views.calendarFilterOnlyAutoRefresh,
      ),
      PopoverOption(
        value: 'air_date',
        label: t.views.calendarFilterOnlyAirDate,
      ),
      PopoverOption(value: 'release', label: t.views.calendarFilterOnlyRelease),
    ];

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          // Left: Month Navigation + Category + Event Filter + Reset
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              // Month navigation
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tokens.bgCard,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white.withAlpha(20)),
                    ),
                    child: IconButton(
                      onPressed: () => _shiftMonth(-1),
                      icon: const Icon(LucideIcons.chevronLeft, size: 17),
                      tooltip: t.views.calendarPrevMonth,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    height: 36,
                    child: TextButton(
                      onPressed: _goToday,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        _monthLabel(locale),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tokens.bgCard,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white.withAlpha(20)),
                    ),
                    child: IconButton(
                      onPressed: () => _shiftMonth(1),
                      icon: const Icon(LucideIcons.chevronRight, size: 17),
                      tooltip: t.views.calendarNextMonth,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),

              // Category select
              TsundokuSelect<String>(
                id: 'calendar-category',
                options: categoryOptions,
                value: _typeFilter,
                onChange: (v) => setState(() => _typeFilter = v),
                width: 160,
                height: 36,
              ),

              // Event kind select
              TsundokuSelect<String>(
                id: 'calendar-kind',
                options: eventKindOptions,
                value: _kindFilter,
                onChange: (v) => setState(() => _kindFilter = v),
                width: 175,
                height: 36,
              ),

              // Reset filters
              if (_hasActiveFilters)
                InkWell(
                  onTap: _resetFilters,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: tokens.bgSurface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white.withAlpha(26)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.rotateCcw, size: 13),
                        const SizedBox(width: 6),
                        Text(
                          t.views.calendarReset,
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

          // Right: ICS Export + Cell Mode (if grid) + View Mode
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              // Export ICS
              ElevatedButton.icon(
                onPressed: _isExportingIcs ? null : _handleExportIcs,
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.bgCard,
                  foregroundColor: tokens.textPrimary,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: Colors.white.withAlpha(20)),
                  ),
                ),
                icon: const Icon(LucideIcons.download, size: 15),
                label: Text(
                  t.views.calendarExportIcs,
                  style: const TextStyle(fontSize: 12),
                ),
              ),

              // Cell Mode toggle (Posters / Icons)
              if (_mode == 'grid')
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: tokens.bgCard,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white.withAlpha(20)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _IconToggleOption(
                        active: _cellMode == 'posters',
                        icon: LucideIcons.image,
                        label: t.views.calendarCellModePosters,
                        onTap: () => _setCellMode('posters'),
                        tokens: tokens,
                      ),
                      _IconToggleOption(
                        active: _cellMode == 'icons',
                        icon: LucideIcons.layers,
                        label: t.views.calendarCellModeIcons,
                        onTap: () => _setCellMode('icons'),
                        tokens: tokens,
                      ),
                    ],
                  ),
                ),

              // View Mode toggle (Grid / Feed)
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: tokens.bgCard,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white.withAlpha(20)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _IconToggleOption(
                      active: _mode == 'grid',
                      icon: LucideIcons.layoutGrid,
                      label: t.views.calendarViewMonth,
                      onTap: () => _setMode('grid'),
                      tokens: tokens,
                    ),
                    _IconToggleOption(
                      active: _mode == 'feed',
                      icon: LucideIcons.list,
                      label: t.views.calendarViewFeed,
                      onTap: () => _setMode('feed'),
                      tokens: tokens,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Feed Mode ─────────────────────────────────────────────────────────────
  Widget _buildFeedMode(Translations t, Locale locale, TsundokuTheme tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _visibleDays.map((entry) {
        final date = entry.key;
        final items = entry.value;

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header of day
              Row(
                children: [
                  Text(
                    _dayHeading(date, locale),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (date == _todayStr)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        t.views.calendarToday,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    )
                  else if (date == _tomorrowStr)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accent.withAlpha(26),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: tokens.accent.withAlpha(76)),
                      ),
                      child: Text(
                        t.views.calendarTomorrow,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: tokens.accentSoft,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    '· ${_formatEventsCount(items.length, t)}',
                    style: TextStyle(fontSize: 12, color: tokens.textMuted),
                  ),
                  const Spacer(),
                  if (_selectedDay != null)
                    TextButton(
                      onPressed: () => setState(() => _selectedDay = null),
                      child: Text('✕ ${t.views.calendarAllDays}'),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Cards grid (compact horizontal cards: 2–3 per row on desktop)
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final crossAxisCount = width >= 1150
                      ? 3
                      : width >= 700
                      ? 2
                      : 1;

                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: items.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 98,
                    ),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return _FeedCard(
                        item: item,
                        typeAndProgress:
                            '${_typeLabel(item, t)}${_formatItemProgress(item, locale, t) != null ? ' · ${_formatItemProgress(item, locale, t)}' : ''}',
                        eventLabel: _formatEventShortLabel(item, t),
                        kindLabel: item.kind == CalendarEventKind.autoRefresh
                            ? t.views.calendarKindCheck
                            : item.kind == CalendarEventKind.airDate
                            ? t.views.calendarKindEpisode
                            : t.views.calendarKindEvent,
                        isChecking: _checkingIds.contains(item.mediaId),
                        onCheckNow: () => _checkNow(item),
                        onOpenMedia: () =>
                            widget.onOpenMedia?.call(item.mediaId),
                        tokens: tokens,
                      );
                    },
                  );
                },
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  // ── Grid Mode ─────────────────────────────────────────────────────────────
  Widget _buildGridMode(Translations t, Locale locale, TsundokuTheme tokens) {
    final cells = _computeGridCells();
    final weekdays = _weekdays(locale);
    final itemsByDate = _itemsByDate;
    final selectedItems = _selectedDay != null
        ? (itemsByDate[_selectedDay!] ?? const <CalendarItemDto>[])
        : const <CalendarItemDto>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        const columns = 7;
        final gap = math.min(16.0, constraints.maxHeight);
        final isDesktop = constraints.maxWidth >= 760;
        final calendarHeight = isDesktop
            ? constraints.maxHeight
            : math.max(0.0, constraints.maxHeight - gap) * .55;
        final weekdayHeight = math.min(32.0, calendarHeight / 5);
        final weeks = cells.length ~/ columns;
        final gridHeight = calendarHeight - weekdayHeight;
        final rowGap = math.min(6.0, gridHeight / (weeks * 8));
        final cellHeight = math.min(
          136.0,
          (gridHeight - rowGap * (weeks - 1)) / weeks,
        );
        final cellPadding = cellHeight >= 34 ? 5.0 : 1.0;
        final dateHeight = (cellHeight - 2 * cellPadding - 4)
            .clamp(0.0, 20.0)
            .toDouble();
        final previewCount = cellHeight >= 136 ? 2 : (cellHeight >= 84 ? 1 : 0);

        Widget buildCell(int index) {
          final cell = cells[index];
          final cellItems = itemsByDate[cell.date] ?? const [];
          final isSelected = _selectedDay == cell.date;
          final isToday = cell.date == _todayStr;

          if (!cell.inMonth) {
            return Container(
              padding: EdgeInsets.all(cellPadding),
              decoration: BoxDecoration(
                color: const Color(0xFF12151C).withAlpha(51),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white.withAlpha(8)),
              ),
              child: Text(
                cell.dayOfMonth.toString(),
                style: TextStyle(
                  fontSize: 11,
                  color: tokens.textMuted.withAlpha(102),
                ),
              ),
            );
          }

          final visibleItems = cellItems.take(previewCount).toList();
          final remaining = cellItems.length - visibleItems.length;
          final dayNumber = Text(
            cell.dayOfMonth.toString(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: isToday ? FontWeight.bold : FontWeight.w600,
              color: isToday
                  ? Colors.white
                  : isSelected
                  ? tokens.accentSoft
                  : tokens.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          );

          return InkWell(
            key: ValueKey('calendar-day-${cell.date}'),
            onTap: () => setState(() => _selectedDay = cell.date),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: EdgeInsets.all(cellPadding),
              decoration: BoxDecoration(
                color: isSelected
                    ? tokens.accent.withAlpha(26)
                    : cellItems.isNotEmpty
                    ? Colors.white.withAlpha(8)
                    : const Color(0xFF12151C).withAlpha(102),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isSelected
                      ? tokens.accent.withAlpha(153)
                      : cellItems.isNotEmpty
                      ? Colors.white.withAlpha(26)
                      : Colors.white.withAlpha(10),
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top row of cell: Day number + overflow count
                  SizedBox(
                    height: dateHeight,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: isToday
                                ? Container(
                                    width: 20,
                                    height: 20,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: tokens.accent,
                                      shape: BoxShape.circle,
                                    ),
                                    child: dayNumber,
                                  )
                                : dayNumber,
                          ),
                        ),
                        if (remaining > 0)
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerEnd,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.accent.withAlpha(38),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '+$remaining',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: tokens.accentSoft,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (visibleItems.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    for (var i = 0; i < visibleItems.length; i++) ...[
                      if (i > 0) const SizedBox(height: 4),
                      _buildGridEventTile(visibleItems[i], t, tokens),
                    ],
                  ],
                ],
              ),
            ),
          );
        }

        final calendarSection = Column(
          key: const ValueKey('calendar-month-grid'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Weekday headers
            SizedBox(
              height: weekdayHeight,
              child: Row(
                spacing: 6,
                children: [
                  for (final day in weekdays)
                    Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            day.toUpperCase(),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: tokens.textMuted,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            for (var week = 0; week < weeks; week++) ...[
              if (week > 0) SizedBox(height: rowGap),
              SizedBox(
                height: cellHeight,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    for (var day = 0; day < columns; day++)
                      Expanded(child: buildCell(week * columns + day)),
                  ],
                ),
              ),
            ],
          ],
        );

        final selectedDayPanel = Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withAlpha(18)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_selectedDay != null) ...[
                // Day panel header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _dayHeading(_selectedDay!, locale),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            selectedItems.isEmpty
                                ? t.views.calendarNoEvents
                                : _formatEventsCount(selectedItems.length, t),
                            style: TextStyle(
                              fontSize: 12,
                              color: tokens.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_selectedDay == _todayStr)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          t.views.calendarToday,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      )
                    else if (_selectedDay == _tomorrowStr)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accent.withAlpha(26),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: tokens.accent.withAlpha(76),
                          ),
                        ),
                        child: Text(
                          t.views.calendarTomorrow,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: tokens.accentSoft,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // Grouped items
                Expanded(
                  child: selectedItems.isEmpty
                      ? Center(
                          child: Text(
                            t.views.calendarNoEventsOnDate,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: tokens.textMuted,
                            ),
                          ),
                        )
                      : Scrollbar(
                          key: const ValueKey('calendar-day-events'),
                          controller: _dayScrollController,
                          thickness: 4,
                          radius: const Radius.circular(4),
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context)
                                .copyWith(scrollbars: false),
                            child: TsundokuSmoothScrollView(
                              key: ValueKey(_selectedDay),
                              controller: _dayScrollController,
                              padding: const EdgeInsetsDirectional.only(
                                end: 12,
                              ),
                              child: _buildGroupedDayItems(
                                selectedItems,
                                t,
                                locale,
                                tokens,
                              ),
                            ),
                          ),
                        ),
                ),
              ] else
                Center(
                  child: Text(
                    t.views.calendarSelectDay,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: tokens.textMuted),
                  ),
                ),
            ],
          ),
        );

        if (isDesktop) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 20,
            children: [
              Expanded(child: calendarSection),
              SizedBox(
                width: math.min(340.0, constraints.maxWidth * .42),
                child: selectedDayPanel,
              ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            SizedBox(height: calendarHeight, child: calendarSection),
            Expanded(child: selectedDayPanel),
          ],
        );
      },
    );
  }

  Widget _buildGroupedDayItems(
    List<CalendarItemDto> items,
    Translations t,
    Locale locale,
    TsundokuTheme tokens,
  ) {
    final releases = items
        .where((i) => i.kind == CalendarEventKind.release)
        .toList();
    final airDates = items
        .where((i) => i.kind == CalendarEventKind.airDate)
        .toList();
    final autoRefresh = <int, List<CalendarItemDto>>{};
    for (final item in items.where(
      (i) => i.kind == CalendarEventKind.autoRefresh,
    )) {
      autoRefresh.putIfAbsent(_refreshInterval(item), () => []).add(item);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (releases.isNotEmpty) ...[
          _buildGroupHeader(
            LucideIcons.sparkles,
            t.views.calendarFilterOnlyRelease,
            releases.length,
            const Color(0xFFFBBF24),
          ),
          const SizedBox(height: 8),
          for (final item in releases) ...[
            _buildItemCard(item, t, locale, tokens),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 12),
        ],
        if (airDates.isNotEmpty) ...[
          _buildGroupHeader(
            LucideIcons.play,
            t.views.calendarFilterOnlyAirDate,
            airDates.length,
            const Color(0xFF34D399),
          ),
          const SizedBox(height: 8),
          for (final item in airDates) ...[
            _buildItemCard(item, t, locale, tokens),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 12),
        ],
        for (final interval in autoRefresh.keys.toList()..sort()) ...[
          _buildGroupHeader(
            LucideIcons.refreshCw,
            '${t.views.calendarFilterOnlyAutoRefresh} · ${_formatEventShortLabel(autoRefresh[interval]!.first, t)}',
            autoRefresh[interval]!.length,
            const Color(0xFF818CF8),
          ),
          const SizedBox(height: 8),
          for (final item in autoRefresh[interval]!) ...[
            _buildItemCard(item, t, locale, tokens),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }

  Widget _buildGroupHeader(
    IconData icon,
    String title,
    int count,
    Color color,
  ) {
    return Row(
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 6),
        Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: color,
            letterSpacing: 0.5,
          ),
        ),
        const Spacer(),
        Text(
          count.toString(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Colors.white70,
          ),
        ),
      ],
    );
  }

  Widget _buildItemCard(
    CalendarItemDto item,
    Translations t,
    Locale locale,
    TsundokuTheme tokens,
  ) {
    final typeAndProgress =
        '${_typeLabel(item, t)}${_formatItemProgress(item, locale, t) != null ? ' · ${_formatItemProgress(item, locale, t)}' : ''}';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.bgCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withAlpha(15)),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: () => widget.onOpenMedia?.call(item.mediaId),
            borderRadius: BorderRadius.circular(6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 48,
                height: 72,
                child:
                    item.coverUrl != null &&
                        !_brokenCovers.contains(item.coverUrl)
                    ? TsundokuImage(
                        src: item.coverUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const MediaCoverPlaceholder(),
                        placeholder: const MediaCoverPlaceholder(),
                      )
                    : const MediaCoverPlaceholder(),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => widget.onOpenMedia?.call(item.mediaId),
                  child: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  typeAndProgress,
                  style: TextStyle(fontSize: 12, color: tokens.textMuted),
                ),
                if (item.details != null && item.details!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.details!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: tokens.textMuted.withAlpha(204),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (item.kind == CalendarEventKind.autoRefresh)
            IconButton(
              onPressed: _checkingIds.contains(item.mediaId)
                  ? null
                  : () => _checkNow(item),
              icon: _checkingIds.contains(item.mediaId)
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.refreshCw, size: 15),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: item.kind == CalendarEventKind.airDate
                    ? const Color(0xFF34D399).withAlpha(26)
                    : const Color(0xFFFBBF24).withAlpha(26),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: item.kind == CalendarEventKind.airDate
                      ? const Color(0xFF34D399).withAlpha(76)
                      : const Color(0xFFFBBF24).withAlpha(76),
                ),
              ),
              child: Text(
                _kindLabel(item.kind, t),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: item.kind == CalendarEventKind.airDate
                      ? const Color(0xFF34D399)
                      : const Color(0xFFFCD34D),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMiniIcon(CalendarItemDto item) {
    IconData icon;
    Color color;

    if (item.isAnime == true || item.type == 'anime') {
      icon = LucideIcons.clapperboard;
      color = const Color(0xFFC084FC);
    } else {
      switch (item.type) {
        case 'manga':
          icon = LucideIcons.library;
          color = const Color(0xFF34D399);
          break;
        case 'tvshow':
          icon = LucideIcons.tv;
          color = const Color(0xFF38BDF8);
          break;
        case 'movie':
          icon = LucideIcons.film;
          color = const Color(0xFFFBBF24);
          break;
        case 'game':
          icon = LucideIcons.gamepad2;
          color = const Color(0xFF818CF8);
          break;
        case 'book':
          icon = LucideIcons.bookOpen;
          color = const Color(0xFFFB7185);
          break;
        default:
          icon = LucideIcons.sparkles;
          color = const Color(0xFF94A3B8);
      }
    }

    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(76)),
      ),
      child: Icon(icon, size: 13, color: color),
    );
  }

  Color _eventAccentColor(CalendarItemDto item) {
    if (item.kind == CalendarEventKind.autoRefresh) {
      return const Color(0xFFA5B4FC);
    }
    if (item.kind == CalendarEventKind.airDate) {
      return const Color(0xFF34D399);
    }
    return const Color(0xFFFCD34D);
  }

  String _gridEventSubtitle(CalendarItemDto item, Translations t) {
    if (item.kind == CalendarEventKind.airDate &&
        item.seasonNumber != null &&
        item.episodeNumber != null) {
      return 'S${item.seasonNumber}E${item.episodeNumber}';
    }
    return _formatEventShortLabel(item, t);
  }

  Widget _buildGridEventTile(
    CalendarItemDto item,
    Translations t,
    TsundokuTheme tokens,
  ) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: tokens.bgCard,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white.withAlpha(15)),
      ),
      child: Row(
        children: [
          if (_cellMode == 'icons')
            SizedBox(
              width: 28,
              height: 40,
              child: Center(child: _buildMiniIcon(item)),
            )
          else
            _buildMiniPoster(item),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _gridEventSubtitle(item, t),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _eventAccentColor(item),
                    height: 1.1,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniPoster(CalendarItemDto item) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: 28,
        height: 40,
        child: item.coverUrl != null && !_brokenCovers.contains(item.coverUrl)
            ? TsundokuImage(
                src: item.coverUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const MediaCoverPlaceholder(),
                placeholder: const MediaCoverPlaceholder(),
              )
            : const MediaCoverPlaceholder(),
      ),
    );
  }

  Widget _buildLoadingSkeleton(TsundokuTheme tokens) {
    final card = Container(
      margin: const EdgeInsets.only(bottom: 16),
      height: 96,
      decoration: BoxDecoration(
        color: tokens.bgCard,
        borderRadius: BorderRadius.circular(12),
      ),
    );
    return Column(
      children: [
        for (var i = 0; i < 4; i++)
          if (_mode == 'grid') Flexible(child: card) else card,
      ],
    );
  }

  Widget _buildErrorBox(Translations t, Locale locale, TsundokuTheme tokens) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFFB7185).withAlpha(13),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Column(
          children: [
            Text(
              errorMessage(_loadError!, locale),
              style: const TextStyle(fontSize: 14, color: Color(0xFFFECDD3)),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _loadSchedule,
              style: ElevatedButton.styleFrom(
                backgroundColor: tokens.accent,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(LucideIcons.refreshCw, size: 15),
              label: Text(t.common.retry),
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
              t.views.calendarEmptyTitle,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              t.views.calendarEmptyHint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: tokens.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Feed Card ────────────────────────────────────────────────────────────────
class _FeedCard extends StatelessWidget {
  final CalendarItemDto item;
  final String typeAndProgress;
  final String eventLabel;
  final String kindLabel;
  final bool isChecking;
  final VoidCallback onCheckNow;
  final VoidCallback onOpenMedia;
  final TsundokuTheme tokens;

  const _FeedCard({
    required this.item,
    required this.typeAndProgress,
    required this.eventLabel,
    required this.kindLabel,
    required this.isChecking,
    required this.onCheckNow,
    required this.onOpenMedia,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    final badgeColor = item.kind == CalendarEventKind.autoRefresh
        ? const Color(0xFFA5B4FC)
        : item.kind == CalendarEventKind.airDate
        ? const Color(0xFF34D399)
        : const Color(0xFFFCD34D);

    return InkWell(
      onTap: onOpenMedia,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: tokens.bgCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Left: crisp 56x80 poster
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 56,
                height: 80,
                child: item.coverUrl != null && item.coverUrl!.isNotEmpty
                    ? TsundokuImage(
                        src: item.coverUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const MediaCoverPlaceholder(),
                        placeholder: const MediaCoverPlaceholder(),
                      )
                    : const MediaCoverPlaceholder(),
              ),
            ),
            const SizedBox(width: 12),

            // Right: title, type/progress, badge, optional quick-refresh
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      if (item.kind == CalendarEventKind.autoRefresh) ...[
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: IconButton(
                            onPressed: isChecking ? null : onCheckNow,
                            padding: EdgeInsets.zero,
                            iconSize: 14,
                            icon: isChecking
                                ? const SizedBox(
                                    width: 13,
                                    height: 13,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    LucideIcons.refreshCw,
                                    color: Color(0xFFA5B4FC),
                                  ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    typeAndProgress,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: tokens.textMuted),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withAlpha(26),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: badgeColor.withAlpha(76)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (item.kind != CalendarEventKind.release) ...[
                          Text(
                            kindLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: badgeColor.withAlpha(217),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            eventLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: badgeColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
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
  }
}

// ── Icon Toggle Option ───────────────────────────────────────────────────────
class _IconToggleOption extends StatelessWidget {
  final bool active;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final TsundokuTheme tokens;

  const _IconToggleOption({
    required this.active,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? tokens.accent.withAlpha(38) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? tokens.accentSoft : tokens.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? tokens.accentSoft : tokens.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
