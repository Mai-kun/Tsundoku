/// Riverpod state and synchronization for unified settings. The server owns
/// the configuration, the local settings.jsonc mirrors it offline, and
/// SharedPreferences owns device defaults. Only confirmed server values
/// populate the mirror. Setters update state immediately and debounce patches.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api.dart';
import '../api/server_session.dart';
import '../i18n/generated/legacy_shared.g.dart' as legacy;
import '../i18n/index.dart' as app_i18n;
import '../search/search_commands.dart';
import '../theme/visual_preferences.dart';
import '../types/enums.dart';
import '../ui/toast.dart';
import '../../views/category_model.dart';
import 'jsonc.dart';
import 'settings_jsonc_file.dart';
import 'window_geometry.dart';

export 'jsonc.dart' show parseJsonc, stripJsoncSyntax;
export 'window_geometry.dart' show WindowGeometry, clampWindowGeometry;

const String _prefix = 'tsundoku_';
const String _visualKey = 'tsundoku_visual_preferences';
const Set<String> _detailViews = <String>{'detail', 'seasons'};

const String _bookPageMinutesKey = 'tsundoku_reading_book_page_minutes';
const String _mangaChapterMinutesKey = 'tsundoku_reading_manga_chapter_minutes';
const String _castSizeByCategoryKey = 'tsundoku_cast_size_by_category';
const String _staffSizeByCategoryKey = 'tsundoku_staff_size_by_category';
const String _onCloseActionKey = 'tsundoku_on_close_action';
const String _voiceOptionMemoryKey = 'tsundoku_voice_option_memory';
const String _importPresetsKey = 'tsundoku_import_presets';
const String _paceByKindKey = 'tsundoku_pace_by_kind';
const String _windowGeometryKey = 'tsundoku_window_geometry';
const String _sortPrioritiesKey = 'tsundoku_sort_priorities';

const double defaultBookPageMinutes = 1.5;
const double defaultMangaChapterMinutes = 6.0;

/// Debounces writes to the local file and the unified settings endpoint.
const Duration unifiedSyncDebounce = Duration(milliseconds: 600);

/// Pace keys within readingAndPace in settings.jsonc.
const String paceKindEpisode = 'episode';
const String paceKindChapter = 'chapter';
const String paceKindPage = 'page';

/// Import preset for one provider, mirrored under settings.importPresets.
@immutable
class ImportPreset {
  /// The import mode: profile, file, or collector.
  final String mode;
  final String? lastUsername;

  /// Selected source lists and statuses, identified by string IDs.
  final List<String> selectedLists;

  /// Selected MangaLib ecosystem site IDs.
  final List<String> selectedSites;
  final bool skipDuplicates;
  final bool addToList;
  final String? targetListId;

  /// Include custom MangaLib folders.
  final bool? includeCustomFolders;

  /// Synchronize Steam achievements.
  final bool? syncAchievements;

  /// Exclude Steam sessions under two hours.
  final bool? skipShortSessions;

  const ImportPreset({
    this.mode = 'profile',
    this.lastUsername,
    this.selectedLists = const <String>[],
    this.selectedSites = const <String>[],
    this.skipDuplicates = true,
    this.addToList = false,
    this.targetListId,
    this.includeCustomFolders,
    this.syncAchievements,
    this.skipShortSessions,
  });

  factory ImportPreset.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return const ImportPreset();
    List<String> pick(Object? list) =>
        list is List ? list.whereType<String>().toList() : const <String>[];
    return ImportPreset(
      mode: raw['mode'] is String ? raw['mode'] as String : 'profile',
      lastUsername: raw['lastUsername'] is String
          ? raw['lastUsername'] as String
          : null,
      selectedLists: pick(raw['selectedLists']),
      selectedSites: pick(raw['selectedSites']),
      skipDuplicates: raw['skipDuplicates'] is bool
          ? raw['skipDuplicates'] as bool
          : true,
      addToList: raw['addToList'] == true,
      targetListId: raw['targetListId'] is String
          ? raw['targetListId'] as String
          : null,
      includeCustomFolders: raw['includeCustomFolders'] is bool
          ? raw['includeCustomFolders'] as bool
          : null,
      syncAchievements: raw['syncAchievements'] is bool
          ? raw['syncAchievements'] as bool
          : null,
      skipShortSessions: raw['skipShortSessions'] is bool
          ? raw['skipShortSessions'] as bool
          : null,
    );
  }

  ImportPreset copyWith({
    String? mode,
    String? lastUsername,
    List<String>? selectedLists,
    List<String>? selectedSites,
    bool? skipDuplicates,
    bool? addToList,
    String? targetListId,
    bool? includeCustomFolders,
    bool? syncAchievements,
    bool? skipShortSessions,
    bool clearTargetList = false,
    bool clearLastUsername = false,
  }) => ImportPreset(
    mode: mode ?? this.mode,
    lastUsername: clearLastUsername
        ? null
        : (lastUsername ?? this.lastUsername),
    selectedLists: selectedLists ?? this.selectedLists,
    selectedSites: selectedSites ?? this.selectedSites,
    skipDuplicates: skipDuplicates ?? this.skipDuplicates,
    addToList: addToList ?? this.addToList,
    targetListId: clearTargetList ? null : (targetListId ?? this.targetListId),
    includeCustomFolders: includeCustomFolders ?? this.includeCustomFolders,
    syncAchievements: syncAchievements ?? this.syncAchievements,
    skipShortSessions: skipShortSessions ?? this.skipShortSessions,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'mode': mode,
    'lastUsername': lastUsername,
    'selectedLists': selectedLists,
    'selectedSites': selectedSites,
    'skipDuplicates': skipDuplicates,
    'addToList': addToList,
    'targetListId': targetListId,
    'includeCustomFolders': includeCustomFolders,
    'syncAchievements': syncAchievements,
    'skipShortSessions': skipShortSessions,
  };

  @override
  bool operator ==(Object other) =>
      other is ImportPreset &&
      other.mode == mode &&
      other.lastUsername == lastUsername &&
      other.selectedLists.join('\u001f') == selectedLists.join('\u001f') &&
      other.selectedSites.join('\u001f') == selectedSites.join('\u001f') &&
      other.skipDuplicates == skipDuplicates &&
      other.addToList == addToList &&
      other.targetListId == targetListId &&
      other.includeCustomFolders == includeCustomFolders &&
      other.syncAchievements == syncAchievements &&
      other.skipShortSessions == skipShortSessions;

  @override
  int get hashCode => Object.hash(
    mode,
    lastUsername,
    selectedLists.join('\u001f'),
    selectedSites.join('\u001f'),
    skipDuplicates,
    addToList,
    targetListId,
    includeCustomFolders,
    syncAchievements,
    skipShortSessions,
  );
}

/// `type PeopleCardSize = "compact" | "large"`.
enum PeopleCardSize {
  compact('compact'),
  large('large');

  final String wire;
  const PeopleCardSize(this.wire);

  static PeopleCardSize? tryFromWire(String wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }
}

/// `type OnCloseAction = "tray" | "exit" | "ask"`.
enum OnCloseActionPref {
  tray('tray'),
  exit('exit'),
  ask('ask');

  final String wire;
  const OnCloseActionPref(this.wire);

  static OnCloseActionPref? tryFromWire(String wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }
}

/// `type VoiceOptionScope = "watch" | "read"`.
enum VoiceOptionScope {
  watch('watch'),
  read('read');

  final String wire;
  const VoiceOptionScope(this.wire);
}

/// Voice history scope stored under mediaDetail in settings.jsonc.
String voiceScopeKey(VoiceOptionScope scope) =>
    scope == VoiceOptionScope.watch ? 'watch' : 'read';

/// User-remembered combobox options: values the user typed themselves plus
/// their starred picks.
@immutable
class VoiceOptionMemory {
  final List<String> custom;
  final List<String> favorites;

  const VoiceOptionMemory({
    this.custom = const <String>[],
    this.favorites = const <String>[],
  });

