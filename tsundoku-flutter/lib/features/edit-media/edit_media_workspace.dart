///
/// Fullscreen editor with floating windows on desktop and a scrolling stack on mobile. Both layouts use the regular media form's API payloads.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/entities/media/model/cover_url.dart';
import 'package:tsundoku_flutter/features/change-status/status_controller.dart';
import 'package:tsundoku_flutter/features/edit-media/alt_titles_module.dart';
import 'package:tsundoku_flutter/features/edit-media/base_media_module.dart';
import 'package:tsundoku_flutter/features/edit-media/category_fields_module.dart';
import 'package:tsundoku_flutter/features/edit-media/images_module.dart';
import 'package:tsundoku_flutter/features/edit-media/module_types.dart';
import 'package:tsundoku_flutter/features/edit-media/notes_module.dart';
import 'package:tsundoku_flutter/features/edit-media/quotes_module.dart';
import 'package:tsundoku_flutter/features/edit-media/workspace_layout.dart';
import 'package:tsundoku_flutter/features/edit-media/workspace_threads.dart';
import 'package:tsundoku_flutter/features/edit-media/workspace_window.dart';
import 'package:tsundoku_flutter/features/prefetch-details/media_detail_prefetch.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_scroll.dart';
import 'package:tsundoku_flutter/shared/ui/media_cover_placeholder.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';

class EditMediaWorkspace extends ConsumerStatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final void Function(MediaItem media) onCreated;
  final MediaItem? editingItem;

  const EditMediaWorkspace({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.onCreated,
    required this.editingItem,
  });

  @override
  ConsumerState<EditMediaWorkspace> createState() => EditMediaWorkspaceState();
}

