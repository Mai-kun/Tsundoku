/// Unified library, Settings, and external media search.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../prefetch-details/external_detail_prefetch.dart';
import '../../entities/media/model/media_labels.dart' show formatNumber;
import '../../shared/api/api.dart';
import '../../shared/api/partial_search_results.dart';
import '../../shared/api/server_session.dart';
import '../../shared/api/jobs_client.dart';
import '../../shared/i18n/index.dart';
import '../../shared/search/omni_library.dart';
import '../../shared/search/search_command_field.dart';
import '../../shared/search/search_commands.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart' hide SettingsTab;
import '../../shared/ui/modal.dart';
import '../../shared/ui/popover_menu.dart';
import '../../shared/ui/tsundoku_scroll.dart';
import '../../shared/ui/toast.dart';
import '../../shared/ui/tsundoku_image.dart';
import '../../shared/utils/url_media_parser.dart';
import '../../shared/utils/ui_settings.dart';
import '../../widgets/media-detail/external_detail_modal.dart';
import '../../views/settings_view.dart'
    show SettingsSearchIndex, SettingsTab, settingsSearchResultLabel;
import 'quick_search_result.dart';
import 'search_result_presentation.dart';

const List<String> kSearchCategories = [
  'all',
  'anime',
  'manga',
  'movie',
  'tvshow',
  'game',
  'book',
];

const int kSearchDebounceMs = 500;
const int kMinQueryLength = 3;
const String kFallbackPlatform = 'PC';

({Color bg, Color text, Color border}) sourceBadgeColors(String? source) {
  final s = (source ?? '').toLowerCase();
  if (s.contains('anilist')) {
    return (
      bg: const Color(0x1F38BDF8),
      text: const Color(0xFF38BDF8),
      border: const Color(0x4D38BDF8),
    );
  }
  if (s.contains('sociallib') ||
      s.contains('ranobelib') ||
      s.contains('mangalib') ||
      s.contains('animelib') ||
      s.contains('slashlib') ||
      s.contains('hentailib')) {
    return (
      bg: const Color(0x1FFA7268),
      text: const Color(0xFFFA7268),
      border: const Color(0x4DFA7268),
    );
  }
  if (s.contains('shikimori')) {
    return (
      bg: const Color(0x1F2CA5FF),
      text: const Color(0xFF2CA5FF),
      border: const Color(0x4D2CA5FF),
    );
  }
  if (s.contains('mangadex')) {
    return (
      bg: const Color(0x1FFF6740),
      text: const Color(0xFFFF6740),
      border: const Color(0x4DFF6740),
    );
  }
  if (s.contains('mal') || s.contains('myanimelist') || s.contains('jikan')) {
    return (
      bg: const Color(0x1F2E51A2),
      text: const Color(0xFF6B8BFF),
      border: const Color(0x4D2E51A2),
    );
  }
  if (s.contains('mangaupdate')) {
    return (
      bg: const Color(0x1F94A3B8),
      text: const Color(0xFF94A3B8),
      border: const Color(0x3394A3B8),
    );
  }
  if (s.contains('tmdb')) {
    return (
      bg: const Color(0x1F01B4E4),
      text: const Color(0xFF01B4E4),
      border: const Color(0x4D01B4E4),
    );
  }
  if (s.contains('kitsu')) {
    return (
      bg: const Color(0x1FFD755C),
      text: const Color(0xFFFD755C),
      border: const Color(0x4DFD755C),
    );
  }
  if (s.contains('rawg')) {
    return (
      bg: const Color(0x1AFFFFFF),
      text: const Color(0xFFE2E8F0),
      border: const Color(0x24FFFFFF),
    );
  }
  if (s.contains('steam')) {
    return (
      bg: const Color(0xFF171A21),
      text: const Color(0xFF66C0F4),
      border: const Color(0x6666C0F4),
    );
  }
  if (s.contains('igdb')) {
    return (
      bg: const Color(0x1F9146FF),
      text: const Color(0xFFA970FF),
      border: const Color(0x4D9146FF),
    );
  }
  if (s.contains('openlibrary')) {
    return (
      bg: const Color(0x26F59E0B),
      text: const Color(0xFFFCD34D),
      border: const Color(0x4DF59E0B),
    );
  }
  return (
    bg: const Color(0x1AFFFFFF),
    text: const Color(0xFF94A3B8),
    border: const Color(0x14FFFFFF),
  );
}

typedef _SearchRow = ({
  double height,
  VoidCallback? activate,
  Widget Function(bool) build,
  SearchResultPreviewData? preview,
});

class SearchModal extends ConsumerStatefulWidget {
  final bool isOpen;
  final String initialType;
  final String initialQuery;
  final String initialSource;
  final bool byCreator;
  final bool initialExternal;
  final VoidCallback onClose;
  final void Function(MediaItem media) onMediaAdded;
  final void Function(String id)? onNavigateToMedia;
  final ValueChanged<MediaItem>? onOpenLibraryItem;
  final Map<String, String> appSections;
  final ValueChanged<String>? onOpenSection;
  final ValueChanged<String>? onOpenSettings;
  final VoidCallback? onCreateManually;
  final VoidCallback? onSearchCommandSettings;
  final int debounceMs;

  const SearchModal({
    super.key,
    required this.isOpen,
    this.initialType = 'all',
    this.initialQuery = '',
    this.initialSource = '',
    this.byCreator = false,
    this.initialExternal = false,
    required this.onClose,
    required this.onMediaAdded,
    this.onNavigateToMedia,
    this.onOpenLibraryItem,
    this.appSections = const {},
    this.onOpenSection,
    this.onOpenSettings,
    this.onCreateManually,
    this.onSearchCommandSettings,
    this.debounceMs = kSearchDebounceMs,
  });

  @override
  ConsumerState<SearchModal> createState() => SearchModalState();
}