  factory VoiceOptionMemory.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return const VoiceOptionMemory();
    List<String> pick(Object? list) =>
        list is List ? list.whereType<String>().toList() : const <String>[];
    final custom = raw['custom'];
    final favorites = raw['favorites'];
    return VoiceOptionMemory(custom: pick(custom), favorites: pick(favorites));
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'custom': custom,
    'favorites': favorites,
  };

  @override
  bool operator ==(Object other) =>
      other is VoiceOptionMemory &&
      other.custom.toString() == custom.toString() &&
      other.favorites.toString() == favorites.toString();

  @override
  int get hashCode => Object.hash(custom, favorites);
}

@immutable
class VoiceOptionMemoryMap {
  final VoiceOptionMemory watch;
  final VoiceOptionMemory read;

  const VoiceOptionMemoryMap({
    this.watch = const VoiceOptionMemory(),
    this.read = const VoiceOptionMemory(),
  });

  VoiceOptionMemory byScope(VoiceOptionScope scope) =>
      scope == VoiceOptionScope.watch ? watch : read;

  VoiceOptionMemoryMap copyWith({
    VoiceOptionMemory? watch,
    VoiceOptionMemory? read,
  }) =>
      VoiceOptionMemoryMap(watch: watch ?? this.watch, read: read ?? this.read);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'watch': watch.toJson(),
    'read': read.toJson(),
  };
}

/// `type PeopleSizeMap = Record<string, PeopleCardSize>`.
typedef PeopleSizeMap = Map<String, PeopleCardSize>;

/// Immutable UI settings snapshot.
@immutable
class UiSettingsState {
  final String lastView;
  final String defaultGroupBy;
  bool get groupByType => defaultGroupBy == 'type';
  final bool homeClampRows;
  final String sortOption;
  final List<SortRule> sortPriorities;
  final List<MediaStatus> statusGroupOrder;
  final String statusFilter;
  final double bookPageMinutes;
  final double mangaChapterMinutes;
  final PeopleSizeMap castSizeByCategory;
  final PeopleSizeMap staffSizeByCategory;

  /// `"completed" | "all"`.
  final String statsScope;
  final OnCloseActionPref onCloseAction;
  final VoiceOptionMemoryMap voiceOptionMemory;
  final String appIcon;
  final bool quotesNotesSideBySide;
  final double quotesNotesRatio;
  final Map<String, String>? _searchAliases;
  final bool autoExternalSearch;

  Map<String, String> get searchAliases =>
      _searchAliases ?? defaultSearchAliases;

  final VisualPreferences visualPreferences;
  final bool visualReplacementRequired;

  /// Legacy server compatibility field, independent of device appearance.
  final String theme;

  /// Import presets by provider.
  final Map<String, ImportPreset> importPresets;

  /// Selected pace for each progress type: episode, chapter, or page.
  final Map<String, int> paceByKind;

  /// Saved window bounds.
  final WindowGeometry window;

  /// Indicates whether settings were loaded from the server or local mirror.
  final bool isLoaded;

  const UiSettingsState({
    this.lastView = 'home',
    this.defaultGroupBy = 'status',
    this.homeClampRows = true,
    this.sortOption = 'newest',
    this.sortPriorities = defaultSortPriorities,
    this.statusGroupOrder = defaultStatusGroupOrder,
    this.statusFilter = 'all',
    this.bookPageMinutes = defaultBookPageMinutes,
    this.mangaChapterMinutes = defaultMangaChapterMinutes,
    this.castSizeByCategory = const <String, PeopleCardSize>{},
    this.staffSizeByCategory = const <String, PeopleCardSize>{},
    this.statsScope = 'completed',
    this.onCloseAction = OnCloseActionPref.ask,
    this.voiceOptionMemory = const VoiceOptionMemoryMap(),
    this.appIcon = 'default',
    this.quotesNotesSideBySide = true,
    this.quotesNotesRatio = 0.5,
    this._searchAliases,
    this.autoExternalSearch = true,
    this.visualPreferences = const VisualPreferences(),
    this.visualReplacementRequired = false,
    this.theme = 'obsidian',
    this.importPresets = const <String, ImportPreset>{},
    this.paceByKind = const <String, int>{},
    this.window = const WindowGeometry(),
    this.isLoaded = false,
  });

  UiSettingsState copyWith({
    String? lastView,
    String? defaultGroupBy,
    bool? homeClampRows,
    String? sortOption,
    List<SortRule>? sortPriorities,
    List<MediaStatus>? statusGroupOrder,
    String? statusFilter,
    double? bookPageMinutes,
    double? mangaChapterMinutes,
    PeopleSizeMap? castSizeByCategory,
    PeopleSizeMap? staffSizeByCategory,
    String? statsScope,
    OnCloseActionPref? onCloseAction,
    VoiceOptionMemoryMap? voiceOptionMemory,
    String? appIcon,
    bool? quotesNotesSideBySide,
    double? quotesNotesRatio,
    Map<String, String>? searchAliases,
    bool? autoExternalSearch,
    VisualPreferences? visualPreferences,
    bool? visualReplacementRequired,
    String? theme,
    Map<String, ImportPreset>? importPresets,
    Map<String, int>? paceByKind,
    WindowGeometry? window,
    bool? isLoaded,
  }) => UiSettingsState(
    lastView: lastView ?? this.lastView,
    defaultGroupBy: defaultGroupBy ?? this.defaultGroupBy,
    homeClampRows: homeClampRows ?? this.homeClampRows,
    sortOption: sortOption ?? this.sortOption,
    sortPriorities: sortPriorities ?? this.sortPriorities,
    statusGroupOrder: statusGroupOrder ?? this.statusGroupOrder,
    statusFilter: statusFilter ?? this.statusFilter,
    bookPageMinutes: bookPageMinutes ?? this.bookPageMinutes,
    mangaChapterMinutes: mangaChapterMinutes ?? this.mangaChapterMinutes,
    castSizeByCategory: castSizeByCategory ?? this.castSizeByCategory,
    staffSizeByCategory: staffSizeByCategory ?? this.staffSizeByCategory,
    statsScope: statsScope ?? this.statsScope,
    onCloseAction: onCloseAction ?? this.onCloseAction,
    voiceOptionMemory: voiceOptionMemory ?? this.voiceOptionMemory,
    appIcon: appIcon ?? this.appIcon,
    quotesNotesSideBySide: quotesNotesSideBySide ?? this.quotesNotesSideBySide,
    quotesNotesRatio: quotesNotesRatio ?? this.quotesNotesRatio,
    searchAliases: searchAliases ?? this.searchAliases,
    autoExternalSearch: autoExternalSearch ?? this.autoExternalSearch,
    visualPreferences: visualPreferences ?? this.visualPreferences,
    visualReplacementRequired:
        visualReplacementRequired ?? this.visualReplacementRequired,
    theme: theme ?? this.theme,
    importPresets: importPresets ?? this.importPresets,
    paceByKind: paceByKind ?? this.paceByKind,
    window: window ?? this.window,
    isLoaded: isLoaded ?? this.isLoaded,
  );
}

class UiSettingsController extends Notifier<UiSettingsState> {
  final SharedPreferences? _initialPrefs;
  final SettingsJsoncFileStore? _fileStoreOverride;
  final Duration _syncDebounce;

  // The committed snapshot is the only source for export and the disk mirror.
  final _queuedPatches = <Map<String, dynamic>>[];
  Map<String, dynamic>? _failedPatch;
  bool _mirrorFailed = false;
  int _snapshotRevision = 0;
  Future<void>? _initialLoad;
  Map<String, dynamic> _unified = <String, dynamic>{};
  Map<String, dynamic> _pendingUnifiedPatch = <String, dynamic>{};
  int _unifiedSession = 0;
  Future<void>? _unifiedLoad;
  bool _unifiedLoaded = false;
  int _readingRevision = 0;
  ReadingSettings? _pendingReading;
  Timer? _syncTimer;
  Future<void>? _syncInFlight;
  Future<void>? _mirrorWrite;
  UiSettingsState? _deviceSettings;
  bool _localServer = true;
  Future<void>? _deviceWrite;
  VisualPreferenceRecord? _confirmedVisual;
  final _deviceEdits = <String, Object>{};
  bool _applyingLocale = false;