class EditMediaWorkspaceState extends ConsumerState<EditMediaWorkspace>
    with TickerProviderStateMixin, ServerDataState<EditMediaWorkspace> {
  // -------------------------------------------------------------------------
  // The workspace owns field state and passes it into reusable modules.
  // -------------------------------------------------------------------------
  String _type = 'game'; // CreateType = MediaType wire
  String _title = '';
  String _coverUrl = '';
  String _notes = '';
  String _score = '';
  String _startedAt = '';
  String _finishedAt = '';
  MediaStatus _status = MediaStatus.planned;
  List<String> _altTitles = <String>[];
  List<QuoteDraft> _quotes = <QuoteDraft>[];
  List<MediaCoverItem> _covers = <MediaCoverItem>[];
  CategoryDraft _category = CategoryDraft.empty();
  int _editorGeneration = 0;
  MediaDetail? _loadedDetail;
  bool _detailFailed = false;
  bool get _ready => widget.editingItem == null || _loadedDetail != null;
  bool _submitting = false;
  bool get isSubmitting => _submitting;
  Object? _submitError;
  String _validationError = '';
  bool _quotesDirty = false;
  final _titleFocus = FocusNode();
  final _tags = TextEditingController();

  // -------------------------------------------------------------------------
  // -------------------------------------------------------------------------
  bool get _isDesktop =>
      MediaQuery.sizeOf(context).width >= 1024; // (min-width: 1024px)

  late WorkspaceLayout _layout;
  Size? _layoutViewport;
  int _layoutLoadGeneration = 0;
  final Map<String, double> _zMap = <String, double>{
    'cover': 1,
    'main': 2,
    'alt': 2,
    'notes': 2,
    'quotes': 2,
    'images': 2,
  };
  double _topZ = 10;
  String? _hoveredId;
  String? _draggingId;
  final Map<String, bool> _collapsedMap = <String, bool>{
    'main': false,
    'alt': false,
    'notes': false,
    'quotes': false,
    'images': false,
  };

  @override
  void initState() {
    super.initState();
    _loadEditableItem();
  }

  void _loadEditableItem() {
    ++_editorGeneration;
    _quotesDirty = false;
    _loadedDetail = null;
    _tags.clear();
    _detailFailed = false;
    _submitting = false;
    final item = widget.editingItem;
    if (!widget.isOpen || item == null) return;
    _applyEditableFields(item);
    unawaited(_loadDetail(item));
  }

  bool _isCurrent(int generation) =>
      isCurrentServerData && widget.isOpen && generation == _editorGeneration;

  Future<void> _loadDetail(MediaItem item) async {
    if (!isCurrentServerData) return;
    final generation = _editorGeneration;
    final cache = ref.read(mediaDetailCacheProvider);
    try {
      final detail = await loadMediaDetail(
        cache,
        ref.read(apiClientProvider),
        item.id,
      );
      if (!_isCurrent(generation)) return;
      final current = identical(cache.peek(item.id), detail);
      if (!current || detail.id != item.id || detail.type != item.type) {
        if (current) cache.invalidate(item.id);
        setState(() => _detailFailed = true);
        return;
      }
      _applyEditableFields(detail, initial: item);
      _loadedDetail = detail;
      _tags.text = detail.tags?.join(_tagsByLine ? '\n' : ', ') ?? '';
    } catch (_) {
      if (_isCurrent(generation)) setState(() => _detailFailed = true);
    }
  }

  Ticker? _threadTicker;
  final Map<String, ThreadSpring> _springs = <String, ThreadSpring>{};
  final ThreadsNotifier _threadsNotifier = ThreadsNotifier();

  @override
  void dispose() {
    _threadTicker?.dispose();
    _threadsNotifier.dispose();
    _titleFocus.dispose();
    _tags.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncWorkspaceLayout();
    _syncThreadLoop();
  }

  @override
  void didUpdateWidget(covariant EditMediaWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.isOpen &&
        (!oldWidget.isOpen ||
            oldWidget.editingItem?.id != widget.editingItem?.id)) {
      _submitError = null;
      _validationError = '';
      _loadEditableItem();
    }
    _syncWorkspaceLayout();
    _syncThreadLoop();
  }

  void _syncWorkspaceLayout() {
    if (!widget.isOpen) {
      _layoutViewport = null;
      ++_layoutLoadGeneration;
      return;
    }
    final size = MediaQuery.sizeOf(context);
    if (size.width < 1024) return;
    final previous = _layoutViewport;
    if (previous == size) return;
    _layoutViewport = size;
    if (previous == null) {
      _layout = defaultLayout(size.width, size.height);
      final generation = ++_layoutLoadGeneration;
      unawaited(
        loadLayout(size.width, size.height).then((stored) {
          final current = _layoutViewport;
          if (!mounted ||
              generation != _layoutLoadGeneration ||
              current == null ||
              _usesDefaultLayout(stored, size)) {
            return;
          }
          setState(() => _layout = _clampLayout(stored, current));
          _recomputeThreadPaths();
        }),
      );
    } else {
      _layout = _usesDefaultLayout(_layout, previous)
          ? defaultLayout(size.width, size.height)
          : _clampLayout(_layout, size);
      _recomputeThreadPaths();
    }
  }

  bool _usesDefaultLayout(WorkspaceLayout layout, Size size) {
    final defaults = defaultLayout(size.width, size.height);
    return layout.cover == defaults.cover &&
        mapEquals(layout.windows, defaults.windows);
  }

  WorkspaceLayout _clampLayout(WorkspaceLayout layout, Size size) =>
      WorkspaceLayout(
        cover: clampPoint(layout.cover, size.width, size.height),
        windows: {
          for (final entry in layout.windows.entries)
            entry.key: clampWindowRect(
              entry.value,
              entry.key,
              size.width,
              size.height,
            ),
        },
      );

  void _syncThreadLoop() {
    // Animate the threads only while the desktop editor is open.
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    if (widget.isOpen && desktop) {
      _startThreadLoop();
    } else {
      _threadTicker?.dispose();
      _threadTicker = null;
      if (!widget.isOpen && (_draggingId != null || _hoveredId != null)) {
        setState(() {
          _draggingId = null;
          _hoveredId = null;
        });
      }
    }
  }

  void _recomputeThreadPaths() {
    if (_springs.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch.toDouble();
    for (final thread in _kThreads) {
      final spring = _springs[thread.key];
      if (spring == null) continue;
      final target = nearestFaceAnchors(
        _nodeRect(thread.from),
        _nodeRect(thread.to),
      );
      _threadsNotifier.setPath(thread.key, spring.step(target, now, 1.0));
    }
  }

  void _startThreadLoop() {
    if (_threadTicker != null) return;
    final ticker = createTicker(_onTick);
    _threadTicker = ticker;
    // Give each spring a distinct phase and step it immediately for the first frame.
    _springs.clear();
    final now = DateTime.now().millisecondsSinceEpoch.toDouble();
    for (var index = 0; index < _kThreads.length; index++) {
      final thread = _kThreads[index];
      final target = nearestFaceAnchors(
        _nodeRect(thread.from),
        _nodeRect(thread.to),
      );
      final spring = ThreadSpring(target, (index * 1.3 * 100).round());
      _springs[thread.key] = spring;
      _threadsNotifier.setPath(thread.key, spring.step(target, now, 1.0));
    }
    ticker.start();
  }

  static const List<({String key, String from, String to})> _kThreads =
      <({String key, String from, String to})>[
        (key: 'cover-main', from: 'cover', to: 'main'),
        (key: 'cover-notes', from: 'cover', to: 'notes'),
        (key: 'cover-quotes', from: 'cover', to: 'quotes'),
        (key: 'cover-images', from: 'cover', to: 'images'),
        (key: 'main-alt', from: 'main', to: 'alt'),
      ];

  ThreadRect _nodeRect(String id) {
    if (id == 'cover') {
      return ThreadRect(
        x: _layout.cover.x,
        y: _layout.cover.y,
        w: kCoverSize.w,
        h: kCoverSize.h,
      );
    }
    final rect = _layout.windows[id]!;
    return _collapsedMap[id] == true
        ? ThreadRect(x: rect.x, y: rect.y, w: rect.w, h: 40)
        : ThreadRect(x: rect.x, y: rect.y, w: rect.w, h: rect.h);
  }

  void _onTick(Duration elapsed) {
    final now = DateTime.now().millisecondsSinceEpoch.toDouble();
    for (var index = 0; index < _kThreads.length; index++) {
      final thread = _kThreads[index];
      final spring = _springs[thread.key];
      if (spring == null) continue;
      final target = nearestFaceAnchors(
        _nodeRect(thread.from),
        _nodeRect(thread.to),
      );
      // Use a stiff spring while dragging a window so its cable follows the pointer.
      final active = _draggingId == thread.from || _draggingId == thread.to;
      final path = spring.step(target, now, active ? 0.35 : 0.14);
      _threadsNotifier.setPath(thread.key, path);
    }
  }

  bool _isThreadActive(({String key, String from, String to}) thread) {
    final focus = _draggingId ?? _hoveredId;
    if (focus == null) return false;
    return thread.from == focus || thread.to == focus;
  }

  void _bringToFront(String id) {
    if (_zMap[id] == _topZ) return;
    setState(() {
      _topZ += 1;
      _zMap[id] = _topZ;
    });
  }

  Future<void> _persist() async => saveLayout(_layout);

  Future<void> _resetLayout() async {
    final size = MediaQuery.sizeOf(context);
    ++_layoutLoadGeneration;
    setState(() {
      _layout = defaultLayout(size.width, size.height);
      for (final id in kWorkspaceWindowIds) {
        _collapsedMap[id] = false;
        _zMap[id] = 2;
      }
      _zMap['cover'] = 1;
      _topZ = 10;
    });
    _recomputeThreadPaths();
    await saveLayout(null);
  }

  // -------------------------------------------------------------------------
  // -------------------------------------------------------------------------
  ({Offset start, OffsetPoint origin})? _coverDrag;

  void _startCoverDrag(DragStartDetails details) {
    _bringToFront('cover');
    ++_layoutLoadGeneration;
    setState(() {
      _draggingId = 'cover';
      _coverDrag = (
        start: details.globalPosition,
        origin: OffsetPoint(_layout.cover.x, _layout.cover.y),
      );
    });
  }

  void _moveCoverDrag(DragUpdateDetails details) {
    final drag = _coverDrag;
    if (drag == null) return;
    final size = MediaQuery.sizeOf(context);
    setState(() {
      _layout = WorkspaceLayout(
        cover: clampPoint(
          OffsetPoint(
            drag.origin.x + details.globalPosition.dx - drag.start.dx,
            drag.origin.y + details.globalPosition.dy - drag.start.dy,
          ),
          size.width,
          size.height,
        ),
        windows: _layout.windows,
      );
    });
  }

  void _finishCoverDrag() {
    if (_coverDrag == null) return;
    setState(() {
      _coverDrag = null;
      _draggingId = null;
    });
    _persist();
  }

  // -------------------------------------------------------------------------
  // -------------------------------------------------------------------------
  // The picker shows a local calendar day. Keep the original instant on
  // the server unless the user selects a different day or clears the field.
  String _dateInput(String? value) {
    final date = value == null ? null : DateTime.tryParse(value);
    return date?.toLocal().toIso8601String().split('T').first ?? '';
  }

  void _applyEditableFields(MediaItem item, {MediaItem? initial}) {
    setState(() {
      // Only the basic fields are editable while fetching a grid item's
      // details. Preserve changes made since the original preview.
      _type = item.type.wire;
      if (initial == null || _title == initial.title) _title = item.title;
      _coverUrl = item.coverUrl ?? '';
      _notes = item is MediaDetail ? (item.notes ?? '') : '';
      if (initial == null || _score == (initial.score?.toString() ?? '')) {
        _score = item.score?.toString() ?? '';
      }
      if (initial == null || _startedAt == _dateInput(initial.startedAt)) {
        _startedAt = _dateInput(item.startedAt);
      }
      if (initial == null || _finishedAt == _dateInput(initial.finishedAt)) {
        _finishedAt = _dateInput(item.finishedAt);
      }
      if (initial == null || _status == initial.status) _status = item.status;

      // Reset category draft fields when applying a new item so previous types cannot leak values.
      _category = CategoryDraft.empty();
      // Only detailed responses include alternate titles, quotes, and covers.
      _altTitles = item is MediaDetail
          ? List<String>.from(item.altTitles ?? const <String>[])
          : <String>[];
      if (!_quotesDirty) {
        _quotes = item is MediaDetail
            ? _parseQuotes(item.quotesJson)
            : <QuoteDraft>[];
      }
      _covers = item is MediaDetail
          ? List<MediaCoverItem>.from(item.covers ?? const <MediaCoverItem>[])
          : <MediaCoverItem>[];

      if (item.type == MediaType.game) {
        _category = _category.copyWith(
          platform: item.platform ?? '',
          hoursPlayed: item.hoursPlayed?.toString() ?? '',
        );
      } else if (item.type == MediaType.book) {
        _category = _category.copyWith(
          author: item.author ?? '',
          bookFormat: (item.format?.isNotEmpty ?? false)
              ? item.format!
              : 'book',
          totalPages: item.totalPages?.toString() ?? '',
          totalChapters: item.totalChapters?.toString() ?? '',
          bookTotalVolumes: item.totalVolumes?.toString() ?? '',
        );
      } else if (item.type == MediaType.manga) {
        _category = _category.copyWith(
          author: item.author ?? '',
          totalChapters: item.totalChapters?.toString() ?? '',
          currentVolume: item.currentVolume?.toString() ?? '',
          totalPages: item.totalVolumes?.toString() ?? '',
        );
      } else if (item.type == MediaType.movie) {
        _category = _category.copyWith(
          durationMinutes: item.durationMinutes?.toString() ?? '',
          isAnime: item.isAnime ?? false,
          studio: item.studio ?? '',
        );
      } else if (item.type == MediaType.tvshow) {
        _category = _category.copyWith(
          isAnime: item.isAnime ?? false,
          studio: item.studio ?? '',
          network: item.network ?? '',
          seasons:
              (item is MediaDetail
                      ? (item.seasons ?? const <TvSeason>[])
                      : const <TvSeason>[])
                  .map(
                    (season) => SeasonDraft(
                      seasonNumber: season.seasonNumber.toString(),
                      title: season.title,
                      totalEpisodes: season.totalEpisodes.toString(),
                    ),
                  )
                  .toList(),
        );
      }
    });
  }

  List<QuoteDraft> _parseQuotes(String? json) {
    if (json == null || json.isEmpty) return <QuoteDraft>[];
    try {
      final parsed = jsonDecodeNoThrow(json);
      if (parsed is List) {
        return parsed
            .whereType<Map>()
            .map((m) => MediaQuote.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
      return <QuoteDraft>[];
    } catch (_) {
      return <QuoteDraft>[];
    }
  }

  // -------------------------------------------------------------------------
  // Use the same create and update payloads as the regular media form.
  // -------------------------------------------------------------------------
  int? _numberOrNull(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final parsed = int.tryParse(trimmed);
    if (parsed != null) return parsed;
    return double.tryParse(trimmed)?.round();
  }

  String? _optionalText(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  List<CreateSeasonPayload> _buildSeasons() {
    final t = ref.read(tProvider);
    final seasons = <CreateSeasonPayload>[];
    var index = 0;
    for (final season in _category.seasons) {
      if (season.title.trim().isEmpty && season.totalEpisodes.trim().isEmpty) {
        continue;
      }
      seasons.add(
        CreateSeasonPayload(
          seasonNumber: _numberOrNull(season.seasonNumber) ?? index + 1,
          title: season.title.trim().isNotEmpty
              ? season.title.trim()
              : t.createModal.seasonNumber(number: index + 1),
          coverUrl: null,
          totalEpisodes: math.max(_numberOrNull(season.totalEpisodes) ?? 0, 0),
          status: MediaStatus.planned,
          score: null,
          notes: null,
          airDate: null,
          episodesData: null,
        ),
      );
      index += 1;
    }
    return seasons;
  }

  String? _editedQuotesJson() {
    if (!_quotesDirty) return null;
    return jsonEncode([
      for (final quote in _quotes)
        {
          'id': quote.id,
          'text': quote.text,
          if (quote.pageOrContext != null) 'pageOrContext': quote.pageOrContext,
          'createdAt': quote.createdAt,
        },
    ]);
  }

  // Navigation matches comma-delimited tags. Keep legacy array entries with
  // embedded commas intact when a user adds another tag to such a record.
  bool get _tagsByLine =>
      _loadedDetail?.tags?.any((tag) => tag.contains(',')) ?? false;

  List<String> _draftTags() {
    final seen = <String>{};
    return _tags.text
        .split(_tagsByLine ? RegExp(r'[\r\n]') : RegExp(r'[,\r\n]'))
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty && seen.add(tag.toLowerCase()))
        .toList();
  }

  String? _updatedTags(MediaDetail detail) {
    final original = detail.tags ?? const <String>[];
    if (_tags.text == original.join(_tagsByLine ? '\n' : ', ')) return null;
    final tags = _draftTags();
    if (listEquals(tags, original)) return null;
    return tags.any((tag) => tag.contains(','))
        ? jsonEncode(tags)
        : tags.join(', ');
  }

  CreateMediaBase _buildPayload() {
    final altTitleList = _altTitles
        .map((value) => value.trim())
        .where((v) => v.isNotEmpty)
        .toList();
    final common = (
      title: _title.trim(),
      altTitles: altTitleList,
      tags: _draftTags(),
      coverUrl: _optionalText(_coverUrl),
      notes: _optionalText(_notes),
      score: _numberOrNull(_score),
      startedAt: _toIsoOrNull(_startedAt),
      finishedAt: _toIsoOrNull(_finishedAt),
      quotesJson: _editedQuotesJson(),
    );

    switch (_type) {
      case 'game':
        return CreateGamePayload(
          platform: _category.platform.trim(),
          hoursPlayed: _numberOrNull(_category.hoursPlayed),
          title: common.title,
          status: _status,
          altTitles: common.altTitles,
          score: common.score,
          startedAt: common.startedAt,
          finishedAt: common.finishedAt,
          quotesJson: common.quotesJson,
          coverUrl: common.coverUrl,
          notes: common.notes,
          description: null,
          trailerVideoId: null,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: null,
          externalSource: null,
          importSource: null,
          externalRating: null,
          externalRatingVotes: null,
          externalRatingsJson: null,
          releaseDate: null,
          endDate: null,
          releaseStatus: null,
          genres: null,
          tags: common.tags,
          unlockedAchievements: null,
          userPlatform: null,
        );
      case 'book':
        final isNovel =
            _category.bookFormat == 'light_novel' ||
            _category.bookFormat == 'web_novel';
        return CreateBookPayload(
          author: _category.author.trim(),
          studio: null,
          isbn: null,
          totalPages: isNovel ? null : _numberOrNull(_category.totalPages),
          format: _category.bookFormat.isEmpty ? 'book' : _category.bookFormat,
          currentChapter: null,
          totalChapters: isNovel
              ? _numberOrNull(_category.totalChapters)
              : null,
          currentVolume: null,
          totalVolumes: isNovel
              ? _numberOrNull(_category.bookTotalVolumes)
              : null,
          title: common.title,
          status: _status,
          altTitles: common.altTitles,
          score: common.score,
          startedAt: common.startedAt,
          finishedAt: common.finishedAt,
          quotesJson: common.quotesJson,
          coverUrl: common.coverUrl,
          notes: common.notes,
          description: null,
          trailerVideoId: null,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: null,
          externalSource: null,
          importSource: null,
          externalRating: null,
          externalRatingVotes: null,
          externalRatingsJson: null,
          releaseDate: null,
          endDate: null,
          releaseStatus: null,
          genres: null,
          tags: common.tags,
          unlockedAchievements: null,
          userPlatform: null,
        );
      case 'manga':
        return CreateMangaPayload(
          author: _optionalText(_category.author.trim()) ?? '',
          romajiTitle: null,
          totalVolumes: _numberOrNull(_category.totalPages) ?? 1,
          totalChapters: _numberOrNull(_category.totalChapters),
          currentVolume: _numberOrNull(_category.currentVolume) ?? 1,
          volumes: null,
          title: common.title,
          status: _status,
          altTitles: common.altTitles,
          score: common.score,
          startedAt: common.startedAt,
          finishedAt: common.finishedAt,
          quotesJson: common.quotesJson,
          coverUrl: common.coverUrl,
          notes: common.notes,
          description: null,
          trailerVideoId: null,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: null,
          externalSource: null,
          importSource: null,
          externalRating: null,
          externalRatingVotes: null,
          externalRatingsJson: null,
          releaseDate: null,
          endDate: null,
          releaseStatus: null,
          genres: null,
          tags: common.tags,
          unlockedAchievements: null,
          userPlatform: null,
        );
      case 'movie':
        return CreateMoviePayload(
          durationMinutes: _numberOrNull(_category.durationMinutes),
          director: null,
          isAnime: _category.isAnime,
          studio: _optionalText(_category.studio),
          romajiTitle: null,
          title: common.title,
          status: _status,
          altTitles: common.altTitles,
          score: common.score,
          startedAt: common.startedAt,
          finishedAt: common.finishedAt,
          quotesJson: common.quotesJson,
          coverUrl: common.coverUrl,
          notes: common.notes,
          description: null,
          trailerVideoId: null,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: null,
          externalSource: null,
          importSource: null,
          externalRating: null,
          externalRatingVotes: null,
          externalRatingsJson: null,
          releaseDate: null,
          endDate: null,
          releaseStatus: null,
          genres: null,
          tags: common.tags,
          unlockedAchievements: null,
          userPlatform: null,
        );
      default: // tvshow
        return CreateTvShowPayload(
          isAnime: _category.isAnime,
          studio: _optionalText(_category.studio),
          romajiTitle: null,
          network: _optionalText(_category.network),
          durationMinutes: null,
          episodeDurationMinutes: null,
          seasons: _buildSeasons(),
          title: common.title,
          status: _status,
          altTitles: common.altTitles,
          score: common.score,
          startedAt: common.startedAt,
          finishedAt: common.finishedAt,
          quotesJson: common.quotesJson,
          coverUrl: common.coverUrl,
          notes: common.notes,
          description: null,
          trailerVideoId: null,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: null,
          externalSource: null,
          importSource: null,
          externalRating: null,
          externalRatingVotes: null,
          externalRatingsJson: null,
          releaseDate: null,
          endDate: null,
          releaseStatus: null,
          genres: null,
          tags: common.tags,
          unlockedAchievements: null,
          userPlatform: null,
        );
    }
  }

  /// Serialize the timestamp from a local date-time input as ISO-8601.
  String? _toIsoOrNull(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    // Interpret an input without a time zone as local time before converting to UTC.
    return parsed.toUtc().toIso8601String();
  }

  UpdateMediaPayload _buildUpdate(MediaDetail detail, int? score) {
    final draft = _category;
    final game = _type == 'game';
    final manga = _type == 'manga';
    final book = _type == 'book';
    final video = _type == 'movie' || _type == 'tvshow';
    final novel =
        book &&
        (draft.bookFormat == 'light_novel' || draft.bookFormat == 'web_novel');
    final volumes = manga ? draft.totalPages : draft.bookTotalVolumes;
    final initialFormat = (detail.format?.isNotEmpty ?? false)
        ? detail.format
        : 'book';
    final startedChanged = _startedAt != _dateInput(detail.startedAt);
    final finishedChanged = _finishedAt != _dateInput(detail.finishedAt);

    // Empty strings explicitly clear text. Nullable numbers use separate
    // clear flags, while non-null counters clear to zero. Do not replay old
    // progress after the server resets it when leaving Completed.
    String? text(String input, String? saved) =>
        input == (saved ?? '') ? null : input.trim();
    int? number(String input, int? saved, {bool nullable = false}) {
      if (input == (saved?.toString() ?? '')) return null;
      if (!nullable && input.isEmpty) return 0;
      return _numberOrNull(input);
    }

    return UpdateMediaPayload(
      title: text(_title, detail.title),
      tags: _updatedTags(detail),
      altTitles: listEquals(_altTitles, detail.altTitles ?? const [])
          ? null
          : _altTitles
                .map((value) => value.trim())
                .where((v) => v.isNotEmpty)
                .toList(),
      score: score != detail.score ? score : null,
      clearScore: score == null && detail.score != null ? true : null,
      notes: text(_notes, detail.notes),
      quotesJson: _editedQuotesJson(),
      coverUrl: text(_coverUrl, detail.coverUrl),
      startedAt: startedChanged ? _toIsoOrNull(_startedAt) : null,
      clearStartedAt: startedChanged && _startedAt.isEmpty ? true : null,
      finishedAt: finishedChanged ? _toIsoOrNull(_finishedAt) : null,
      clearFinishedAt: finishedChanged && _finishedAt.isEmpty ? true : null,
      status: _status != detail.status ? _status : null,
      platform: game ? text(draft.platform, detail.platform) : null,
      hoursPlayed: game
          ? number(draft.hoursPlayed, detail.hoursPlayed, nullable: true)
          : null,
      clearHoursPlayed:
          game && draft.hoursPlayed.isEmpty && detail.hoursPlayed != null
          ? true
          : null,
      format: book && draft.bookFormat != initialFormat
          ? draft.bookFormat
          : null,
      author: book || manga ? text(draft.author, detail.author) : null,
      totalPages: book && !novel
          ? number(draft.totalPages, detail.totalPages)
          : null,
      totalChapters: manga || novel
          ? number(draft.totalChapters, detail.totalChapters, nullable: true)
          : null,
      clearTotalChapters:
          (manga || novel) &&
              draft.totalChapters.isEmpty &&
              detail.totalChapters != null
          ? true
          : null,
      totalVolumes: manga || novel
          ? number(volumes, detail.totalVolumes, nullable: true)
          : null,
      clearTotalVolumes:
          (manga || novel) && volumes.isEmpty && detail.totalVolumes != null
          ? true
          : null,
      currentVolume: manga
          ? number(draft.currentVolume, detail.currentVolume)
          : null,
      durationMinutes: _type == 'movie'
          ? number(draft.durationMinutes, detail.durationMinutes)
          : null,
      studio: video ? text(draft.studio, detail.studio) : null,
      network: _type == 'tvshow' ? text(draft.network, detail.network) : null,
      isAnime: video && draft.isAnime != (detail.isAnime ?? false)
          ? draft.isAnime
          : null,
    );
  }

  Future<void> _submit() async {
    if (!isCurrentServerData || !widget.isOpen || !_ready || _submitting) {
      return;
    }
    final generation = _editorGeneration;
    final focus = FocusManager.instance;
    focus.primaryFocus?.unfocus();
    focus.applyFocusChangesIfNeeded();
    final t = ref.read(tProvider);
    setState(() {
      _validationError = '';
      _submitError = null;
    });

    if (_title.trim().isEmpty) {
      setState(() {
        _validationError = t.createModal.validation.titleRequired;
        _collapsedMap['main'] = false;
      });
      _bringToFront('main');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _titleFocus.requestFocus();
      });
      return;
    }

    final score = int.tryParse(_score);
    if (_score.isNotEmpty && (score == null || score < 1 || score > 10)) {
      setState(() => _validationError = t.createModal.invalidScore);
      _bringToFront('main');
      return;
    }

    if (!isValidCoverUrl(_coverUrl)) {
      setState(
        () => _validationError = t.createModal.validation.coverUrlInvalid,
      );
      return;
    }

    setState(() => _submitting = true);

    try {
      final editing = widget.editingItem;
      final MediaItem saved;
      if (editing != null) {
        final detail = _loadedDetail!;
        final payload = _buildUpdate(detail, score);
        if (detail.status == MediaStatus.completed && payload.status != null) {
          final confirmed = await confirmProgressReset(
            ProviderScope.containerOf(context, listen: false),
            detail,
            payload.status!,
          );
          if (!_isCurrent(generation) || !confirmed) return;
        }
        saved = await ref
            .read(apiClientProvider)
            .updateMedia(editing.id, payload, cycleToken: detail.cycleToken);
      } else {
        saved = await ref.read(apiClientProvider).createMedia(_buildPayload());
      }
      if (!_isCurrent(generation)) return;
      if (editing != null) {
        ref.read(mediaDetailCacheProvider).invalidate(editing.id);
      }
      widget.onCreated(saved);
      widget.onClose();
    } catch (error) {
      if (_isCurrent(generation)) setState(() => _submitError = error);
    } finally {
      if (_isCurrent(generation)) setState(() => _submitting = false);
    }
  }

  void _setQuotes(List<QuoteDraft> next) => setState(() {
    _quotesDirty = true;
    _quotes = next;
  });

  void _handleCoversChange(MediaDetail updated) {
    setState(() => _covers = updated.covers ?? const <MediaCoverItem>[]);
  }

  // -------------------------------------------------------------------------
  // -------------------------------------------------------------------------
  IconData _windowIcon(String id) {
    switch (id) {
      case 'main':
        return LucideIcons.layers;
      case 'alt':
        return LucideIcons.tag;
      case 'notes':
        return LucideIcons.fileText;
      case 'quotes':
        return LucideIcons.quote;
      default:
        return LucideIcons.image;
    }
  }

  String _windowTitle(Translations t, String id) {
    // The alternate-title module key is altTitles.
    if (id == 'main') return t.createModal.modules.main;
    if (id == 'alt') return t.createModal.modules.altTitles;
    return t['createModal.modules.$id'] as String;
  }

  int? _windowCount(String id) {
    if (id == 'alt') return _altTitles.length;
    if (id == 'quotes') return _quotes.length;
    if (id == 'images') {
      return widget.editingItem != null ? _covers.length : null;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen) return const SizedBox.shrink();

    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final size = MediaQuery.sizeOf(context);
    final desktop = size.width >= 1024;

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          if (!_submitting) widget.onClose();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: TsundokuScrollBarrier(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          builder: (context, progress, content) => Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                // Prevent context menus from opening through the backdrop.
                onSecondaryTap: () {},
                child: ColoredBox(
                  color: const Color(0xFF0D0F14)
                      .withValues(alpha: .8 * progress),
                ),
              ),
              Opacity(
                key: const ValueKey('edit-workspace-entrance'),
                opacity: progress,
                child: Transform.scale(
                  scale: .96 + .04 * progress,
                  child: content,
                ),
              ),
            ],
          ),
          child: Stack(
            children: [
              if (desktop) ...[
                ..._buildDesktop(t, th, size),
                Positioned(
                  top: 16,
                  left: 0,
                  right: 0,
                  child: _buildControlBar(t, th),
                ),
              ] else
                Positioned.fill(
                  child: SafeArea(
                    child: LayoutBuilder(
                      builder: (context, bounds) => Column(
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: bounds.maxHeight / 2,
                            ),
                            child: SingleChildScrollView(
                              primary: false,
                              child: _buildControlBar(t, th),
                            ),
                          ),
                          Expanded(child: _buildMobileForm(t, th)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControlBar(Translations t, TsundokuTheme th) {
    final desktop = _isDesktop;
    final submitLabel = _submitting
        ? t.createModal.actions.saving
        : widget.editingItem != null
        ? t.createModal.actions.submitSave
        : t.createModal.actions.submitAdd;
    final submit = !_ready || _submitting ? null : _submit;
    return Padding(
      padding: desktop ? EdgeInsets.zero : const EdgeInsets.all(8),
      child: Center(
        heightFactor: 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!desktop)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 576),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: t.createModal.actions.cancel,
                      onPressed: _submitting ? null : widget.onClose,
                      icon: const Icon(LucideIcons.x),
                      visualDensity: VisualDensity.standard,
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        key: const ValueKey('editor-submit'),
                        onPressed: submit,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          visualDensity: VisualDensity.standard,
                        ),
                        child: Text(submitLabel, textAlign: TextAlign.center),
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ), // px-4 py-2
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999), // rounded-full
                  border: Border.all(
                    color: Colors.white.withAlpha(20),
                  ), // white/[0.08]
                  color: const Color(0xF212151C), // bg-[#12151c]/95
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000), // shadow-xl shadow-black/40
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      (widget.editingItem != null
                              ? t.createModal.editTitle
                              : t.createModal.title)
                          .toUpperCase(),
                      style: TextStyle(
                        fontSize: 12, // text-xs
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.92, // tracking-[0.16em]
                        color: th.textPrimary, // text-ink
                      ),
                    ),
                    const SizedBox(width: 4), // mr-1
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _resetLayout,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ), // px-2.5 py-1.5
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.rotateCcw,
                              size: 13,
                              color: th.textMuted,
                            ),
                            const SizedBox(width: 6), // gap-1.5
                            Text(
                              t.editWorkspace.resetLayout,
                              style: TextStyle(
                                fontSize: 12, // text-xs
                                fontWeight: FontWeight.w600,
                                color: th.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4), // mx-1
                      width: 1,
                      height: 20,
                      color: Colors.white24, // bg-white/10
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _submitting ? null : widget.onClose,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Text(
                          t.createModal.actions.cancel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: th.textMuted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: submit,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ), // px-4 py-1.5
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: !_ready || _submitting
                              ? th.accent.withAlpha(178) // disabled:opacity-70
                              : th.accent,
                        ),
                        child: Text(
                          submitLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (!_ready)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      _detailFailed
                          ? t.createModal.detailLoadFailed
                          : t.common.loading,
                      style: TextStyle(color: th.textPrimary),
                    ),
                  ),
                  if (_detailFailed)
                    TextButton(
                      onPressed: () {
                        setState(() => _detailFailed = false);
                        unawaited(_loadDetail(widget.editingItem!));
                      },
                      child: Text(t.common.retry),
                    ),
                ],
              ),
            if (_validationError.isNotEmpty || _submitError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8), // mt-2
                child: Column(
                  children: [
                    if (_validationError.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ), // px-3 py-1.5
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0x4DF87171),
                          ), // rose-400/30
                          color: const Color(0x1AF87171), // bg-rose-400/10
                        ),
                        child: Text(
                          _validationError,
                          style: const TextStyle(
                            fontSize: 12, // text-xs
                            color: Color(0xFFFECDD3), // text-rose-200
                          ),
                        ),
                      ),
                    if (_submitError != null)
                      GestureDetector(
                        onTap: () => setState(() => _submitError = null),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0x4DF87171)),
                            color: const Color(0x1AF87171),
                          ),
                          child: Text(
                            errorMessage(_submitError!, ref.read(i18nProvider)),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFFECDD3),
                            ),
                          ),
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

  List<Widget> _buildDesktop(Translations t, TsundokuTheme th, Size size) {
    // Use keyed children so raising a window in the stack preserves its state.
    final windowIds = List<String>.from(kWorkspaceWindowIds)
      ..sort((a, b) => (_zMap[a] ?? 2).compareTo(_zMap[b] ?? 2));

    return [
      // Draw the threads above the backdrop and behind the windows and cover.
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            key: const ValueKey('workspace-threads-paint'),
            painter: _ThreadsPainter(
              notifier: _threadsNotifier,
              isThreadActive: _isThreadActive,
              accentBright: th.accentBright,
            ),
          ),
        ),
      ),
      Positioned(
        left: _layout.cover.x,
        top: _layout.cover.y,
        width: kCoverSize.w,
        child: MouseRegion(
          cursor: _draggingId == 'cover'
              ? SystemMouseCursors.grabbing
              : SystemMouseCursors.grab,
          onEnter: (_) => setState(() => _hoveredId = 'cover'),
          onExit: (_) {
            if (_draggingId != 'cover') setState(() => _hoveredId = null);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: _startCoverDrag,
            onPanUpdate: _moveCoverDrag,
            onPanEnd: (_) => _finishCoverDrag(),
            onPanCancel: () => _finishCoverDrag(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              height: kCoverSize.w * 3 / 2, // aspect-[2/3]
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12), // rounded-xl
                border: Border.all(
                  color: Colors.white.withAlpha(26),
                ), // white/[0.1]
                color: const Color(0xFF12151C),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0xB3000000), // shadow-2xl shadow-black/50
                    blurRadius: 25,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _coverUrl.isEmpty
                    ? MediaCoverPlaceholder(label: t.activity.coverMissing)
                    : TsundokuImage(
                        imageUrl: fullSizeCoverUrl(_coverUrl),
                        blurred: widget.editingItem?.isCoverBlurred ?? false,
                        fit: BoxFit.cover,
                        errorWidget: Container(color: th.bgSurface),
                      ),
              ),
            ),
          ),
        ),
      ),
      for (final winId in windowIds)
        WorkspaceWindow(
          key: ValueKey(winId),
          id: winId,
          title: _windowTitle(t, winId),
          icon: _windowIcon(winId),
          count: _windowCount(winId),
          rect: _layout.windows[winId]!,
          z: _zMap[winId] ?? 2,
          highlighted: _hoveredId == winId || _draggingId == winId,
          collapsed: _collapsedMap[winId] ?? false,
          onCollapsedChange: (v) => setState(() => _collapsedMap[winId] = v),
          onFront: () => _bringToFront(winId),
          onHoverChange: (hovered) =>
              setState(() => _hoveredId = hovered ? winId : null),
          onDragStateChange: (dragging) {
            if (dragging) ++_layoutLoadGeneration;
            setState(() => _draggingId = dragging ? winId : null);
          },
          onSettled: _persist,
          onRectChange: (rect) => setState(() => _layout.windows[winId] = rect),
          viewportW: size.width,
          viewportH: size.height,
          child: _buildWindowBody(t, winId, flat: true, showLabel: false),
        ),
    ];
  }

  Widget _buildMobileForm(Translations t, TsundokuTheme th) {
    Widget section(Widget child) => Container(
      padding: const EdgeInsets.all(16), // p-4
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(color: Colors.white.withAlpha(15)), // white/[0.06]
        color: const Color(0xF212151C), // bg-[#12151c]/95
      ),
      child: child,
    );

    return TsundokuSmoothScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        children: [
          Semantics(
            header: true,
            child: Text(
              widget.editingItem != null
                  ? t.createModal.editTitle
                  : t.createModal.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: th.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 128, // w-32
            child: Container(
              height: 192, // aspect 2/3
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withAlpha(26),
                ), // white/[0.1]
                color: const Color(0xFF12151C),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _coverUrl.isEmpty
                    ? MediaCoverPlaceholder(label: t.activity.coverMissing)
                    : TsundokuImage(
                        imageUrl: fullSizeCoverUrl(_coverUrl),
                        blurred: widget.editingItem?.isCoverBlurred ?? false,
                        fit: BoxFit.cover,
                        errorWidget: Container(color: th.bgSurface),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 16), // mt-4
          Container(
            constraints: const BoxConstraints(maxWidth: 576), // max-w-xl
            child: Column(
              children: [
                for (final id in const [
                  'main',
                  'alt',
                  'notes',
                  'quotes',
                  'images',
                ]) ...[
                  if (id != 'main') const SizedBox(height: 16),
                  section(
                    _buildWindowBody(t, id, flat: false, showLabel: true),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWindowBody(
    Translations t,
    String winId, {
    required bool flat,
    required bool showLabel,
  }) {
    if (!_ready && winId != 'main') return const SizedBox.shrink();
    switch (winId) {
      case 'main':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BaseMediaModule(
              flat: flat,
              idPrefix: 'create',
              type: MediaType.fromWire(_type),
              title: _title,
              titleFocusNode: _titleFocus,
              score: _score,
              status: _status,
              startedAt: _startedAt,
              finishedAt: _finishedAt,
              onTypeChange: widget.editingItem == null
                  ? (v) => setState(() => _type = v.wire)
                  : null,
              onTitleChange: (v) => setState(() => _title = v),
              onScoreChange: (v) => setState(() => _score = v),
              onStatusChange: (v) => setState(() => _status = v),
              onStartedAtChange: (v) => setState(() => _startedAt = v),
              onFinishedAtChange: (v) => setState(() => _finishedAt = v),
            ),
            SizedBox(height: flat ? 16 : 12),
            ExcludeFocus(
              excluding: !_ready,
              child: AbsorbPointer(
                absorbing: !_ready,
                child: CategoryFieldsModule(
                  flat: flat,
                  type: _type,
                  category: _category,
                  onCategoryChange: (next) => setState(() => _category = next),
                  isEditing: widget.editingItem != null,
                ),
              ),
            ),
            if (_ready) ...[
              const SizedBox(height: 12),
              Text(t.editorFlow.tags),
              const SizedBox(height: 6),
              Semantics(
                label: t.editorFlow.tags,
                child: TsundokuTextField(
                  key: const ValueKey('editor-tags'),
                  controller: _tags,
                  enabled: !_submitting,
                  multiline: true,
                  minLines: 1,
                  maxLines: 4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _tagsByLine ? t.editorFlow.tagsLines : t.editorFlow.tagsHint,
                style: TextStyle(
                  fontSize: 12,
                  color: TsundokuTheme.of(context).textMuted,
                ),
              ),
            ],
          ],
        );
      case 'alt':
        return AltTitlesModule(
          flat: flat,
          showLabel: showLabel,
          altTitles: _altTitles,
          onChange: (next) => setState(() => _altTitles = next),
        );
      case 'notes':
        return NotesModule(
          flat: flat,
          showLabel: showLabel,
          notes: _notes,
          onNotesChange: (v) => setState(() => _notes = v),
        );
      case 'quotes':
        return QuotesModule(
          flat: flat,
          showLabel: showLabel,
          quotes: _quotes,
          onChange: _setQuotes,
        );
      default: // images
        return ImagesModule(
          flat: flat,
          showLabel: showLabel,
          mediaId: widget.editingItem?.id,
          coverUrl: _coverUrl,
          coverBlurred: widget.editingItem?.isCoverBlurred ?? false,
          onCoverUrlChange: (v) => setState(() => _coverUrl = v),
          title: _title,
          covers: _covers,
          onCoversChange: _handleCoversChange,
        );
    }
  }
}

/// Store the SVG paths and notify the painter when they change.
class ThreadsNotifier extends ChangeNotifier {
  final Map<String, String> _paths = <String, String>{};

  String? pathOf(String key) => _paths[key];

  void setPath(String key, String path) {
    _paths[key] = path;
    notifyListeners();
  }
}

/// Highlight the thread connected to an active or dragged window.
class _ThreadsPainter extends CustomPainter {
  final ThreadsNotifier notifier;
  final bool Function(({String key, String from, String to})) isThreadActive;
  final Color accentBright;

  _ThreadsPainter({
    required this.notifier,
    required this.isThreadActive,
    required this.accentBright,
  }) : super(repaint: notifier);

  @override
  void paint(Canvas canvas, Size size) {
    for (final thread in const <({String key, String from, String to})>[
      (key: 'cover-main', from: 'cover', to: 'main'),
      (key: 'cover-notes', from: 'cover', to: 'notes'),
      (key: 'cover-quotes', from: 'cover', to: 'quotes'),
      (key: 'cover-images', from: 'cover', to: 'images'),
      (key: 'main-alt', from: 'main', to: 'alt'),
    ]) {
      final d = notifier.pathOf(thread.key);
      if (d == null) continue;
      final path = parseWorkspaceThreadPath(d);
      if (path == null) continue;
      final active = isThreadActive(thread);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = active ? 2.2 : 1.8
        ..color = active
            ? accentBright.withValues(alpha: 0.75)
            : Colors.white.withValues(alpha: 0.24);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_ThreadsPainter oldDelegate) =>
      oldDelegate.accentBright != accentBright;
}

/// Parse the cubic path produced by [ThreadSpring.step].
Path? parseWorkspaceThreadPath(String d) {
  final numbers = RegExp(r'-?\d+(?:\.\d+)?')
      .allMatches(d)
      .map((m) => double.parse(m.group(0)!))
      .toList();
  if (numbers.length != 8) return null;
  return Path()
    ..moveTo(numbers[0], numbers[1])
    ..cubicTo(
      numbers[2],
      numbers[3],
      numbers[4],
      numbers[5],
      numbers[6],
      numbers[7],
    );
}

/// Return null if quote data cannot be decoded.
dynamic jsonDecodeNoThrow(String source) {
  try {
    return const JsonDecoder().convert(source);
  } catch (_) {
    return null;
  }
}