class SearchModalState extends ConsumerState<SearchModal>
    with ServerDataState<SearchModal> {
  late final TextEditingController _queryController;
  final FocusNode _searchFocusNode = FocusNode();
  late String _query;
  late String _activeType;
  late String _selectedSource;
  String? _creatorFilter;

  List<ExternalMedia> _results = [];
  final _settingsIndex = SettingsSearchIndex();
  final _resultsScroll = createTsundokuScrollController();
  bool _settingsOnly = false;
  bool _externalActive = false;
  bool _preferExternal = false;
  bool _automaticSuppressed = false;
  int _highlighted = 0;
  Object? _hoveredPreview;
  TextEditingValue _lastFieldValue = TextEditingValue.empty;
  Timer? _commandTimer;
  Map<String, List<ExternalMedia>> _resultsByCategory = {};
  Map<String, bool> _loadingByCategory = {};
  final _failedCategories = <String, List<String>>{};

  bool _searching = false;
  Object? _searchError;
  Object? _addError;
  Object? _addingKey;
  final _pendingAdds = <Object, String>{};

  ExternalMedia? _previewItem;
  List<String> _categoryOrder = [
    'anime',
    'manga',
    'movie',
    'tvshow',
    'game',
    'book',
  ];
  List<SourceInfo> _availableSources = [];
  Future<void>? _preparedExternal;

  int _requestSequence = 0;
  CancelToken? _cancelToken;
  Timer? _debounceTimer;
  Timer? _hoverTimer;
  String? _hoverPrefetchKey;
  CancelToken? _hoverCancelToken;
  bool _coverForceRefresh = false;

  final SmoothScrollController _skeletonsScrollController =
      createTsundokuScrollController();

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController()
      ..addListener(_onSearchFieldChanged);
    _resetQuery();

    if (widget.isOpen) {
      _initModal();
    }
  }

  @override
  void didUpdateWidget(SearchModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen &&
        (!oldWidget.isOpen ||
            oldWidget.initialExternal != widget.initialExternal ||
            oldWidget.initialQuery != widget.initialQuery ||
            oldWidget.initialType != widget.initialType ||
            oldWidget.initialSource != widget.initialSource ||
            oldWidget.byCreator != widget.byCreator)) {
      _resetQuery();
      _previewItem = null;
      _initModal();
    }
  }

  void _resetQuery() {
    _failedCategories.clear();
    _availableSources = ref.read(apiClientProvider).cachedSources;
    final command = widget.byCreator
        ? SearchCommand(query: widget.initialQuery)
        : parseOmniSearchCommand(
            widget.initialQuery,
            ref.read(searchAliasesProvider),
          );
    _query = command.query;
    _queryController.text = command.editorText;
    _activeType = command.mediaType ?? widget.initialType;
    _selectedSource = command.source ?? widget.initialSource;
    _creatorFilter = widget.byCreator ? widget.initialQuery : null;
    _settingsOnly = command.settingsOnly;
    _preferExternal = widget.initialExternal;
    _externalActive = widget.initialExternal && !command.settingsOnly;
    _resetSelection();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _commandTimer?.cancel();
    _cancelToken?.cancel();
    _hoverTimer?.cancel();
    _hoverCancelToken?.cancel();
    _searchFocusNode.dispose();
    _resultsScroll.dispose();
    _queryController.dispose();
    _skeletonsScrollController.dispose();
    super.dispose();
  }

  /// Close the nested preview on Escape and report whether it handled the key.
  bool handleEscape() {
    if (_previewItem != null) {
      setState(() => _previewItem = null);
      return true;
    }
    return false;
  }

  void _initModal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isCurrentServerData && widget.isOpen) {
        _searchFocusNode.requestFocus();
      }
    });
    _cancelSearch();
    if (_preferExternal && _canSearchExternal) {
      _searchExternal();
    } else {
      _scheduleAutomatic();
    }
  }

  Future<void> _prepareExternal() =>
      _preparedExternal ??= _loadExternalOptions();

  Future<void> _loadExternalOptions() async {
    final api = ref.read(apiClientProvider);
    await Future.wait([
      api
          .getSources()
          .then((sources) {
            if (isCurrentServerData) {
              setState(() => _availableSources = sources);
            }
          })
          .catchError((Object _) {}),
      api
          .getCategoryOrder()
          .then((order) {
            if (isCurrentServerData && order.isNotEmpty) {
              setState(() => _categoryOrder = order);
            }
          })
          .catchError((Object _) {}),
    ]);
  }

  bool _sourceSupports(String sourceId, String type) {
    final id = sourceId.toLowerCase();
    final direct = _availableSources
        .where(
          (source) =>
              source.id.toLowerCase() == id || source.name.toLowerCase() == id,
        )
        .firstOrNull;
    if (direct != null) {
      return direct.isEnabled &&
          (type == 'all' || direct.mediaTypes.contains(type));
    }

    final libType = switch (id) {
      'mangalib' || 'hentailib' || 'slashlib' => 'manga',
      'ranobelib' => 'book',
      'animelib' => 'anime',
      _ => null,
    };
    if (libType != null &&
        _availableSources.any(
          (source) => source.id == 'sociallib' && !source.isEnabled,
        )) {
      return false;
    }
    final compatible =
        searchSourceCategories(id) ?? (libType == null ? null : {libType});
    return type == 'all' || compatible?.contains(type) != false;
  }

  String _formatSourceLabel(SourceInfo source) {
    if (source.id.startsWith('offline:')) {
      final labels = locales
          .map(
            (locale) =>
                RegExp.escape(translationsFor(locale).serverConnect.offline),
          )
          .join('|');
      final prefix = RegExp('^\\[(?:$labels)\\]\\s*', caseSensitive: false);
      final name = source.name.replaceFirst(prefix, '');
      return ref.read(tProvider).searchModal.offlineDatabaseName(name: name);
    }
    return source.name;
  }

  String _effectiveType(ExternalMedia result) {
    final t = result.type;
    if (t.isNotEmpty) return t;
    return _activeType != 'all' ? _activeType : 'tvshow';
  }

  Object _resultKey(ExternalMedia result) {
    final source = result.externalSource?.trim().toLowerCase();
    final id = result.externalId.trim();
    if (source == null || source.isEmpty || id.isEmpty || result.type.isEmpty) {
      return ObjectKey(result);
    }
    return (result.type, source, id, result.releaseYear);
  }

  String _labelForCategory(String category, Translations t) {
    if (category == 'all') return t.searchModal.allCategories;
    if (category == 'anime') return t.navigation.anime;
    return (t['types.$category'] as String?) ?? category;
  }

  String _metaLine(ExternalMedia result) {
    return [
      result.releaseYear?.toString(),
      result.studio,
      result.author,
      result.platform,
    ].where((e) => e != null && e.isNotEmpty).join(' · ');
  }

  String? _cleanDescription(String? raw) {
    if (raw == null) return null;
    final cleaned = raw
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  String? _countLabel(ExternalMedia result, Translations t) {
    final type = _effectiveType(result);
    final isNovel =
        result.type == 'book' &&
        (result.mangaFormat == 'light_novel' ||
            result.mangaFormat == 'web_novel' ||
            result.format == 'NOVEL');
    final count =
        result.totalCount ??
        (type == 'manga' || isNovel ? result.chapters : null);
    if (count == null) return null;

    final String unit;
    if (type == 'anime' || type == 'tvshow') {
      unit = t.searchModal.countUnits.tvshow;
    } else if (type == 'manga' || isNovel) {
      unit = t.searchModal.countUnits.manga;
    } else if (type == 'movie') {
      unit = t.searchModal.countUnits.movie;
    } else if (type == 'game') {
      unit = t.searchModal.countUnits.game;
    } else {
      unit = t.searchModal.countUnits.book;
    }

    return '$count $unit';
  }

  List<String> get _orderedSearchTypes {
    const typesToSearch = ['anime', 'manga', 'movie', 'tvshow', 'game', 'book'];
    return [
      ..._categoryOrder.where((c) => typesToSearch.contains(c)),
      ...typesToSearch.where((c) => !_categoryOrder.contains(c)),
    ];
  }

  CreateMediaBase _buildPayload(ExternalMedia result, Translations t) {
    final releaseDate = normalizeIsoDate(
      result.releaseDate,
      result.releaseYear,
    );
    final endDate = normalizeIsoDate(result.endDate);
    final ratingsJson = result.ratings != null && result.ratings!.isNotEmpty
        ? jsonEncode(result.ratings!.map((r) => r.toJson()).toList())
        : null;
    final effective = _effectiveType(result);

    switch (effective) {
      case 'anime':
        final totalEpisodes = result.totalCount ?? result.episodes?.length ?? 0;
        final episodesData =
            result.episodes != null && result.episodes!.isNotEmpty
            ? jsonEncode(result.episodes!.map((e) => e.toJson()).toList())
            : null;
        return CreateTvShowPayload(
          isAnime: true,
          studio: result.studio,
          romajiTitle: result.romajiTitle ?? result.originalTitle,
          network: result.studio,
          durationMinutes: result.runtimeMinutes,
          episodeDurationMinutes: result.runtimeMinutes,
          seasons: [
            CreateSeasonPayload(
              seasonNumber: 1,
              title: 'Season 1',
              totalEpisodes: totalEpisodes,
              airDate: releaseDate,
              episodesData: episodesData,
              coverUrl: null,
              status: MediaStatus.planned,
              score: null,
              notes: null,
            ),
          ],
          title: result.title,
          status: MediaStatus.planned,
          altTitles: null,
          score: null,
          coverUrl: result.coverUrl,
          notes: null,
          description: result.description,
          trailerVideoId: result.trailerVideoId,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: result.externalId,
          externalSource: result.externalSource,
          importSource: null,
          externalRating: result.rating,
          externalRatingVotes: result.ratingVotes,
          externalRatingsJson: ratingsJson,
          releaseDate: releaseDate,
          endDate: endDate,
          releaseStatus: result.releaseStatus,
          genres: null,
          tags: null,
          unlockedAchievements: null,
          userPlatform: null,
        );
      case 'tvshow':
        final episodesData =
            result.episodes != null && result.episodes!.isNotEmpty
            ? jsonEncode(result.episodes!.map((e) => e.toJson()).toList())
            : null;
        return CreateTvShowPayload(
          isAnime: false,
          studio: result.studio,
          romajiTitle: result.romajiTitle ?? result.originalTitle,
          network: result.studio,
          durationMinutes: result.runtimeMinutes,
          episodeDurationMinutes: result.runtimeMinutes,
          seasons: result.episodes != null
              ? [
                  CreateSeasonPayload(
                    seasonNumber: 1,
                    title: 'Season 1',
                    totalEpisodes: result.totalCount ?? result.episodes!.length,
                    airDate: releaseDate,
                    episodesData: episodesData,
                    coverUrl: null,
                    status: MediaStatus.planned,
                    score: null,
                    notes: null,
                  ),
                ]
              : null,
          title: result.title,
          status: MediaStatus.planned,
          altTitles: null,
          score: null,
          coverUrl: result.coverUrl,
          notes: null,
          description: result.description,
          trailerVideoId: result.trailerVideoId,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: result.externalId,
          externalSource: result.externalSource,
          importSource: null,
          externalRating: result.rating,
          externalRatingVotes: result.ratingVotes,
          externalRatingsJson: ratingsJson,
          releaseDate: releaseDate,
          endDate: endDate,
          releaseStatus: result.releaseStatus,
          genres: null,
          tags: null,
          unlockedAchievements: null,
          userPlatform: null,
        );
      case 'manga':
        return CreateMangaPayload(
          author: result.author,
          romajiTitle: result.romajiTitle ?? result.originalTitle,
          totalChapters: result.chapters ?? result.totalCount,
          totalVolumes: result.volumes ?? 1,
          currentVolume: 1,
          format: result.mangaFormat ?? result.format,
          volumes: null,
          title: result.title,
          status: MediaStatus.planned,
          altTitles: null,
          score: null,
          coverUrl: result.coverUrl,
          notes: null,
          description: result.description,
          trailerVideoId: result.trailerVideoId,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: result.externalId,
          externalSource: result.externalSource,
          importSource: null,
          externalRating: result.rating,
          externalRatingVotes: result.ratingVotes,
          externalRatingsJson: ratingsJson,
          releaseDate: releaseDate,
          endDate: endDate,
          releaseStatus: result.releaseStatus,
          genres: null,
          tags: null,
          unlockedAchievements: null,
          userPlatform: null,
        );
      case 'book':
        final isNovel =
            result.mangaFormat == 'light_novel' ||
            result.mangaFormat == 'web_novel' ||
            result.format == 'NOVEL';
        return CreateBookPayload(
          author: (result.author != null && result.author!.trim().isNotEmpty)
              ? result.author!.trim()
              : t.searchModal.unknownAuthor,
          studio: result.studio,
          isbn: result.isbn,
          format: isNovel ? 'light_novel' : (result.format ?? 'book'),
          totalPages: isNovel ? null : result.totalCount,
          totalChapters: isNovel
              ? (result.chapters ?? result.totalCount)
              : null,
          totalVolumes: isNovel ? result.volumes : null,
          currentChapter: null,
          currentVolume: null,
          title: result.title,
          status: MediaStatus.planned,
          altTitles: null,
          score: null,
          coverUrl: result.coverUrl,
          notes: null,
          description: result.description,
          trailerVideoId: result.trailerVideoId,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: result.externalId,
          externalSource: result.externalSource,
          importSource: null,
          externalRating: result.rating,
          externalRatingVotes: result.ratingVotes,
          externalRatingsJson: ratingsJson,
          releaseDate: releaseDate,
          endDate: endDate,
          releaseStatus: result.releaseStatus,
          genres: null,
          tags: null,
          unlockedAchievements: null,
          userPlatform: null,
        );
      case 'game':
        return CreateGamePayload(
          platform:
              (result.platform != null && result.platform!.trim().isNotEmpty)
              ? result.platform!.trim()
              : kFallbackPlatform,
          hoursPlayed: null,
          title: result.title,
          status: MediaStatus.planned,
          altTitles: null,
          score: null,
          coverUrl: result.coverUrl,
          notes: null,
          description: result.description,
          trailerVideoId: result.trailerVideoId,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: result.externalId,
          externalSource: result.externalSource,
          importSource: null,
          externalRating: result.rating,
          externalRatingVotes: result.ratingVotes,
          externalRatingsJson: ratingsJson,
          releaseDate: releaseDate,
          endDate: endDate,
          releaseStatus: result.releaseStatus,
          genres: null,
          tags: null,
          unlockedAchievements: null,
          userPlatform: null,
        );
      case 'movie':
      default:
        return CreateMoviePayload(
          durationMinutes: result.runtimeMinutes ?? result.totalCount,
          director: null,
          isAnime: result.type == 'anime',
          studio: result.studio,
          romajiTitle: result.romajiTitle ?? result.originalTitle,
          title: result.title,
          status: MediaStatus.planned,
          altTitles: null,
          score: null,
          coverUrl: result.coverUrl,
          notes: null,
          description: result.description,
          trailerVideoId: result.trailerVideoId,
          franchiseId: null,
          franchiseName: null,
          franchiseOrder: null,
          externalId: result.externalId,
          externalSource: result.externalSource,
          importSource: null,
          externalRating: result.rating,
          externalRatingVotes: result.ratingVotes,
          externalRatingsJson: ratingsJson,
          releaseDate: releaseDate,
          endDate: endDate,
          releaseStatus: result.releaseStatus,
          genres: null,
          tags: null,
          unlockedAchievements: null,
          userPlatform: null,
        );
    }
  }

  bool get _hasLibraryFilters =>
      _activeType != 'all' || _selectedSource.isNotEmpty;
  bool get _canSearchExternal =>
      !_settingsOnly && _query.trim().length >= kMinQueryLength;
  SearchCommandDraft? get _draft => _draftFor(_queryController.value);

  SearchCommandDraft? _draftFor(TextEditingValue value) => searchCommandDraft(
    value,
    ref.read(searchAliasesProvider),
    includeSettings: true,
  );

  List<OmniLibraryMatch> _localMatches(OmniLibraryIndex? library) =>
      _settingsOnly
      ? const []
      : library?.find(_query, category: _activeType, source: _selectedSource) ??
            const [];

  List<SettingsTab> _settingsMatches(Translations t) {
    if (_hasLibraryFilters && !_settingsOnly) return const [];
    _settingsIndex.update(t);
    if (_settingsOnly && _query.trim().isEmpty) return SettingsTab.values;
    return _settingsIndex.match(_query);
  }

  Iterable<MapEntry<String, String>> _sectionMatches() {
    if (_settingsOnly || _hasLibraryFilters) return const [];
    final query = SettingsSearchIndex.normalizeSettingsSearch(_query);
    if (query.isEmpty) return const [];
    final words = query.split(' ');
    return widget.appSections.entries.where((entry) {
      final label = SettingsSearchIndex.normalizeSettingsSearch(entry.value);
      return words.every(label.contains);
    });
  }

  void _onSearchFieldChanged() {
    final value = _queryController.value;
    if (value == _lastFieldValue) return;
    final previous = _lastFieldValue;
    _lastFieldValue = value;
    final draft = _draft;
    if (draft == null) {
      if (value.text == previous.text && _draftFor(previous) != null) {
        _applyCommand(
          parseOmniSearchCommand(value.text, ref.read(searchAliasesProvider)),
        );
      }
      return;
    }
    _cancelSearch();
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
    setState(_resetSelection);

    // Let the user finish a combined alias or select a suggestion. An exact
    // trailing command also works when they stop typing without pressing Enter.
    if (draft.before.trim().isNotEmpty && draft.after.isEmpty) {
      final aliases = ref.read(searchAliasesProvider);
      if (parseOmniSearchCommand(draft.token, aliases).prefix != null) {
        _commandTimer = Timer(Duration(milliseconds: widget.debounceMs), () {
          if (!isCurrentServerData ||
              !widget.isOpen ||
              _queryController.value != value) {
            return;
          }
          _applyCommand(parseOmniSearchCommand(value.text, aliases));
          if (_shouldSearchAutomatically()) unawaited(_searchExternal());
        });
      }
    }
  }

  void _applyCommand(SearchCommand command) {
    if (command.prefix != null) {
      _queryController.value = TextEditingValue(
        text: command.editorText,
        selection: TextSelection.collapsed(offset: command.editorText.length),
      );
    }
    _updateQuery(command);
  }

  void _updateQuery(SearchCommand command) {
    _changeSearch(() {
      _query = command.query;
      if (command.prefix == null) return;
      _settingsOnly = command.settingsOnly;
      if (_settingsOnly) {
        _activeType = 'all';
        _selectedSource = '';
        return;
      }
      if (command.mediaType case final type?) _setCategory(type);
      if (command.source case final source?) {
        _selectedSource = source;
        if (!_sourceSupports(source, _activeType) &&
            command.mediaType == null) {
          _activeType = 'all';
        }
      }
    });
  }

  void _setCategory(String category) {
    _activeType = category;
    if (_selectedSource.isNotEmpty &&
        !_sourceSupports(_selectedSource, category)) {
      _selectedSource = '';
    }
  }

  void _changeSearch(VoidCallback update) {
    _cancelSearch();
    setState(() {
      update();
      _automaticSuppressed = false;
      _resetSelection();
      _results = [];
      _resultsByCategory = {};
      _loadingByCategory = {};
      _failedCategories.clear();
      _searching = false;
      _searchError = null;
      _addError = null;
      _externalActive =
          _preferExternal && !_settingsOnly && _query.trim().isEmpty;
    });
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
    _scheduleAutomatic();
  }

  void _resetSelection() {
    _highlighted = 0;
    _hoveredPreview = null;
  }

  void _changeFilter(VoidCallback update) {
    final wasExternal = _externalActive;
    _changeSearch(update);
    _searchFocusNode.requestFocus();
    if (wasExternal) unawaited(_searchExternal());
  }

  void _cancelSearch() {
    _commandTimer?.cancel();
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _cancelToken?.cancel();
    ++_requestSequence;
  }

  bool _shouldSearchAutomatically() {
    if (!_canSearchExternal ||
        _externalActive ||
        _automaticSuppressed ||
        _draft != null) {
      return false;
    }
    final settings = ref.read(uiSettingsProvider);
    if (!_preferExternal &&
        (!settings.isLoaded || !settings.autoExternalSearch)) {
      return false;
    }
    final library = ref.read(omniLibraryProvider);
    return library.isCurrent &&
        _localMatches(library.snapshot).isEmpty &&
        _settingsMatches(ref.read(tProvider)).isEmpty &&
        _sectionMatches().isEmpty;
  }

  void _scheduleAutomatic() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (!_shouldSearchAutomatically()) return;
    _debounceTimer = Timer(Duration(milliseconds: widget.debounceMs), () {
      if (isCurrentServerData && _shouldSearchAutomatically()) {
        _searchExternal();
      }
    });
  }

  void _showLocal() {
    _changeSearch(() => _preferExternal = false);
    // Switching back is an explicit choice to stay local for this query.
    _automaticSuppressed = true;
    _debounceTimer?.cancel();
    _searchFocusNode.requestFocus();
  }

  Future<void> _searchExternal({bool forceRefresh = false}) async {
    if (!_canSearchExternal || _draft != null) return;
    _searchFocusNode.requestFocus();
    _cancelSearch();
    final sequence = _requestSequence;
    final token = CancelToken();
    _cancelToken = token;
    final term = _query.trim();

    setState(() {
      _resetSelection();
      _externalActive = true;
      _searching = true;
      _searchError = null;
      _addError = null;
      _coverForceRefresh = forceRefresh;
      _results = [];
      _resultsByCategory = {};
      _loadingByCategory = {};
      _failedCategories.clear();
    });
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);

    final parsedUrl = parseMediaUrl(term);
    if (parsedUrl != null) {
      await _loadUrlResult(parsedUrl, sequence, token);
      return;
    }
    if (term.startsWith('http://') || term.startsWith('https://')) {
      final t = ref.read(tProvider);
      setState(() {
        _searching = false;
        _searchError = t.searchModal.unsupportedLinkError;
      });
      return;
    }
    await _prepareExternal();
    if (!isCurrentServerData ||
        token.isCancelled ||
        sequence != _requestSequence) {
      return;
    }
    await _loadResults(
      type: _activeType,
      term: term,
      sequence: sequence,
      token: token,
      source: _selectedSource.isNotEmpty ? _selectedSource : null,
      byCreator: _creatorFilter != null,
      forceRefresh: forceRefresh,
    );
  }

  Future<void> _loadUrlResult(
    ParsedMediaUrl parsed,
    int sequence,
    CancelToken token,
  ) async {
    if (token.isCancelled) return;
    final api = ref.read(apiClientProvider);
    final t = ref.read(tProvider);

    setState(() {
      _activeType = parsed.type;
      _searching = true;
      _searchError = null;
      _results = [];
      _resultsByCategory = {};
      _loadingByCategory = {parsed.type: true};
    });

    try {
      final details = await api.getExternalDetails(
        parsed.type,
        parsed.id,
        '',
        source: parsed.source,
        cancelToken: token,
      );

      if (sequence != _requestSequence ||
          token.isCancelled ||
          !isCurrentServerData) {
        return;
      }

      if (details != null) {
        final item = details.copyWith(
          externalId: details.externalId.isNotEmpty
              ? details.externalId
              : parsed.id,
          type: details.type.isNotEmpty ? details.type : parsed.type,
          externalSource: details.externalSource ?? parsed.source,
          isDirectUrl: true,
        );

        setState(() {
          _results = [item];
          _resultsByCategory = {
            parsed.type: [item],
          };
          _loadingByCategory = {parsed.type: false};
          _searching = false;
        });
      } else {
        setState(() {
          _results = [];
          _resultsByCategory = {};
          _loadingByCategory = {};
          _searching = false;
          _searchError = t.searchModal.directLinkError;
        });
      }
    } catch (e) {
      if (token.isCancelled ||
          sequence != _requestSequence ||
          !isCurrentServerData) {
        return;
      }
      setState(() {
        _results = [];
        _resultsByCategory = {};
        _loadingByCategory = {};
        _searching = false;
        _searchError = e;
      });
    }
  }

  void _retryFailedCategories() {
    final token = _cancelToken;
    if (_searching ||
        token == null ||
        token.isCancelled ||
        !isCurrentServerData ||
        _failedCategories.isEmpty) {
      return;
    }
    _searchFocusNode.requestFocus();
    unawaited(
      _loadResults(
        type: _activeType,
        term: _query.trim(),
        sequence: _requestSequence,
        token: token,
        source: _selectedSource.isNotEmpty ? _selectedSource : null,
        byCreator: _creatorFilter != null,
        forceRefresh: _coverForceRefresh,
        retry: true,
      ),
    );
  }

  Future<void> _loadResults({
    required String type,
    required String term,
    required int sequence,
    required CancelToken token,
    String? source,
    bool? byCreator,
    bool? forceRefresh,
    bool retry = false,
  }) async {
    if (token.isCancelled) return;
    final api = ref.read(apiClientProvider);
    final grouped = type == 'all';
    final ordered = grouped ? _orderedSearchTypes : [type];
    final pending = ordered
        .where((cat) => !retry || _failedCategories.containsKey(cat))
        .toList();
    setState(() {
      _loadingByCategory = {for (final cat in pending) cat: true};
      _searching = pending.isNotEmpty;
      _searchError = null;
    });

    await Future.wait(
      pending.map((cat) async {
        List<ExternalMedia> found = [];
        List<String>? failures;
        Object? error;
        try {
          if (source == null || _sourceSupports(source, cat)) {
            found = await api.searchExternal(
              cat,
              term,
              cancelToken: token,
              source: source,
              byCreator: byCreator,
              forceRefresh: forceRefresh,
            );
            if (found is PartialSearchResults) {
              final active = found.failedSources
                  .where((id) => id.isEmpty || _sourceSupports(id, cat))
                  .toList();
              if (active.isNotEmpty) failures = active;
            }
          }
        } catch (e) {
          if (e is! DioException || !CancelToken.isCancel(e)) {
            failures = [];
            error = e;
          }
        }

        if (sequence != _requestSequence ||
            token.isCancelled ||
            !isCurrentServerData) {
          return;
        }

        // A provider can return rows for a different category. Keep those
        // successes and merge the retry by identity, not by the request type.
        final added = <ExternalMedia>[];
        setState(() {
          if (failures case final failed?) {
            _failedCategories[cat] = failed;
          } else {
            _failedCategories.remove(cat);
          }
          if (!grouped && _results.isEmpty) _searchError = error;
          for (final item in found) {
            final itemCat = grouped && item.type.isNotEmpty ? item.type : cat;
            final items = _resultsByCategory.putIfAbsent(itemCat, () => []);
            final key = _resultKey(item);
            if (!items.any((row) => _resultKey(row) == key)) {
              items.add(item);
              added.add(item);
            }
          }
          _loadingByCategory[cat] = false;
          _searching = _loadingByCategory.containsValue(true);
          if (added.isNotEmpty) {
            _resetSelection();
            _results = ordered
                .expand((c) => _resultsByCategory[c] ?? <ExternalMedia>[])
                .toList();
          }
        });
        if (added.isNotEmpty && _resultsScroll.hasClients) {
          _resultsScroll.jumpTo(0);
        }
        _hydrateMangaResults(api, added, sequence, token);
      }),
    );
  }

  void _hydrateMangaResults(
    TsundokuApi api,
    List<ExternalMedia> results,
    int sequence,
    CancelToken token,
  ) {
    final candidates = results.where(
      (item) =>
          _effectiveType(item) == 'manga' &&
          item.externalId.isNotEmpty &&
          (item.chapters == null ||
              item.volumes == null ||
              (item.author?.isEmpty ?? true)),
    );
    for (final item in candidates.take(6)) {
      unawaited(() async {
        final details = await api.getExternalDetails(
          'manga',
          item.externalId,
          item.title,
          source: item.externalSource,
          cancelToken: token,
        );
        if (!isCurrentServerData ||
            sequence != _requestSequence ||
            token.isCancelled ||
            details == null) {
          return;
        }

        final enriched = item.copyWith(
          author: item.author?.isNotEmpty == true
              ? item.author
              : details.author,
          chapters: item.chapters ?? details.chapters,
          volumes: item.volumes ?? details.volumes,
          totalCount: item.totalCount ?? details.totalCount,
          ratings: item.ratings?.isNotEmpty == true
              ? item.ratings
              : details.ratings,
          rating: item.rating ?? details.rating,
          ratingVotes: item.ratingVotes ?? details.ratingVotes,
        );
        ExternalMedia merge(ExternalMedia current) =>
            identical(current, item) ? enriched : current;
        setState(() {
          _results = _results.map(merge).toList();
          _resultsByCategory = _resultsByCategory.map(
            (key, items) => MapEntry(key, items.map(merge).toList()),
          );
        });
      }());
    }
  }

  void _scheduleHoverPrefetch(ExternalMedia result) {
    final type = _effectiveType(result);
    final key = detailsKey(type, result);

    final cache = ref.read(externalDetailsCacheProvider);
    if (cache.has(key)) return;
    if (_hoverPrefetchKey == key &&
        (_hoverTimer?.isActive == true || _hoverCancelToken != null)) {
      return;
    }

    _cancelHoverPrefetch();
    _hoverPrefetchKey = key;

    _hoverTimer = Timer(const Duration(milliseconds: 250), () async {
      if (!isCurrentServerData) return;
      final cancelToken = CancelToken();
      _hoverCancelToken = cancelToken;
      try {
        await cache.load(key, () async {
          final res = await ref
              .read(apiClientProvider)
              .getExternalDetails(
                type,
                result.externalId,
                result.title,
                source: result.externalSource,
                cancelToken: cancelToken,
              );
          if (res == null) throw StateError('External details unavailable');
          return res;
        });
      } catch (_) {
        // Speculative prefetch errors are ignored
      } finally {
        if (_hoverCancelToken == cancelToken) {
          _hoverCancelToken = null;
        }
      }
    });
  }

  void _cancelHoverPrefetch([ExternalMedia? result]) {
    _hoverTimer?.cancel();
    _hoverTimer = null;
    if (result != null) {
      final key = detailsKey(_effectiveType(result), result);
      if (_hoverPrefetchKey == key) {
        _hoverCancelToken?.cancel();
        _hoverCancelToken = null;
        _hoverPrefetchKey = null;
      }
    } else {
      _hoverCancelToken?.cancel();
      _hoverCancelToken = null;
      _hoverPrefetchKey = null;
    }
  }

  String? _addedId(ExternalMedia result) {
    final library = ref.read(omniLibraryProvider);
    return _pendingAdds[_resultKey(result)] ??
        (library.isCurrent ? library.snapshot?.addedId(result) : null);
  }

  void _openAdded(ExternalMedia result, String expectedId) {
    if (!isCurrentServerData) return;
    if (_addedId(result) != expectedId) {
      _openPreview(result);
      return;
    }
    final item = ref.read(omniLibraryProvider).snapshot?.itemById(expectedId);
    if (item != null) {
      _openLibraryItem(item);
    } else {
      widget.onClose();
      widget.onNavigateToMedia?.call(expectedId);
    }
  }

  Future<void> _addResult(ExternalMedia result) async {
    if (!isCurrentServerData || _addingKey != null) return;
    final key = _resultKey(result);
    final api = ref.read(apiClientProvider);
    final t = ref.read(tProvider);
    if (_addedId(result) case final id?) {
      _openAdded(result, id);
      return;
    }

    setState(() {
      _addingKey = key;
      _addError = null;
    });

    try {
      ExternalMedia targetResult = result;
      if (result.type == 'game' &&
          result.releaseDate == null &&
          result.externalId.isNotEmpty) {
        try {
          final details = await api.getExternalDetails(
            'game',
            result.externalId,
            result.title,
            source: result.externalSource,
          );
          if (details != null) {
            targetResult = result.copyWith(
              releaseDate: details.releaseDate ?? result.releaseDate,
              releaseYear: details.releaseYear ?? result.releaseYear,
              releaseStatus: details.releaseStatus ?? result.releaseStatus,
              genres: details.genres ?? result.genres,
              platform: details.platform ?? result.platform,
            );
          }
        } catch (_) {}
      }

      if (!isCurrentServerData) return;
      if (_addedId(result) case final id?) {
        _openAdded(result, id);
        return;
      }
      final payload = _buildPayload(targetResult, t);
      final created = await api.createMedia(payload);

      if (!isCurrentServerData) return;
      setState(() => _pendingAdds[key] = created.id);

      widget.onMediaAdded(created);
      ref.read(jobsClientProvider.notifier).refreshPendingMatches();
    } catch (e) {
      if (isCurrentServerData) {
        setState(() => _addError = e);
        final locale = ref.read(i18nProvider);
        showToast(
          ref,
          ToastOptions(
            title: t.toast.actionFailed,
            description: _formatErrorMessage(e, locale),
            type: ToastType.error,
          ),
        );
      }
    } finally {
      if (isCurrentServerData) {
        setState(() => _addingKey = null);
      }
    }
  }

  void _openPreview(ExternalMedia result) {
    setState(() => _previewItem = result);
  }

  String _formatErrorMessage(Object? error, Locale locale) {
    if (error == null) return '';
    if (error is String) return error;
    return errorMessage(error, locale);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen) return const SizedBox.shrink();
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final theme = TsundokuTheme.of(context);
    final aliases = ref.watch(searchAliasesProvider);
    final library = ref.watch(omniLibraryProvider);
    ref.listen(omniLibraryProvider, (_, next) {
      // Keep newly created IDs only until the refreshed index is authoritative.
      if (next.isCurrent) _pendingAdds.clear();
      _scheduleAutomatic();
    });
    ref.listen(
      uiSettingsProvider.select(
        (state) => (state.autoExternalSearch, state.isLoaded),
      ),
      (_, _) => _scheduleAutomatic(),
    );
    final draft = _draft;
    final rows = draft != null
        ? _commandRows(draft, aliases, t, theme)
        : _externalActive
        ? _externalRows(t, locale, theme, library.snapshot)
        : _localRows(library.snapshot, t, locale, theme);
    final actions = [
      for (var index = 0; index < rows.length; index++)
        if (rows[index].activate != null) index,
    ];
    final selected = actions.isEmpty
        ? -1
        : actions[_highlighted.clamp(0, actions.length - 1)];
    final visiblePreview =
        rows
            .where(
              (row) =>
                  row.preview?.id == _hoveredPreview && _hoveredPreview != null,
            )
            .firstOrNull
            ?.preview ??
        (selected < 0 ? null : rows[selected].preview);

    return Stack(
      children: [
        TsundokuModal(
          isOpen: true,
          onEscape: () {
            if (!handleEscape()) widget.onClose();
          },
          onClose: widget.onClose,
          size: ModalSize.search,
          contentPadding: EdgeInsets.zero,
          child: Focus(
            canRequestFocus: false,
            onKeyEvent: (_, event) =>
                _handleNavigation(event, rows, actions, draft != null),
            child: Column(
              key: const ValueKey('omni-search-modal'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.searchModal.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      if (widget.onCreateManually case final create?)
                        IconButton(
                          tooltip: t.searchModal.createManually,
                          icon: const Icon(LucideIcons.plus, size: 18),
                          onPressed: create,
                        ),
                      IconButton(
                        tooltip: t.searchModal.close,
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: widget.onClose,
                      ),
                    ],
                  ),
                ),
                _buildSearchControls(t),
                const Divider(height: 1),
                Expanded(
                  child: draft != null
                      ? Column(
                          key: const ValueKey('omni-search-commands'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _buildResultsList(
                                rows,
                                selected,
                                t.searchModal.quickSearchNoCommands,
                              ),
                            ),
                            if (widget.onSearchCommandSettings
                                case final settings?)
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: TextButton.icon(
                                  onPressed: settings,
                                  icon: const Icon(
                                    LucideIcons.settings2,
                                    size: 14,
                                  ),
                                  label: Text(t.searchModal.commandSettings),
                                ),
                              ),
                          ],
                        )
                      : _externalActive
                      ? _buildExternalPane(
                          t,
                          locale,
                          rows,
                          selected,
                          visiblePreview,
                        )
                      : _withInspector(
                          _buildResultsList(
                            rows,
                            selected,
                            _query.trim().isEmpty
                                ? t.searchModal.emptyQueryTitle
                                : t.searchModal.emptyTitle,
                          ),
                          rows,
                          visiblePreview,
                        ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    t.searchModal.quickSearchShortcuts,
                    style: TextStyle(fontSize: 11, color: theme.textMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_previewItem != null)
          ExternalDetailModal(
            item: _previewItem!,
            type: _effectiveType(_previewItem!),
            onClose: () => setState(() => _previewItem = null),
            actions: _buildPreviewActions(_previewItem!, t),
          ),
      ],
    );
  }

  Widget _buildSearchControls(Translations t) {
    final badge = detectQueryBadge(_query.trim());
    final sources = <String, String>{
      for (final entry in searchSourceLabels.entries)
        if (_sourceSupports(entry.key, _activeType)) entry.key: entry.value,
      for (final source in _availableSources)
        if (source.isEnabled &&
            (_activeType == 'all' || source.mediaTypes.contains(_activeType)))
          source.id: _formatSourceLabel(source),
    };
    if (_selectedSource.isNotEmpty) {
      sources.putIfAbsent(
        _selectedSource,
        () => searchSourceLabels[_selectedSource] ?? _selectedSource,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: SearchCommandField(
                  controller: _queryController,
                  focusNode: _searchFocusNode,
                  autofocus: true,
                  clearable: true,
                  inlineCommands: true,
                  settingsCommand: true,
                  placeholder: t.searchModal.placeholder(
                    category: _labelForCategory(_activeType, t).toLowerCase(),
                  ),
                  suffix: badge == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            badge.type == QueryBadgeType.link
                                ? t.searchModal.badgeLink
                                : t.searchModal.badgeIsbn,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                  onChanged: _updateQuery,
                  onSubmitted: (command) {
                    if (command.query != _query || command.prefix != null) {
                      _updateQuery(command);
                    } else {
                      _searchExternal();
                    }
                  },
                ),
              ),
              IconButton.outlined(
                key: const ValueKey('omni-external-trigger'),
                onPressed: _canSearchExternal && _draft == null
                    ? () => _searchExternal(forceRefresh: true)
                    : null,
                tooltip: t.searchModal.refreshResultsTooltip,
                icon: const Icon(LucideIcons.refreshCw, size: 16),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          if (!_settingsOnly)
            Row(
              spacing: 6,
              children: [
                Expanded(
                  flex: 2,
                  child: TsundokuSelect<String>(
                    id: 'search-modal-category',
                    height: 34,
                    value: _activeType,
                    options: [
                      for (final cat in kSearchCategories)
                        PopoverOption(
                          value: cat,
                          label: _labelForCategory(cat, t),
                        ),
                    ],
                    onChange: (value) =>
                        _changeFilter(() => _setCategory(value)),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: TsundokuSelect<String>(
                    id: 'search-modal-source',
                    height: 34,
                    value: _selectedSource,
                    options: [
                      PopoverOption(value: '', label: t.searchModal.allSources),
                      for (final entry in sources.entries)
                        PopoverOption(value: entry.key, label: entry.value),
                    ],
                    onChange: (value) =>
                        _changeFilter(() => _selectedSource = value),
                  ),
                ),
              ],
            ),
          if (_settingsOnly || _creatorFilter != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: InputChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  _settingsOnly
                      ? t.searchModal.settingsScope
                      : t.searchModal.creatorFilter(name: _creatorFilter!),
                ),
                deleteIcon: const Icon(LucideIcons.x, size: 14),
                onDeleted: () => _changeSearch(() {
                  _settingsOnly = false;
                  _creatorFilter = null;
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildExternalPane(
    Translations t,
    Locale locale,
    List<_SearchRow> rows,
    int selected,
    SearchResultPreviewData? preview,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: _showLocal,
                icon: const Icon(LucideIcons.arrowLeft, size: 15),
                label: Text(t.searchModal.backToLocal),
              ),
              Expanded(
                child: Text(
                  t.searchModal.externalResults,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _withInspector(
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
              child: _buildBody(t, locale, _canSearchExternal, rows, selected),
            ),
            rows,
            preview,
          ),
        ),
      ],
    );
  }

  Widget _withInspector(
    Widget results,
    List<_SearchRow> rows,
    SearchResultPreviewData? preview,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 820 ||
          !rows.any((row) => row.preview != null)) {
        return results;
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 67, child: results),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(
            flex: 33,
            child: SearchResultInspector(
              key: const ValueKey('omni-search-inspector'),
              result: preview,
            ),
          ),
        ],
      );
    },
  );

  List<_SearchRow> _commandRows(
    SearchCommandDraft draft,
    Map<String, String> aliases,
    Translations t,
    TsundokuTheme theme,
  ) => [
    for (final token in searchCommandSuggestions(
      draft.token,
      aliases,
      includeSettings: true,
    ))
      _commandRow(token, draft, aliases, t, theme),
  ];

  _SearchRow _commandRow(
    String token,
    SearchCommandDraft draft,
    Map<String, String> aliases,
    Translations t,
    TsundokuTheme theme,
  ) {
    final command = parseOmniSearchCommand(token, aliases);
    final target = command.settingsOnly
        ? t.searchModal.settingsScope
        : searchCommandTargetLabels(
            t,
            command.mediaType,
            command.source,
          ).join(' · ');
    void activate() {
      _applyCommand(
        parseOmniSearchCommand(draft.withSuggestion(token), aliases),
      );
      _searchFocusNode.requestFocus();
    }

    return (
      height: 42,
      activate: activate,
      preview: null,
      build: (selected) => _highlightedRow(
        key: ValueKey('omni-command-$token'),
        selected: selected,
        activate: activate,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            spacing: 8,
            children: [
              const Icon(LucideIcons.terminal, size: 15),
              Expanded(
                child: Text(
                  token,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Expanded(
                child: Text(
                  target,
                  key: ValueKey('omni-command-target-$token'),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: theme.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_SearchRow> _localRows(
    OmniLibraryIndex? library,
    Translations t,
    Locale locale,
    TsundokuTheme theme,
  ) {
    final matches = _localMatches(library);
    final settings = _settingsMatches(t);
    final sections = _sectionMatches();
    final recent = _query.trim().isEmpty;
    return [
      if (matches.isNotEmpty) ...[
        _heading(
          recent
              ? t.searchModal.quickSearchRecent
              : t.franchiseNavigation.libraryResults,
          theme,
        ),
        for (final match in matches) _libraryRow(match, t, locale),
      ],
      if (_canSearchExternal)
        _actionRow(
          key: const ValueKey('omni-search-external-action'),
          title: t.searchModal.searchExternalFor(query: _query.trim()),
          subtitle: searchCommandTargetLabels(
            t,
            _activeType == 'all' ? null : _activeType,
            _selectedSource.isEmpty ? null : _selectedSource,
          ).join(' · '),
          icon: LucideIcons.globe,
          activate: () => _searchExternal(),
          theme: theme,
        ),
      if (settings.isNotEmpty || sections.isNotEmpty) ...[
        _heading(t.searchModal.settingsAndSections, theme),
        for (final tab in settings)
          _actionRow(
            title: settingsSearchResultLabel(tab, t),
            icon: LucideIcons.settings2,
            activate: () => widget.onOpenSettings?.call(tab.wire),
            theme: theme,
          ),
        for (final section in sections)
          _actionRow(
            key: ValueKey('omni-section-${section.key}'),
            title: section.value,
            icon: LucideIcons.layoutGrid,
            activate: () => widget.onOpenSection?.call(section.key),
            theme: theme,
          ),
      ],
    ];
  }

  _SearchRow _heading(String label, TsundokuTheme theme) => (
    height: 30,
    activate: null,
    preview: null,
    build: (_) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: theme.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );

  _SearchRow _libraryRow(
    OmniLibraryMatch match,
    Translations t,
    Locale locale,
  ) {
    void open() => _openLibraryItem(match.item);

    return (
      height: QuickSearchResult.height,
      activate: open,
      preview: _libraryPreview(match, t, locale),
      build: (selected) => QuickSearchResult(
        key: ValueKey('library-search-${match.item.id}'),
        item: match.item,
        query: _query,
        alternateTitle: match.alternateTitle,
        active: selected,
        translations: t,
        locale: locale,
        onTap: open,
      ),
    );
  }

  void _openLibraryItem(MediaItem item) {
    widget.onClose();
    if (widget.onOpenLibraryItem case final openItem?) {
      openItem(item);
    } else {
      widget.onNavigateToMedia?.call(item.id);
    }
  }

  SearchResultPreviewData _libraryPreview(
    OmniLibraryMatch match,
    Translations t,
    Locale locale,
  ) {
    final item = match.item;
    final rating = item.userRating ?? item.score;
    final source =
        item.externalSource ??
        item.importSource ??
        item.searchSources.firstOrNull;
    final details = QuickSearchResult.metadata(item, t);
    return (
      id: ('library', item.id),
      title: item.title,
      alternateTitle:
          match.alternateTitle ??
          item.romajiTitle ??
          item.searchTitles.firstOrNull,
      cover: item.coverUrl,
      blurred: item.isCoverBlurred,
      isGroup: item.isGroup,
      summary: [
        if (item.releaseYear case final year? when year > 0) '$year',
        if (item.isGroup)
          _labelForCategory(item.isAnime == true ? 'anime' : item.type.wire, t),
        details,
      ].join(' · '),
      source: source == null
          ? null
          : searchSourceLabels[source.toLowerCase()] ?? source,
      rating: rating == null || rating <= 0
          ? null
          : formatNumber(rating, locale),
      synopsis: _cleanDescription(item.searchSynopsis),
      actionHint: t.searchModal.inspectorOpen,
    );
  }

  _SearchRow _actionRow({
    Key? key,
    required String title,
    String subtitle = '',
    required IconData icon,
    required VoidCallback activate,
    required TsundokuTheme theme,
  }) => (
    height: subtitle.isEmpty ? 44 : 56,
    activate: activate,
    preview: null,
    build: (selected) => _highlightedRow(
      key: key,
      selected: selected,
      activate: activate,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          spacing: 8,
          children: [
            Icon(icon, size: 16, color: theme.accentSoft),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: theme.textMuted, fontSize: 11),
                    ),
                ],
              ),
            ),
            Icon(LucideIcons.arrowUpRight, size: 14, color: theme.textMuted),
          ],
        ),
      ),
    ),
  );

  Widget _highlightedRow({
    Key? key,
    required bool selected,
    required VoidCallback activate,
    required Widget child,
  }) => SearchResultSurface(
    key: key,
    selected: selected,
    onTap: activate,
    child: child,
  );

  Widget _buildResultsList(
    List<_SearchRow> rows,
    int selected,
    String emptyText, {
    Key? key,
  }) {
    if (rows.isEmpty) return Center(child: Text(emptyText));
    return ListView.builder(
      key: key,
      controller: _resultsScroll,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      itemCount: rows.length,
      itemExtentBuilder: (index, _) => rows[index].height,
      itemBuilder: (_, index) {
        final row = rows[index];
        final item = row.build(index == selected);
        final id = row.preview?.id;
        if (id == null) return item;
        return MouseRegion(
          onHover: (_) {
            if (_hoveredPreview != id) setState(() => _hoveredPreview = id);
          },
          onExit: (_) {
            if (isCurrentServerData && _hoveredPreview == id) {
              setState(() => _hoveredPreview = null);
            }
          },
          child: item,
        );
      },
    );
  }

  KeyEventResult _handleNavigation(
    KeyEvent event,
    List<_SearchRow> rows,
    List<int> actions,
    bool commands,
  ) {
    if (event is KeyUpEvent || _previewItem != null) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final enter =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    if (keyboard.isShiftPressed) {
      if (enter && !commands && _canSearchExternal) {
        if (event is KeyDownEvent) _searchExternal();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (actions.isEmpty) return KeyEventResult.ignored;
    final index = _highlighted.clamp(0, actions.length - 1);
    if (enter || commands && key == LogicalKeyboardKey.tab) {
      if (event is KeyDownEvent) rows[actions[index]].activate?.call();
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.arrowDown &&
        key != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    final next =
        (index + (key == LogicalKeyboardKey.arrowDown ? 1 : -1)) %
        actions.length;
    setState(() {
      _highlighted = next;
      _hoveredPreview = null;
    });
    if (_resultsScroll.hasClients) {
      final row = actions[next];
      final top = rows.take(row).fold(0.0, (total, row) => total + row.height);
      final position = _resultsScroll.position;
      final bottom = top + rows[row].height - position.viewportDimension;
      final offset = top < position.pixels
          ? top
          : bottom > position.pixels
          ? bottom
          : position.pixels;
      final target = offset.clamp(0.0, position.maxScrollExtent).toDouble();
      if (target != position.pixels) {
        unawaited(
          _resultsScroll.animateTo(
            target,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    }
    return KeyEventResult.handled;
  }

  Widget _buildPreviewActions(ExternalMedia item, Translations t) {
    final key = _resultKey(item);
    final targetId = _addedId(item);
    final isAdding = _addingKey == key;

    if (targetId != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0x1A10B981),
              side: const BorderSide(color: Color(0x3310B981)),
            ),
            onPressed: isAdding ? null : () => _openAdded(item, targetId),
            icon: isAdding
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFFF43F5E),
                    ),
                  )
                : const Icon(
                    LucideIcons.check,
                    size: 14,
                    color: Color(0xFF34D399),
                  ),
            label: Text(
              isAdding
                  ? t.searchModal.actions.addingToLibrary
                  : t.searchModal.inLibrary,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF34D399),
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0x0AFFFFFF),
              side: const BorderSide(color: Color(0x1AFFFFFF)),
            ),
            onPressed: () => _openAdded(item, targetId),
            icon: const Icon(
              LucideIcons.arrowRight,
              size: 14,
              color: Colors.white,
            ),
            label: Text(
              t.searchModal.preview,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      );
    }

    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: TsundokuTheme.of(context).accentBright,
      ),
      onPressed: isAdding ? null : () => _addResult(item),
      icon: isAdding
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(LucideIcons.plus, size: 14, color: Colors.white),
      label: Text(
        isAdding
            ? t.searchModal.actions.addingToLibrary
            : t.searchModal.actions.addToLibrary,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _failureNotice(Translations t) {
    final theme = TsundokuTheme.of(context);
    final categories = <String>[];
    for (final category in _orderedSearchTypes) {
      final failures = _failedCategories[category];
      if (failures == null) continue;
      final label = _labelForCategory(category, t);
      final names = failures
          .where((id) => id.isNotEmpty)
          .map((id) => searchSourceLabels[id] ?? id)
          .join(', ');
      categories.add(names.isEmpty ? label : '$label ($names)');
    }
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              t.searchFlow.incomplete(categories: categories.join(', ')),
              style: TextStyle(color: theme.warningText),
            ),
            TextButton(
              key: const ValueKey('search-retry-failed'),
              onPressed: _searching ? null : _retryFailedCategories,
              child: Text(
                _searching ? t.searchFlow.wait : t.searchFlow.retry,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    Translations t,
    Locale locale,
    bool canSearch,
    List<_SearchRow> rows,
    int selected,
  ) {
    final results = _buildInnerBody(t, locale, canSearch, rows, selected);
    final error = _addError;
    if (error == null && _failedCategories.isEmpty) return results;
    final notice = SingleChildScrollView(
      primary: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_failedCategories.isNotEmpty) _failureNotice(t),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                _formatErrorMessage(error, locale),
                style: TextStyle(color: TsundokuTheme.of(context).dangerText),
              ),
            ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (_, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
            child: notice,
          ),
          Expanded(child: results),
        ],
      ),
    );
  }

  Widget _buildInnerBody(
    Translations t,
    Locale locale,
    bool canSearch,
    List<_SearchRow> rows,
    int selected,
  ) {
    if (!canSearch) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 48,
              width: 48,
              decoration: BoxDecoration(
                color: const Color(0x0FFFFFFF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                LucideIcons.search,
                size: 22,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t.searchModal.emptyQueryTitle,
              style: const TextStyle(
                fontSize: 14,
                color: Color(0xFF94A3B8),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              t.searchModal.emptyQueryHint,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ],
        ),
      );
    }

    if (_searching && _activeType != 'all' && _results.isEmpty) {
      return _buildSkeletons();
    }

    if (_searchError != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _formatErrorMessage(_searchError, locale),
              style: const TextStyle(fontSize: 14, color: Color(0xFFFECDD3)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              t.searchModal.errorHint,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    if (_results.isEmpty && !_searching) {
      if (_failedCategories.isNotEmpty) return const SizedBox.shrink();
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              t.searchModal.emptyTitle,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              t.searchModal.emptyHint,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ],
        ),
      );
    }

    return _buildResultsList(
      rows,
      selected,
      t.searchModal.emptyTitle,
      key: ValueKey(
        _activeType == 'all' ? 'search-grouped' : 'search-cat-$_activeType',
      ),
    );
  }

  Widget _buildSkeletons({bool shrinkWrap = false}) {
    return ListView.separated(
      controller: shrinkWrap ? null : _skeletonsScrollController,
      padding: shrinkWrap ? EdgeInsets.zero : const EdgeInsets.only(right: 14),
      shrinkWrap: shrinkWrap,
      primary: shrinkWrap ? false : null,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      itemCount: 3,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, _) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: [
              Container(
                width: QuickSearchResult.posterSize.width,
                height: QuickSearchResult.posterSize.height,
                decoration: BoxDecoration(
                  color: const Color(0x14FFFFFF),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 140,
                      height: 16,
                      decoration: BoxDecoration(
                        color: const Color(0x14FFFFFF),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      height: 12,
                      decoration: BoxDecoration(
                        color: const Color(0x14FFFFFF),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 200,
                      height: 12,
                      decoration: BoxDecoration(
                        color: const Color(0x14FFFFFF),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<_SearchRow> _externalRows(
    Translations t,
    Locale locale,
    TsundokuTheme theme,
    OmniLibraryIndex? library,
  ) {
    final disabled = _availableSources
        .where((item) => !item.isEnabled)
        .expand((item) => [item.id.toLowerCase(), item.name.toLowerCase()])
        .toSet();
    final grouped = _activeType == 'all';
    final rows = <_SearchRow>[];
    for (final category in grouped ? _orderedSearchTypes : [_activeType]) {
      final items = grouped
          ? _resultsByCategory[category] ?? const <ExternalMedia>[]
          : _results;
      if (grouped && items.isEmpty && _loadingByCategory[category] == true) {
        rows.add(_heading(_labelForCategory(category, t), theme));
        rows.add((
          height: 273,
          activate: null,
          preview: null,
          build: (_) => _buildSkeletons(shrinkWrap: true),
        ));
        continue;
      }
      if (items.isEmpty) continue;
      if (grouped) rows.add(_heading(_labelForCategory(category, t), theme));
      for (final item in grouped ? items.take(5) : items) {
        rows.add(_externalRow(item, t, locale, disabled, library));
      }
      if (grouped) {
        rows.add(
          _actionRow(
            key: ValueKey('search-more-$category'),
            title: t.searchModal.showMoreCount(count: items.length),
            icon: LucideIcons.chevronRight,
            activate: () => _changeFilter(() => _setCategory(category)),
            theme: theme,
          ),
        );
      }
    }
    return rows;
  }

  _SearchRow _externalRow(
    ExternalMedia item,
    Translations t,
    Locale locale,
    Set<String> disabledSources,
    OmniLibraryIndex? library,
  ) {
    final mediaId = _addedId(item);
    final owned = mediaId == null ? null : library?.itemById(mediaId);
    final source = item.externalSource;
    final rating = owned?.userRating ?? owned?.score ?? item.rating;
    final id = ('external', source, _resultKey(item));
    final preview = (
      id: id,
      title: item.title,
      alternateTitle:
          item.originalTitle ?? item.romajiTitle ?? item.synonyms?.firstOrNull,
      cover: item.coverUrl ?? owned?.coverUrl,
      blurred: owned?.isCoverBlurred ?? false,
      isGroup: owned?.isGroup ?? false,
      summary: [
        if (item.releaseYear case final year? when year > 0) '$year',
        if (owned != null)
          QuickSearchResult.metadata(owned, t)
        else ...[
          _labelForCategory(_effectiveType(item), t),
          ?_countLabel(item, t),
        ],
      ].join(' · '),
      source: source == null
          ? null
          : searchSourceLabels[source.toLowerCase()] ?? source,
      rating: rating == null || rating <= 0
          ? null
          : formatNumber(rating, locale),
      synopsis: _cleanDescription(item.description ?? owned?.searchSynopsis),
      actionHint: mediaId == null
          ? t.searchModal.inspectorDetails
          : t.searchModal.inspectorOpen,
    );
    return (
      height: 106,
      preview: preview,
      activate: () {
        if (mediaId == null) {
          _openPreview(item);
        } else {
          _openAdded(item, mediaId);
        }
      },
      build: (selected) => Column(
        children: [
          Expanded(
            child: _buildResultRow(t, item, disabledSources, preview, selected),
          ),
          const Divider(height: 1),
        ],
      ),
    );
  }

  Widget _buildResultRow(
    Translations t,
    ExternalMedia result,
    Set<String> disabledSources,
    SearchResultPreviewData preview,
    bool selected,
  ) {
    final key = _resultKey(result);
    final targetId = _addedId(result);
    final isAdding = _addingKey == key;
    final isNovel =
        result.type == 'book' &&
        (result.mangaFormat == 'light_novel' ||
            result.mangaFormat == 'web_novel' ||
            result.format == 'NOVEL');

    final meta = _metaLine(result);
    final count = _countLabel(result, t);
    return SearchResultSurface(
      key: ValueKey(preview.id),
      selected: selected,
      onTap: () => _openPreview(result),
      onHover: (hovered) {
        if (hovered) {
          _scheduleHoverPrefetch(result);
        } else {
          _cancelHoverPrefetch(result);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cover poster
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: QuickSearchResult.posterSize.width,
                height: QuickSearchResult.posterSize.height,
                color: const Color(0xFF151821),
                child: preview.cover != null && preview.cover!.isNotEmpty
                    ? TsundokuImage(
                        src: preview.cover,
                        blurred: preview.blurred,
                        forceRefresh: _coverForceRefresh,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(
                            LucideIcons.image,
                            size: 24,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      )
                    : const Center(
                        child: Icon(
                          LucideIcons.image,
                          size: 24,
                          color: Color(0xFF64748B),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 16),

            // Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title + Action button
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              result.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            if (result.originalTitle != null &&
                                result.originalTitle!.isNotEmpty)
                              Text(
                                result.originalTitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Add / Added buttons
                      if (targetId != null) ...[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              iconSize: 14,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: EdgeInsets.zero,
                              style: IconButton.styleFrom(
                                minimumSize: const Size.square(32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                backgroundColor: const Color(0x1A10B981),
                                shape: const CircleBorder(
                                  side: BorderSide(color: Color(0x3310B981)),
                                ),
                              ),
                              tooltip: t.searchModal.added,
                              onPressed: isAdding
                                  ? null
                                  : () => _openAdded(result, targetId),
                              icon: isAdding
                                  ? const SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFFF43F5E),
                                      ),
                                    )
                                  : const Icon(
                                      LucideIcons.check,
                                      color: Color(0xFF34D399),
                                    ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              iconSize: 14,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: EdgeInsets.zero,
                              style: IconButton.styleFrom(
                                minimumSize: const Size.square(32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                backgroundColor: const Color(0x0AFFFFFF),
                                shape: const CircleBorder(
                                  side: BorderSide(color: Color(0x1AFFFFFF)),
                                ),
                              ),
                              tooltip: t.searchModal.goToTitle,
                              onPressed: () => _openAdded(result, targetId),
                              icon: const Icon(
                                LucideIcons.arrowRight,
                                color: Color(0xFFA78BFA),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        IconButton(
                          iconSize: 14,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            backgroundColor: const Color(0x0AFFFFFF),
                            shape: const CircleBorder(
                              side: BorderSide(color: Color(0x1AFFFFFF)),
                            ),
                          ),
                          tooltip: t.searchModal.actions.addToLibrary,
                          onPressed: isAdding ? null : () => _addResult(result),
                          icon: isAdding
                              ? const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Color(0xFFA78BFA),
                                  ),
                                )
                              : const Icon(
                                  LucideIcons.plus,
                                  color: Color(0xFF94A3B8),
                                ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),

                  // Badges line
                  Flexible(
                    child: ClipRect(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (result.isDirectUrl == true)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x2610B981),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: const Color(0x6610B981),
                                ),
                              ),
                              child: Text(
                                t.searchModal.foundViaDirectLink,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF6EE7B7),
                                ),
                              ),
                            ),
                          if (result.externalSource != null &&
                              result.externalSource!.isNotEmpty) ...[
                            Builder(
                              builder: (context) {
                                final colors = sourceBadgeColors(
                                  result.externalSource,
                                );
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.bg,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Text(
                                    result.externalSource!,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: colors.text,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                          if (isNovel)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x26A855F7),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: const Color(0x4DA855F7),
                                ),
                              ),
                              child: Text(
                                t.detail.formats.novel,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFD8B4FE),
                                ),
                              ),
                            ),
                          if (result.rating != null &&
                              (result.externalSource == null ||
                                  !disabledSources.contains(
                                    result.externalSource!.toLowerCase(),
                                  )))
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.star,
                                  size: 11,
                                  color: Color(0xFFFBBF24),
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  result.rating!.toStringAsFixed(1),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFFBBF24),
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          if (meta.isNotEmpty)
                            Text(
                              meta,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF94A3B8),
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          if (count != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x14FFFFFF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                count,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF94A3B8),
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // Description clamp
                  if (_cleanDescription(result.description)
                      case final desc?) ...[
                    const SizedBox(height: 3),
                    Text(
                      desc,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: TsundokuTheme.of(context).textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