  bool get _inProfile =>
      _unifiedSession != 0 ||
      ref.read(serverSessionProvider).connection?.profileId != null;

  UiSettingsController([
    this._initialPrefs,
    this._fileStoreOverride,
    this._syncDebounce = unifiedSyncDebounce,
  ]);

  @override
  UiSettingsState build() {
    ref.onDispose(disposeWatchers);
    ref.listen(app_i18n.i18nProvider, (_, next) {
      if (!_applyingLocale) _writeUnifiedAppearance(language: next.wire);
    });
    final prefs = _initialPrefs;
    if (prefs != null) {
      return _readStateFromPrefs(prefs);
    }
    return const UiSettingsState();
  }

  // SharedPreferences persistence.

  Future<SharedPreferences> _prefs() async =>
      _initialPrefs ?? await SharedPreferences.getInstance();

  T _read<T>(SharedPreferences prefs, String key, T fallback) {
    try {
      final raw = prefs.getString(_prefix + key);
      if (raw == null) return fallback;
      return jsonDecode(raw) as T;
    } catch (_) {
      return fallback;
    }
  }

  Future<void> _write<T>(String key, T value) =>
      _persist(_prefix + key, jsonEncode(value));

  /// Only device preferences are shared across profiles. Standalone clients
  /// without a session retain their legacy preferences format.
  Future<void> _persist(String key, Object value) {
    final deviceOnly =
        key == '${_prefix}last_view' ||
        key == '${_prefix}status_filter' ||
        key == 'stats_scope' ||
        key == _onCloseActionKey;
    if (!ref.mounted) return Future.value();
    if (!deviceOnly && (_inProfile || _unifiedLoaded)) return Future.value();
    final edit = Object();
    _deviceEdits[key] = edit;
    final session = _unifiedSession;
    Future<void> write() async {
      SharedPreferences? prefs;
      try {
        prefs = await _prefs();
        final ok = value is List<String>
            ? await prefs.setStringList(key, value)
            : await prefs.setString(key, value as String);
        if (!ok) throw StateError('Preference write rejected');
      } catch (_) {
        // SharedPreferences mutates its cache before the host acknowledges.
        try {
          await prefs?.reload();
        } catch (_) {
          prefs = null;
        }
        if (!ref.mounted ||
            _deviceEdits[key] != edit ||
            !deviceOnly && session != _unifiedSession) {
          return;
        }
        final stored = prefs == null
            ? _deviceSettings ?? const UiSettingsState()
            : _readStateFromPrefs(prefs);
        state = switch (key) {
          '${_prefix}last_view' => state.copyWith(lastView: stored.lastView),
          '${_prefix}status_filter' => state.copyWith(
            statusFilter: stored.statusFilter,
          ),
          'stats_scope' => state.copyWith(statsScope: stored.statsScope),
          _onCloseActionKey => state.copyWith(
            onCloseAction: stored.onCloseAction,
          ),
          _ =>
            _inProfile || _unifiedLoaded
                ? state
                : stored.copyWith(
                    lastView: state.lastView,
                    statusFilter: state.statusFilter,
                    statsScope: state.statsScope,
                    onCloseAction: state.onCloseAction,
                    visualPreferences: state.visualPreferences,
                    visualReplacementRequired: state.visualReplacementRequired,
                    isLoaded: state.isLoaded,
                  ),
        };
        _reportFailure(local: true);
      } finally {
        if (_deviceEdits[key] == edit) _deviceEdits.remove(key);
      }
    }

    return _enqueueDeviceWrite(write);
  }

  Future<void> _enqueueDeviceWrite(Future<void> Function() write) {
    final previous = _deviceWrite;
    final next = previous == null ? write() : previous.then((_) => write());
    // The caller must see a rejected Apply. Later writes and exit/backup
    // drains still need a successful queue tail to wait on.
    final tail = next.then<void>((_) {}, onError: (Object _) {});
    _deviceWrite = tail;
    return next.whenComplete(() {
      if (identical(_deviceWrite, tail)) _deviceWrite = null;
    });
  }

  VisualPreferenceRecord _readVisual(SharedPreferences prefs) {
    try {
      return VisualPreferenceRecord.decode(prefs.getString(_visualKey));
    } on TypeError {
      // A newer client may change the type of the stored value.
      return const VisualPreferenceRecord.unsupported();
    }
  }

  /// Preview is owned by the picker. Publish only acknowledged device writes,
  /// including those finishing after a profile change.
  Future<void> saveVisualPreferences(
    VisualPreferences value, {
    bool replaceUnsupported = false,
    bool reset = false,
  }) => _enqueueDeviceWrite(() async {
    final prefs = await _prefs();
    final confirmed = _confirmedVisual ??= _readVisual(prefs);
    final raw = confirmed.encode(
      value,
      replaceUnsupported: replaceUnsupported,
      reset: reset,
    );
    try {
      if (!await prefs.setString(_visualKey, raw)) {
        throw StateError('Appearance write rejected');
      }
    } catch (_) {
      try {
        await prefs.reload();
      } catch (_) {
        // Never promote the optimistic SharedPreferences cache on failure.
      }
      rethrow;
    }
    final saved = VisualPreferenceRecord.decode(raw);
    _confirmedVisual = saved;
    if (!ref.mounted) return;
    state = state.copyWith(
      visualPreferences: saved.value,
      visualReplacementRequired: false,
    );
  });

  PeopleSizeMap _readStoredMap(
    SharedPreferences prefs,
    String key, {
    String? legacyKey,
  }) {
    try {
      final parsed =
          prefs.getString(key) ??
          (legacyKey != null ? prefs.getString(legacyKey) : null);
      if (parsed == null) return <String, PeopleCardSize>{};
      final decoded = jsonDecode(parsed);
      if (decoded is! Map<String, dynamic>) return <String, PeopleCardSize>{};
      return decoded.map(
        (k, v) => MapEntry(
          k,
          PeopleCardSize.tryFromWire(v as String? ?? '') ??
              PeopleCardSize.large,
        ),
      );
    } catch (_) {
      // Unreadable payload: fall through to an empty map.
      return <String, PeopleCardSize>{};
    }
  }

  Future<void> _writeStoredMap(String key, PeopleSizeMap value) async {
    await _persist(key, jsonEncode(value.map((k, v) => MapEntry(k, v.wire))));
  }

  VoiceOptionMemoryMap _readVoiceOptionMemory(SharedPreferences prefs) {
    try {
      final parsed = prefs.getString(_voiceOptionMemoryKey);
      final decoded = parsed == null
          ? null
          : jsonDecode(parsed) as Map<String, dynamic>?;
      if (decoded == null) return const VoiceOptionMemoryMap();
      return VoiceOptionMemoryMap(
        watch: VoiceOptionMemory.fromJson(decoded['watch']),
        read: VoiceOptionMemory.fromJson(decoded['read']),
      );
    } catch (_) {
      return const VoiceOptionMemoryMap();
    }
  }

  Future<void> _writeVoiceOptionMemory() async {
    await _persist(
      _voiceOptionMemoryKey,
      jsonEncode(state.voiceOptionMemory.toJson()),
    );
  }

  static const _groupModes = {'status', 'type', 'franchise', 'all'};

  UiSettingsState _readStateFromPrefs(SharedPreferences prefs) {
    final visual = _confirmedVisual ??= _readVisual(prefs);
    final device = UiSettingsState(
      visualPreferences: visual.value,
      visualReplacementRequired: visual.replacementRequired,
      lastView: _read<String>(prefs, 'last_view', 'home'),
      statusFilter: _read<String>(prefs, 'status_filter', 'all'),
      statsScope: prefs.getString('stats_scope') == 'all' ? 'all' : 'completed',
      onCloseAction:
          OnCloseActionPref.tryFromWire(
            prefs.getString(_onCloseActionKey) ?? '',
          ) ??
          OnCloseActionPref.ask,
    );
    if (_inProfile) return device;
    return device.copyWith(
      defaultGroupBy:
          _readWire(_read<String>(prefs, 'group_by', ''), _groupModes) ??
          (_read<bool>(prefs, 'group_by_type', false) ? 'type' : 'status'),
      homeClampRows: _read<bool>(prefs, 'home_clamp_rows', true),
      sortOption: _read<String>(prefs, 'sort_option', 'newest'),
      sortPriorities: _readSortPriorities(prefs),
      statusGroupOrder: deserializeStatusGroupOrder(
        prefs.getStringList('${_prefix}status_group_order'),
      ),
      bookPageMinutes: _readStoredNumber(
        prefs,
        _bookPageMinutesKey,
        defaultBookPageMinutes,
      ),
      mangaChapterMinutes: _readStoredNumber(
        prefs,
        _mangaChapterMinutesKey,
        defaultMangaChapterMinutes,
      ),
      castSizeByCategory: _readStoredMap(
        prefs,
        _castSizeByCategoryKey,
        legacyKey: 'tsundoku_cast_size',
      ),
      staffSizeByCategory: _readStoredMap(
        prefs,
        _staffSizeByCategoryKey,
        legacyKey: 'tsundoku_staff_size',
      ),
      voiceOptionMemory: _readVoiceOptionMemory(prefs),
      appIcon: _read<String>(prefs, 'app_icon', 'default'),
      importPresets: _readImportPresets(prefs),
      paceByKind: _readPaceByKind(prefs),
      window: WindowGeometry.fromJson(
        _read<Object?>(prefs, 'window_geometry', null),
      ),
    );
  }

  Map<String, ImportPreset> _readImportPresets(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_importPresetsKey);
      if (raw == null) return <String, ImportPreset>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return <String, ImportPreset>{};
      return decoded.map((k, v) => MapEntry(k, ImportPreset.fromJson(v)));
    } catch (_) {
      return <String, ImportPreset>{};
    }
  }

  Map<String, int> _readPaceByKind(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_paceByKindKey);
      if (raw == null) return <String, int>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return <String, int>{};
      return decoded.map((k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0))
        ..removeWhere((_, v) => v <= 0);
    } catch (_) {
      return <String, int>{};
    }
  }

  /// Loads persisted settings and then applies available server values.
  List<SortRule> _readSortPriorities(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_sortPrioritiesKey);
      if (raw == null || raw.isEmpty) return defaultSortPriorities;
      return deserializeSortPriorities(jsonDecode(raw));
    } catch (_) {
      return defaultSortPriorities;
    }
  }

  Future<void> loadPersisted({bool localServer = true}) =>
      _initialLoad ??= _initialize(localServer);

  Future<void> _initialize(bool localServer) async {
    _localServer = localServer;
    final session = _unifiedSession;
    if (_deviceWrite case final pending?) await pending;
    final prefs = await _prefs();
    if (!ref.mounted || session != _unifiedSession) return;
    _deviceSettings = _readStateFromPrefs(prefs);
    state = _deviceSettings!;
    await load();
    if (!ref.mounted || session != _unifiedSession) return;
    await loadUnified();
  }

  double _readStoredNumber(
    SharedPreferences prefs,
    String key,
    double fallback,
  ) {
    final val = prefs.getString(key);
    if (val == null || val.isEmpty) return fallback;
    final num = double.tryParse(val);
    return (num == null || num <= 0) ? fallback : num;
  }

  // ------------------------------------------------------------------
  // Setters (write → persist).
  // ------------------------------------------------------------------

  /// Keep the underlying restored view when navigation opens a detail deep
  /// link.
  Future<void> setLastView(String view) async {
    if (_detailViews.contains(view)) return;
    state = state.copyWith(lastView: view);
    await _write('last_view', view);
  }

  Future<void> setGroupByType(bool enabled) async {
    await setDefaultGroupBy(enabled ? 'type' : 'status');
    await _write('group_by_type', enabled);
  }

  Future<void> setDefaultGroupBy(String mode) async {
    if (!_groupModes.contains(mode)) return;
    state = state.copyWith(defaultGroupBy: mode);
    _writeUnifiedLibraryView(defaultGroupBy: mode);
    await _write('group_by', mode);
  }

  Future<void> setHomeClampRows(bool enabled) async {
    state = state.copyWith(homeClampRows: enabled);
    _writeUnifiedLibraryView(homeClampRows: enabled);
    await _write('home_clamp_rows', enabled);
  }

  Future<void> setSortOption(String sort) async {
    state = state.copyWith(sortOption: sort);
    // The wire value already encodes the direction for chronological and
    // alphabetical orders.
    final descending = !const {'oldest', 'title'}.contains(sort);
    _writeUnifiedLibraryView(defaultSort: sort, sortDescending: descending);
    await _write('sort_option', sort);
  }

  Future<void> setSortPriorities(List<SortRule> priorities) async {
    final normalized = normalizeSortPriorities(priorities);
    state = state.copyWith(sortPriorities: normalized);
    SortRule? primary;
    for (final rule in normalized) {
      if (rule.enabled) {
        primary = rule;
        break;
      }
    }
    _writeUnifiedLibraryView(
      defaultSort: primary?.criterion.toSortBy().wire,
      sortDescending: primary == null
          ? null
          : primary.direction == SortOrder.desc,
      sortPriorities: [for (final r in normalized) r.toJson()],
    );
    await _persist(
      _sortPrioritiesKey,
      jsonEncode([for (final r in normalized) r.toJson()]),
    );
  }

  Future<void> setStatusFilter(String filter) async {
    state = state.copyWith(statusFilter: filter);
    await _write('status_filter', filter);
  }

  Future<void> setStatusGroupOrder(List<MediaStatus> order) async {
    final normalized = List<MediaStatus>.unmodifiable({
      ...order,
      ...defaultStatusGroupOrder,
    });
    final names = [for (final status in normalized) status.name];
    state = state.copyWith(statusGroupOrder: normalized);
    _writeUnifiedLibraryView(statusGroupOrder: names);
    await _persist('${_prefix}status_group_order', names);
  }

  Future<void> setStatsScope(String scope) async {
    state = state.copyWith(statsScope: scope);
    await _persist('stats_scope', scope);
  }

  /// Local tray behaviour is projected by the server from window.closeBehavior.
  /// A remote server must never receive this device's close preference.
  Future<bool> confirmCloseAction(
    OnCloseActionPref value, {
    required bool localServer,
  }) async {
    final session = _unifiedSession;
    if (!localServer) {
      await setOnCloseAction(value, syncToServer: false);
      return _current(session) && state.onCloseAction == value;
    }
    state = state.copyWith(onCloseAction: value);
    _writeUnifiedWindow(closeBehavior: value.wire);
    await flushUnifiedSync();
    return _current(session) && _readCloseBehavior(_unified) == value.wire;
  }

  Future<void> setOnCloseAction(
    OnCloseActionPref value, {
    bool syncToServer = true,
  }) async {
    state = state.copyWith(onCloseAction: value);
    if (syncToServer) {
      _writeUnifiedWindow(closeBehavior: value.wire);
      if (_inProfile || _unifiedLoaded) return;
    }
    await _persist(_onCloseActionKey, value.wire);
    if (ref.mounted && state.onCloseAction == value) {
      _deviceSettings = _deviceSettings?.copyWith(onCloseAction: value);
    }
  }

  Future<void> setAppIcon(String iconId) async {
    if (state.appIcon == iconId) return;
    state = state.copyWith(appIcon: iconId);
    _writeUnifiedAppearance(appIcon: iconId);
    await _write('app_icon', iconId);
  }

  void setQuotesNotesSideBySide(bool sideBySide) {
    if (state.quotesNotesSideBySide == sideBySide) return;
    state = state.copyWith(quotesNotesSideBySide: sideBySide);
    _writeUnifiedAppearance(quotesNotesSideBySide: sideBySide);
  }

  void setQuotesNotesRatio(double ratio) {
    if (!ratio.isFinite) return;
    final next = ratio.clamp(0.0, 1.0);
    if (state.quotesNotesRatio == next) return;
    state = state.copyWith(quotesNotesRatio: next);
    _writeUnifiedAppearance(quotesNotesRatio: next);
  }

  /// Keep the GET endpoint's merged defaults in the page. Only the reordered
  /// type belongs to this edit, including any hidden offline providers.
  Future<List<String>?> saveSourcePriority(
    String mediaType,
    List<String> providers,
  ) {
    final session = _unifiedSession;
    final ordered = List<String>.of(providers);
    return _ordered(() async {
      if (!_current(session)) return null;
      final api = ref.read(apiClientProvider);
      final saved = await api.patchUnifiedSettings({
        'sourcesAndSearch': {
          'sourcePriorities': {mediaType: ordered},
        },
      });
      if (!_current(session) || saved == null) return null;
      final sources = _mapOrEmpty(saved['sourcesAndSearch']);
      final confirmed = _mapOrEmpty(sources['sourcePriorities'])[mediaType];
      if (confirmed is! List) return null;
      await _accept(saved, api.dio.options.baseUrl);
      return _current(session) ? confirmed.cast<String>() : null;
    });
  }

  void setSearchAliases(Map<String, String> aliases) {
    if (mapEquals(state.searchAliases, aliases)) return;
    state = state.copyWith(searchAliases: Map.unmodifiable(aliases));
    _writeUnifiedSection('sourcesAndSearch', {
      'searchAliases': [
        for (final entry in aliases.entries)
          {'alias': entry.key, 'target': entry.value},
      ],
    });
  }

  void setAutoExternalSearch(bool enabled) {
    if (state.autoExternalSearch == enabled) return;
    state = state.copyWith(autoExternalSearch: enabled);
    _writeUnifiedSection('sourcesAndSearch', {'autoExternalSearch': enabled});
  }

  Future<void> setTheme(String theme) async {
    state = state.copyWith(theme: theme);
    _writeUnifiedAppearance(theme: theme);
    await _persist('${_prefix}theme', theme);
  }

  /// Updates unified settings, saved preferences, and the active locale.
  Future<void> setLanguage(String wire) async {
    if (wire != 'ru' && wire != 'en') return;
    final target = wire == 'en' ? app_i18n.Locale.en : app_i18n.Locale.ru;
    if (ref.read(app_i18n.i18nProvider) != target) {
      await ref.read(app_i18n.i18nProvider.notifier).setLocale(target);
    }
  }

  PeopleCardSize getCastSize(String category) =>
      state.castSizeByCategory[category] ?? PeopleCardSize.large;

  Future<void> setCastSize(String category, PeopleCardSize size) async {
    final next = <String, PeopleCardSize>{
      ...state.castSizeByCategory,
      category: size,
    };
    state = state.copyWith(castSizeByCategory: next);
    _writeUnifiedAppearance(castSizeByCategory: {category: size.wire});
    await _writeStoredMap(_castSizeByCategoryKey, next);
  }

  PeopleCardSize getStaffSize(String category) =>
      state.staffSizeByCategory[category] ?? PeopleCardSize.large;

  Future<void> setStaffSize(String category, PeopleCardSize size) async {
    final next = <String, PeopleCardSize>{
      ...state.staffSizeByCategory,
      category: size,
    };
    state = state.copyWith(staffSizeByCategory: next);
    _writeUnifiedAppearance(staffSizeByCategory: {category: size.wire});
    await _writeStoredMap(_staffSizeByCategoryKey, next);
  }

  VoiceOptionMemory getVoiceOptions(VoiceOptionScope scope) =>
      state.voiceOptionMemory.byScope(scope);

  /// A user-applied value lands in the permanent list and is starred
  /// automatically.
  Future<void> rememberVoiceOption(
    VoiceOptionScope scope,
    String rawValue,
  ) async {
    final value = rawValue.trim();
    if (value.isEmpty) return;
    final current = state.voiceOptionMemory.byScope(scope);
    if (current.favorites.contains(value)) return;
    final next = VoiceOptionMemory(
      custom: current.custom.contains(value)
          ? current.custom
          : [...current.custom, value],
      favorites: [...current.favorites, value],
    );
    state = state.copyWith(
      voiceOptionMemory: scope == VoiceOptionScope.watch
          ? state.voiceOptionMemory.copyWith(watch: next)
          : state.voiceOptionMemory.copyWith(read: next),
    );
    _writeUnifiedMediaDetail(
      custom: (scope, next.custom),
      favorites: (scope, next.favorites),
    );
    await _writeVoiceOptionMemory();
  }

  Future<void> toggleVoiceFavorite(
    VoiceOptionScope scope,
    String rawValue,
  ) async {
    final value = rawValue.trim();
    if (value.isEmpty) return;
    final current = state.voiceOptionMemory.byScope(scope);
    final isFavorite = current.favorites.contains(value);
    final next = VoiceOptionMemory(
      custom: (isFavorite || current.custom.contains(value))
          ? current.custom
          : [...current.custom, value],
      favorites: isFavorite
          ? current.favorites.where((v) => v != value).toList()
          : [...current.favorites, value],
    );
    state = state.copyWith(
      voiceOptionMemory: scope == VoiceOptionScope.watch
          ? state.voiceOptionMemory.copyWith(watch: next)
          : state.voiceOptionMemory.copyWith(read: next),
    );
    _writeUnifiedMediaDetail(
      custom: (scope, next.custom),
      favorites: (scope, next.favorites),
    );
    await _writeVoiceOptionMemory();
  }

  // Import presets by provider.

  ImportPreset getImportPreset(String providerId) =>
      state.importPresets[providerId] ?? const ImportPreset();

  /// Queue only this provider. Legacy standalone clients also store preferences.
  Future<void> setImportPreset(String providerId, ImportPreset preset) async {
    if (getImportPreset(providerId) == preset) return;
    final next = <String, ImportPreset>{
      ...state.importPresets,
      providerId: preset,
    };
    state = state.copyWith(importPresets: next);
    _writeUnifiedSection('importPresets', {providerId: preset.toJson()});
    await _persist(
      _importPresetsKey,
      jsonEncode(next.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }

  // Progress pace under readingAndPace.

  int paceFor(String kind, int fallback) => state.paceByKind[kind] ?? fallback;

  Future<void> setPace(String kind, int value) async {
    if (value <= 0) return;
    final next = <String, int>{...state.paceByKind, kind: value};
    state = state.copyWith(paceByKind: next);
    _writeUnifiedReadingPaceKind(kind, value);
    await _persist(_paceByKindKey, jsonEncode(next));
  }

  // Persisted window geometry.

  /// The window sync widget debounces resize, move, and maximize updates for
  /// 400 milliseconds.
  Future<void> setWindowGeometry(WindowGeometry geometry) async {
    if (geometry == state.window) return;
    state = state.copyWith(window: geometry);
    _writeUnifiedWindow(
      width: geometry.width,
      height: geometry.height,
      x: geometry.x,
      y: geometry.y,
      isMaximized: geometry.isMaximized,
    );
    await _persist(_windowGeometryKey, jsonEncode(geometry.toJson()));
  }

  // Server reading settings take precedence over persisted values.

  Future<void> load() async {
    if (_pendingReading != null) return;
    final session = _unifiedSession;
    final revision = ++_readingRevision;
    final snapshot = _snapshotRevision;
    try {
      final data = await ref.read(apiClientProvider).getReadingSettings();
      if (!ref.mounted ||
          session != _unifiedSession ||
          revision != _readingRevision ||
          snapshot != _snapshotRevision ||
          _pendingReading != null) {
        return;
      }
      final speed = ReadingSettings(
        bookPageMinutes:
            _positiveDouble(data.bookPageMinutes) ?? state.bookPageMinutes,
        mangaChapterMinutes:
            _positiveDouble(data.mangaChapterMinutes) ??
            state.mangaChapterMinutes,
      );
      state = state.copyWith(
        bookPageMinutes: speed.bookPageMinutes,
        mangaChapterMinutes: speed.mangaChapterMinutes,
        isLoaded: true,
      );
    } catch (_) {
      // Keep localStorage / default values if backend is unreachable.
    } finally {
      if (ref.mounted && session == _unifiedSession && !state.isLoaded) {
        state = state.copyWith(isLoaded: true);
      }
    }
  }

  Future<ReadingSettings> setReadingSpeed(
    double bookPageMinutes,
    double mangaChapterMinutes,
  ) async {
    final request = ReadingSettings(
      bookPageMinutes: bookPageMinutes,
      mangaChapterMinutes: mangaChapterMinutes,
    );
    final session = _unifiedSession;
    return _ordered(() async {
      if (!_current(session)) return request;
      return _saveReadingSpeed(request, session);
    });
  }

  Future<ReadingSettings> _saveReadingSpeed(
    ReadingSettings desired,
    int session,
  ) async {
    final previous = ReadingSettings(
      bookPageMinutes: state.bookPageMinutes,
      mangaChapterMinutes: state.mangaChapterMinutes,
    );
    if (_pendingReading == null && desired == previous) return previous;
    final revision = ++_readingRevision;
    _pendingReading = desired;
    state = state.copyWith(
      bookPageMinutes: desired.bookPageMinutes,
      mangaChapterMinutes: desired.mangaChapterMinutes,
    );
    bool isCurrent() =>
        ref.mounted &&
        session == _unifiedSession &&
        revision == _readingRevision;
    late final ReadingSettings saved;
    try {
      saved = await ref.read(apiClientProvider).saveReadingSettings(desired);
    } catch (_) {
      if (isCurrent()) {
        _pendingReading = null;
        state = state.copyWith(
          bookPageMinutes: previous.bookPageMinutes,
          mangaChapterMinutes: previous.mangaChapterMinutes,
        );
      }
      rethrow;
    }
    if (isCurrent()) {
      _pendingReading = null;
      if (saved != desired) {
        state = state.copyWith(
          bookPageMinutes: saved.bookPageMinutes,
          mangaChapterMinutes: saved.mangaChapterMinutes,
        );
      }
      // The reading PUT already updates the server's unified settings.
      _unified = _mergeInto(_unified, {
        'readingAndPace': {
          'bookMinutesPerPage': saved.bookPageMinutes,
          'mangaMinutesPerChapter': saved.mangaChapterMinutes,
        },
      });
      if (_unifiedLoaded) {
        await _mirrorUnified(ref.read(apiClientProvider).dio.options.baseUrl);
      }
      if (isCurrent() && !_inProfile && !_unifiedLoaded) {
        await _persist(_bookPageMinutesKey, saved.bookPageMinutes.toString());
        if (isCurrent()) {
          await _persist(
            _mangaChapterMinutesKey,
            saved.mangaChapterMinutes.toString(),
          );
        }
      }
    }
    return saved;
  }

  void disposeWatchers() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  // Bidirectional synchronization for unified settings.

  SettingsJsoncFileStore get _fileStore =>
      _fileStoreOverride ?? createSettingsJsoncFileStore();

  /// On startup, try the server, then the local file, then defaults.
  /// Successful server reads update the local mirror.
  Future<void> loadUnified() => _unifiedLoad ??= _loadUnified(_unifiedSession);

  void resetUnified() {
    _unifiedSession++;
    _pendingReading = null;
    _initialLoad = null;
    _syncInFlight = null;
    _failedPatch = null;
    _mirrorFailed = false;
    _queuedPatches.clear();
    _restoreLocale(null, reset: true);
    state = UiSettingsState(
      visualPreferences: state.visualPreferences,
      visualReplacementRequired: state.visualReplacementRequired,
      lastView: state.lastView,
      statusFilter: state.statusFilter,
      statsScope: state.statsScope,
      onCloseAction: _deviceSettings?.onCloseAction ?? OnCloseActionPref.ask,
    );
    _deviceSettings = null;
    disposeWatchers();
    _unified = <String, dynamic>{};
    _pendingUnifiedPatch = <String, dynamic>{};
    _unifiedLoaded = false;
    _unifiedLoad = null;
  }

  Future<void> _mirrorUnified(String baseUrl) {
    final store = _fileStore;
    if (store.path == null) return Future<void>.value();
    final session = _unifiedSession;
    final connection = ref.read(serverSessionProvider).connection;
    final snapshot = <String, dynamic>{
      ..._unified,
      '_serverUrl': baseUrl,
      '_profileId': ?connection?.profileId,
      if (connection?.token != null) '_authenticated': true,
    };
    Future<void> persist() async {
      if (!ref.mounted || session != _unifiedSession) return;
      try {
        final saved = await store.write(composeLocalJsonc(snapshot));
        if (_current(session)) _mirrorFailed = !saved;
      } catch (_) {
        if (_current(session)) _mirrorFailed = true;
      }
      if (_current(session) && _mirrorFailed) {
        _reportFailure(local: true);
      }
    }

    final previous = _mirrorWrite;
    final write = previous == null
        ? persist()
        : previous.then((_) => persist());
    final tail = write.then<void>((_) {}, onError: (Object _) {});
    _mirrorWrite = tail;
    return write.whenComplete(() {
      if (identical(_mirrorWrite, tail)) _mirrorWrite = null;
    });
  }

  Future<void> _loadUnified(int session) async {
    final api = ref.read(apiClientProvider);
    final baseUrl = api.dio.options.baseUrl;
    final connection = ref.read(serverSessionProvider).connection;
    final revision = _snapshotRevision;
    final readingRevision = _readingRevision;
    final server = await api.getUnifiedSettings();
    // An authenticated mirror cannot be verified against a credential when
    // the server is unavailable. Use device preferences until it responds.
    final localRaw = server == null && connection?.token == null
        ? await _fileStore.read()
        : null;
    if (!ref.mounted || session != _unifiedSession) return;
    if (revision != _snapshotRevision) {
      // A newer PATCH/import has already supplied a complete snapshot.
      _unifiedLoaded = true;
      if (_pendingUnifiedPatch.isNotEmpty) _scheduleSync();
      return;
    }
    var local = localRaw == null ? null : _tryParseJsoncMap(localRaw);
    final source = local?.remove('_serverUrl');
    final profileId = local?.remove('_profileId');
    final authenticated = local?.remove('_authenticated') == true;
    if (authenticated ||
        source != baseUrl && (source != null || session != 0) ||
        profileId != connection?.profileId) {
      local = null;
    }
    _deviceSettings ??= state;
    final reading = _unified['readingAndPace'];
    _unified = server ?? local ?? _defaultUnified();
    if (readingRevision != _readingRevision &&
        reading is Map<String, dynamic>) {
      _unified = _mergeInto(_unified, {'readingAndPace': reading});
    }
    _applyUnifiedToState();
    if (server != null) await _mirrorUnified(baseUrl);
    if (!ref.mounted || session != _unifiedSession) return;
    _unifiedLoaded = true;
    if (_pendingUnifiedPatch.isNotEmpty) _scheduleSync();
  }

  /// Only a confirmed server import may replace the active snapshot.
  Future<String?> applyImportedJsonc(String raw) async {
    final parsed = _tryParseJsoncMap(raw);
    if (parsed == null) return ref.read(app_i18n.tProvider).errors.invalidJsonc;
    final aliases = _mapOrEmpty(parsed['sourcesAndSearch'])['searchAliases'];
    if (aliases != null && readSearchAliases(aliases) == null) {
      return ref.read(app_i18n.tProvider).searchAliases.invalidConfig;
    }
    final session = _unifiedSession;
    final failure = ref.read(app_i18n.tProvider).toast.descRetry;
    // Capture pending changes now. Later edits must follow the import.
    _failedPatch = null;
    unawaited(flushUnifiedSync());
    return _ordered(() async {
      if (!_current(session)) return failure;
      final api = ref.read(apiClientProvider);
      Map<String, dynamic>? saved;
      try {
        saved = await api.importUnifiedSettings(raw);
      } catch (_) {
        return failure;
      }
      if (!_current(session) || saved == null) return failure;
      _failedPatch = null;
      await _accept(saved, api.dio.options.baseUrl);
      return _current(session) ? null : failure;
    });
  }

  /// Provides current settings for export when the server is unavailable.
  Map<String, dynamic> unifiedSnapshot() => _mergeInto({}, _unified);

  Map<String, dynamic>? _tryParseJsoncMap(String raw) {
    try {
      final parsed = parseJsonc(raw);
      return parsed is Map<String, dynamic> ? parsed : null;
    } catch (_) {
      return null;
    }
  }

  /// Overlays incoming settings on the base. Merge keys inside each section
  /// and replace other values.
  Map<String, dynamic> _mergeInto(
    Map<String, dynamic> base,
    Map<String, dynamic> incoming,
  ) {
    final merged = Map<String, dynamic>.of(base);
    incoming.forEach((key, value) {
      final current = merged[key];
      if (current is Map<String, dynamic> && value is Map<String, dynamic>) {
        merged[key] = _mergeInto(current, value);
      } else {
        merged[key] = value is Map || value is List
            ? jsonDecode(jsonEncode(value))
            : value;
      }
    });
    return merged;
  }

  /// Hydrates the settings state while retaining saved values for fields
  /// missing from the server.
  void _applyUnifiedToState() {
    var effective = _unified;
    for (final patch in _queuedPatches) {
      effective = _mergeInto(effective, patch);
    }
    effective = _mergeInto(effective, _pendingUnifiedPatch);
    final device = _deviceSettings ?? const UiSettingsState();
    final window = WindowGeometry.fromJson(effective['window']);
    final appearance = _mapOrEmpty(effective['appearance']);
    final reading = _mapOrEmpty(effective['readingAndPace']);
    final library = _mapOrEmpty(effective['libraryView']);
    final sources = _mapOrEmpty(effective['sourcesAndSearch']);
    final presetsRaw = effective['importPresets'];
    final media = _mapOrEmpty(effective['mediaDetail']);
    final custom = _mapOrEmpty(media['customVoiceOptions']);
    final favorites = _mapOrEmpty(media['voiceFavorites']);
    VoiceOptionMemory voice(String scope) => VoiceOptionMemory.fromJson({
      'custom': custom[scope],
      'favorites': favorites[scope],
    });

    final presets = <String, ImportPreset>{};
    if (presetsRaw is Map<String, dynamic>) {
      presetsRaw.forEach((key, value) {
        presets[key] = ImportPreset.fromJson(value);
      });
    }

    final pace = <String, int>{};
    void paceFrom(String key, Object? raw) {
      final value = raw is num ? raw.toInt() : int.tryParse('$raw');
      if (value != null && value > 0) pace[key] = value;
    }

    paceFrom(paceKindEpisode, reading['defaultEpisodePace']);
    paceFrom(paceKindChapter, reading['defaultChapterPace']);
    paceFrom(paceKindPage, reading['defaultPagePace']);

    final closeBehavior =
        OnCloseActionPref.tryFromWire(_readCloseBehavior(effective)) ??
        device.onCloseAction;
    final castSize = _readPeopleSizeMap(appearance['castSizeByCategory']);
    final staffSize = _readPeopleSizeMap(appearance['staffSizeByCategory']);
    final quotesNotesSideBySide = appearance['quotesNotesSideBySide'];
    final quotesNotesRatio = appearance['quotesNotesRatio'];

    state = state.copyWith(
      onCloseAction: _localServer ? closeBehavior : device.onCloseAction,
      window: window,
      castSizeByCategory:
          castSize != null && (castSize.isNotEmpty || _unifiedSession != 0)
          ? castSize
          : device.castSizeByCategory,
      staffSizeByCategory:
          staffSize != null && (staffSize.isNotEmpty || _unifiedSession != 0)
          ? staffSize
          : device.staffSizeByCategory,
      appIcon:
          _readWire(appearance['appIcon'], const {'default', 'alt'}) ??
          device.appIcon,
      quotesNotesSideBySide: quotesNotesSideBySide is bool
          ? quotesNotesSideBySide
          : true,
      quotesNotesRatio: quotesNotesRatio is num && quotesNotesRatio.isFinite
          ? quotesNotesRatio.toDouble().clamp(0.0, 1.0)
          : 0.5,
      searchAliases:
          readSearchAliases(sources['searchAliases']) ?? defaultSearchAliases,
      autoExternalSearch: sources['autoExternalSearch'] != false,
      theme: _readWire(appearance['theme'], const {'obsidian'}) ?? device.theme,
      voiceOptionMemory: media.isEmpty
          ? device.voiceOptionMemory
          : VoiceOptionMemoryMap(watch: voice('watch'), read: voice('read')),
      importPresets: presetsRaw is Map ? presets : device.importPresets,
      paceByKind: pace.isNotEmpty ? pace : device.paceByKind,
      sortOption:
          _mapServerSort('${library['defaultSort'] ?? ''}') ??
          device.sortOption,
      sortPriorities: library['sortPriorities'] is List
          ? deserializeSortPriorities(library['sortPriorities'])
          : device.sortPriorities,
      statusGroupOrder: library['statusGroupOrder'] is List
          ? deserializeStatusGroupOrder(library['statusGroupOrder'])
          : device.statusGroupOrder,
      defaultGroupBy:
          _readWire(library['defaultGroupBy'], _groupModes) ??
          device.defaultGroupBy,
      homeClampRows: library['homeClampRows'] is bool
          ? library['homeClampRows'] as bool
          : device.homeClampRows,
      bookPageMinutes:
          _pendingReading?.bookPageMinutes ??
          _positiveDouble(reading['bookMinutesPerPage']) ??
          state.bookPageMinutes,
      mangaChapterMinutes:
          _pendingReading?.mangaChapterMinutes ??
          _positiveDouble(reading['mangaMinutesPerChapter']) ??
          state.mangaChapterMinutes,
    );

    _restoreLocale(appearance['language']);
  }

  void _restoreLocale(Object? wire, {bool reset = false}) {
    final controller = ref.read(app_i18n.i18nProvider.notifier);
    _applyingLocale = true;
    try {
      controller.showLocale(
        app_i18n.Locale.tryFromWire('$wire') ?? controller.deviceLocale,
        invalidatePending: reset,
      );
    } finally {
      _applyingLocale = false;
    }
  }

  String _readCloseBehavior(Map<String, dynamic> effective) {
    final window = effective['window'];
    if (window is Map<String, dynamic>) {
      return '${window['closeBehavior'] ?? ''}';
    }
    return '';
  }

  Map<String, dynamic> _mapOrEmpty(Object? raw) =>
      raw is Map<String, dynamic> ? raw : <String, dynamic>{};

  PeopleSizeMap? _readPeopleSizeMap(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    return raw.map(
      (k, v) =>
          MapEntry(k, PeopleCardSize.tryFromWire('$v') ?? PeopleCardSize.large),
    );
  }

  String? _readWire(Object? raw, Set<String> allowed) {
    final value = '$raw';
    return allowed.contains(value) ? value : null;
  }

  double? _positiveDouble(Object? raw) {
    final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
    return (value == null || value <= 0) ? null : value;
  }

  /// Converts recognized server sort aliases to client wire values. Unknown
  /// values are ignored.
  String? _mapServerSort(String server) {
    const aliases = <String, String>{
      'updatedAt': 'updated',
      'updated': 'updated',
      'created': 'created',
      'newest': 'newest',
      'oldest': 'oldest',
      'score': 'rating',
      'rating': 'rating',
      'title': 'title',
    };
    return aliases[server];
  }

  // Updates to individual sections of the unified snapshot.

  void _writeUnifiedSection(String name, Map<String, dynamic> changes) {
    final patch = <String, dynamic>{name: changes};
    _failedPatch = null;
    _pendingUnifiedPatch = _mergeInto(_pendingUnifiedPatch, patch);
    _scheduleSync();
  }

  void _writeUnifiedWindow({
    int? width,
    int? height,
    int? x,
    int? y,
    bool? isMaximized,
    String? closeBehavior,
  }) => _writeUnifiedSection('window', {
    'width': ?width,
    'height': ?height,
    if (width != null) 'x': x,
    if (height != null) 'y': y,
    'isMaximized': ?isMaximized,
    'closeBehavior': ?closeBehavior,
  });

  void _writeUnifiedAppearance({
    String? language,
    String? theme,
    String? appIcon,
    bool? quotesNotesSideBySide,
    double? quotesNotesRatio,
    Map<String, String>? castSizeByCategory,
    Map<String, String>? staffSizeByCategory,
  }) => _writeUnifiedSection('appearance', {
    'language': ?language,
    'theme': ?theme,
    'appIcon': ?appIcon,
    'quotesNotesSideBySide': ?quotesNotesSideBySide,
    'quotesNotesRatio': ?quotesNotesRatio,
    'castSizeByCategory': ?castSizeByCategory,
    'staffSizeByCategory': ?staffSizeByCategory,
  });

  void _writeUnifiedLibraryView({
    String? defaultSort,
    bool? sortDescending,
    String? defaultGroupBy,
    bool? homeClampRows,
    List<Map<String, dynamic>>? sortPriorities,
    List<String>? statusGroupOrder,
  }) => _writeUnifiedSection('libraryView', {
    'defaultSort': ?defaultSort,
    'sortDescending': ?sortDescending,
    'defaultGroupBy': ?defaultGroupBy,
    'homeClampRows': ?homeClampRows,
    'sortPriorities': ?sortPriorities,
    'statusGroupOrder': ?statusGroupOrder,
  });

  void _writeUnifiedReadingPaceKind(String kind, int value) {
    final field = switch (kind) {
      paceKindEpisode => 'defaultEpisodePace',
      paceKindChapter => 'defaultChapterPace',
      paceKindPage => 'defaultPagePace',
      _ => null,
    };
    if (field != null) _writeUnifiedSection('readingAndPace', {field: value});
  }

  void _writeUnifiedMediaDetail({
    (VoiceOptionScope, List<String>)? custom,
    (VoiceOptionScope, List<String>)? favorites,
  }) => _writeUnifiedSection('mediaDetail', {
    if (custom != null)
      'customVoiceOptions': {voiceScopeKey(custom.$1): custom.$2},
    if (favorites != null)
      'voiceFavorites': {voiceScopeKey(favorites.$1): favorites.$2},
  });

  void _scheduleSync() {
    if (!_unifiedLoaded) return;
    _syncTimer?.cancel();
    _syncTimer = Timer(_syncDebounce, () => unawaited(flushUnifiedSync()));
  }

  bool _current(int session) => ref.mounted && _unifiedSession == session;

  /// Enqueue only actual operations. A completed future from another clock
  /// zone must never block a later flush. Failures belong to their caller.
  Future<T> _ordered<T>(Future<T> Function() operation) {
    final previous = _syncInFlight;
    final next = previous == null
        ? operation()
        : previous.then((_) => operation());
    final tail = next.then<void>((_) {}, onError: (Object _) {});
    _syncInFlight = tail;
    return next.whenComplete(() {
      if (identical(_syncInFlight, tail)) _syncInFlight = null;
    });
  }

  /// Wait for device saves before draining patches because a confirmed language
  /// choice can enqueue a patch. A rejected edit requires explicit user retry.
  Future<void> flushPendingWrites() async {
    final session = _unifiedSession;
    final locale = ref.read(app_i18n.i18nProvider.notifier);
    if (_deviceWrite case final pending?) await pending;
    if (locale.pendingWrite case final pending?) await pending;
    if (!_current(session)) return;
    if (_failedPatch == null) {
      await flushUnifiedSync();
    } else {
      await _syncInFlight;
    }
  }

  Future<void> flushUnifiedSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
    final session = _unifiedSession;
    final patch = _failedPatch ?? _pendingUnifiedPatch;
    if (patch.isEmpty) {
      if (_mirrorFailed) {
        return _ordered(() async {
          if (_current(session) && _mirrorFailed) {
            await _mirrorUnified(
              ref.read(apiClientProvider).dio.options.baseUrl,
            );
          }
        });
      }
      return _syncInFlight ?? Future<void>.value();
    }
    _failedPatch = null;
    _pendingUnifiedPatch = <String, dynamic>{};
    _queuedPatches.add(patch);
    return _ordered(() async {
      if (!_current(session)) return;
      final api = ref.read(apiClientProvider);
      Map<String, dynamic>? saved;
      try {
        saved = await api.patchUnifiedSettings(patch);
      } catch (_) {
        // Transport errors and rejected API responses both require rollback.
      }
      if (!_current(session)) return;
      _queuedPatches.remove(patch);
      if (saved == null) {
        _applyUnifiedToState();
        if (_queuedPatches.isEmpty && _pendingUnifiedPatch.isEmpty) {
          _failedPatch = patch;
        }
        _reportFailure(retry: patch);
        return;
      }
      await _accept(saved, api.dio.options.baseUrl);
    });
  }

  Future<void> _accept(Map<String, dynamic> saved, String baseUrl) async {
    _snapshotRevision++;
    _unified = saved;
    _applyUnifiedToState();
    await _mirrorUnified(baseUrl);
  }

  void _reportFailure({bool local = false, Map<String, dynamic>? retry}) {
    final t = ref.read(app_i18n.tProvider);
    final session = _unifiedSession;
    ref
        .read(toastStoreProvider.notifier)
        .show(
          ToastOptions(
            title: t.toast.actionFailed,
            description: local
                ? t.settingsModal.storage.clientLocalSettings
                : t.toast.descRetry,
            type: ToastType.error,
            actions: [
              if (retry != null && identical(retry, _failedPatch))
                ToastAction(
                  id: 'retry-settings',
                  label: t.common.retry,
                  onClick: () {
                    if (_current(session) && identical(retry, _failedPatch)) {
                      unawaited(flushUnifiedSync());
                    }
                  },
                ),
            ],
          ),
        );
  }

  /// Writes the local settings mirror with section headings as JSONC comments.
  static String composeLocalJsonc(Map<String, dynamic> config) {
    final buffer = StringBuffer();
    for (final line in legacy.localSettingsPreamble) {
      buffer.writeln(line);
    }
    buffer.writeln('{');
    final keys = config.keys.toList();
    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      final title = legacy.localSettingsSectionTitles[key];
      if (title != null) buffer.writeln('    // ─── $title ───');
      final value = const JsonEncoder.withIndent('    ').convert(config[key]);
      final indented = value.split('\n').join('\n    ');
      buffer.writeln('    ${jsonEncode(key)}: $indented,');
    }
    buffer.writeln('}');
    return buffer.toString();
  }

  Map<String, dynamic> _defaultUnified() => <String, dynamic>{
    '\$schema': './settings.schema.json',
    'window': const WindowGeometry().toJson()
      ..['closeBehavior'] = state.onCloseAction.wire,
    'appearance': <String, dynamic>{
      'language': ref.read(app_i18n.i18nProvider).wire,
      'theme': state.theme,
      'appIcon': state.appIcon,
      'quotesNotesSideBySide': state.quotesNotesSideBySide,
      'quotesNotesRatio': 0.5,
      'castSizeByCategory': state.castSizeByCategory.map(
        (k, v) => MapEntry(k, v.wire),
      ),
      'staffSizeByCategory': state.staffSizeByCategory.map(
        (k, v) => MapEntry(k, v.wire),
      ),
    },
    'importPresets': state.importPresets.map((k, v) => MapEntry(k, v.toJson())),
    'readingAndPace': <String, dynamic>{
      'bookMinutesPerPage': state.bookPageMinutes,
      'mangaMinutesPerChapter': state.mangaChapterMinutes,
      'defaultEpisodePace': state.paceByKind[paceKindEpisode] ?? 2,
      'defaultChapterPace': state.paceByKind[paceKindChapter] ?? 5,
      'defaultPagePace': state.paceByKind[paceKindPage] ?? 20,
    },
    'libraryView': <String, dynamic>{
      'defaultSort': state.sortOption,
      'sortDescending': !const {'oldest', 'title'}.contains(state.sortOption),
      'defaultGroupBy': state.defaultGroupBy,
      'homeClampRows': state.homeClampRows,
    },
  };
}

final uiSettingsProvider =
    NotifierProvider<UiSettingsController, UiSettingsState>(
      UiSettingsController.new,
    );

final searchAliasesProvider = Provider<Map<String, String>>(
  (ref) => ref.watch(uiSettingsProvider.select((state) => state.searchAliases)),
);
