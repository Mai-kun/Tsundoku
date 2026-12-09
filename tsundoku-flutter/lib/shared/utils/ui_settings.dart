/// 1:1 port of `mediatracker-ui/src/shared/utils/uiSettings.svelte.ts`.
///
/// $state-поля → единый Riverpod-стейт [UiSettingsState]; localStorage →
/// shared_preferences (те же ключи `tsundoku_*`); applyAppIcon/applyTheme —
/// браузерные DOM-манипуляции, в Flutter не нужны (решение #13: иконка
/// приложения/тема применяются в AppShell через TsundokuTheme).
///
/// Единый settings.jsonc: контроллер — хаб синхронизации. Сервер
/// (GET/PUT /api/settings/unified) — источник истины; локальный
/// settings.jsonc рядом с tsundoku_flutter.exe — офлайн-зеркало;
/// shared_preferences — мгновенный кэш. Любой setter обновляет стейт и
/// планирует дебаунс-запись (файл + PUT на сервер).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api.dart';
import '../i18n/index.dart' as app_i18n;
import '../types/enums.dart';
import '../../views/category_model.dart';
import 'jsonc.dart';
import 'settings_jsonc_file.dart';
import 'window_geometry.dart';

export 'jsonc.dart' show parseJsonc, stripJsoncSyntax;
export 'window_geometry.dart' show WindowGeometry, clampWindowGeometry;

const String _prefix = 'tsundoku_';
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

/// Дебаунс записи настроек (локальный файл + PUT /api/settings/unified).
const Duration unifiedSyncDebounce = Duration(milliseconds: 600);

/// Ключи темпа в settings.jsonc (readingAndPace).
const String paceKindEpisode = 'episode';
const String paceKindChapter = 'chapter';
const String paceKindPage = 'page';

/// Пресет импорта одного провайдера — зеркало settings.importPresets[id].
@immutable
class ImportPreset {
  /// 'profile' | 'file' | 'collector' (сборщик MangaLib).
  final String mode;
  final String? lastUsername;

  /// Выбранные списки/статусы провайдера (id строками: '1', '2', …).
  final List<String> selectedLists;

  /// Выбранные сайты экосистемы (MangaLib: '1' MangaLib … '5' AnimeLib).
  final List<String> selectedSites;
  final bool skipDuplicates;
  final bool addToList;
  final String? targetListId;

  /// MangaLib: заходить и в пользовательские папки.
  final bool? includeCustomFolders;

  /// Steam: синхронизировать достижения.
  final bool? syncAchievements;

  /// Steam: не учитывать сессии короче двух часов.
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
    List<String> pick(Object? list) => list is List
        ? list.whereType<String>().toList()
        : const <String>[];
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
      targetListId:
          raw['targetListId'] is String ? raw['targetListId'] as String : null,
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
  }) =>
      ImportPreset(
        mode: mode ?? this.mode,
        lastUsername: clearLastUsername ? null : (lastUsername ?? this.lastUsername),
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

/// Ключ voice-памяти в settings.jsonc (mediaDetail): скоуп watch/read.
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
    List<String> pick(Object? list) => list is List
        ? list.whereType<String>().toList()
        : const <String>[];
    final custom = raw['custom'];
    final favorites = raw['favorites'];
    return VoiceOptionMemory(
      custom: pick(custom),
      favorites: pick(favorites),
    );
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
      VoiceOptionMemoryMap(
        watch: watch ?? this.watch,
        read: read ?? this.read,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'watch': watch.toJson(),
        'read': read.toJson(),
      };
}

/// `type PeopleSizeMap = Record<string, PeopleCardSize>`.
typedef PeopleSizeMap = Map<String, PeopleCardSize>;

/// Иммутабельный снимок всех $state-полей UiSettingsService.
@immutable
class UiSettingsState {
  final String lastView;
  final bool groupByType;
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
  /// Color theme id (`ThemeId = "obsidian"`).
  final String theme;
  /// Пресеты импорта по провайдерам (settings.importPresets).
  final Map<String, ImportPreset> importPresets;
  /// Выбранный темп по типу прогресса: episode / chapter / page.
  final Map<String, int> paceByKind;
  /// Геометрия окна из settings.window.
  final WindowGeometry window;
  /// Единые настройки загружены (сервер или локальный файл).
  final bool isLoaded;

  const UiSettingsState({
    this.lastView = 'home',
    this.groupByType = false,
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
    this.theme = 'obsidian',
    this.importPresets = const <String, ImportPreset>{},
    this.paceByKind = const <String, int>{},
    this.window = const WindowGeometry(),
    this.isLoaded = false,
  });

  UiSettingsState copyWith({
    String? lastView,
    bool? groupByType,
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
    String? theme,
    Map<String, ImportPreset>? importPresets,
    Map<String, int>? paceByKind,
    WindowGeometry? window,
    bool? isLoaded,
  }) => UiSettingsState(
    lastView: lastView ?? this.lastView,
    groupByType: groupByType ?? this.groupByType,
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

  /// Живой снимок единых настроек (сырая карта — серверные секции, которые
  /// клиент не трогает, сохраняются при PUT без потерь).
  Map<String, dynamic> _unified = <String, dynamic>{};
  bool _unifiedLoaded = false;
  bool _unifiedDirty = false;
  Timer? _syncTimer;
  Future<void>? _syncInFlight;

  UiSettingsController([
    this._initialPrefs,
    this._fileStoreOverride,
    this._syncDebounce = unifiedSyncDebounce,
  ]);

  @override
  UiSettingsState build() {
    ref.onDispose(disposeWatchers);
    final prefs = _initialPrefs;
    if (prefs != null) {
      return _readStateFromPrefs(prefs, const UiSettingsState());
    }
    return const UiSettingsState();
  }

  // ------------------------------------------------------------------
  // SharedPreferences-хранилище (аналог private read/write).
  // ------------------------------------------------------------------

  Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

  T _read<T>(SharedPreferences prefs, String key, T fallback) {
    try {
      final raw = prefs.getString(_prefix + key);
      if (raw == null) return fallback;
      return jsonDecode(raw) as T;
    } catch (_) {
      return fallback;
    }
  }

  Future<void> _write<T>(String key, T value) async {
    try {
      final prefs = await _prefs();
      await prefs.setString(_prefix + key, jsonEncode(value));
    } catch (_) {
      // try/catch {} из исходника.
    }
  }

  PeopleSizeMap _readStoredMap(
    SharedPreferences prefs,
    String key, {
    String? legacyKey,
  }) {
    try {
      final parsed = prefs.getString(key) ??
          (legacyKey != null ? prefs.getString(legacyKey) : null);
      if (parsed == null) return <String, PeopleCardSize>{};
      final decoded = jsonDecode(parsed);
      if (decoded is! Map<String, dynamic>) return <String, PeopleCardSize>{};
      return decoded.map((k, v) => MapEntry(
          k,
          PeopleCardSize.tryFromWire(v as String? ?? '') ??
              PeopleCardSize.large));
    } catch (_) {
      // Unreadable payload: fall through to an empty map.
      return <String, PeopleCardSize>{};
    }
  }

  Future<void> _writeStoredMap(String key, PeopleSizeMap value) async {
    final prefs = await _prefs();
    await prefs.setString(key, jsonEncode(
      value.map((k, v) => MapEntry(k, v.wire)),
    ));
  }

  VoiceOptionMemoryMap _readVoiceOptionMemory(SharedPreferences prefs) {
    try {
      final parsed = prefs.getString(_voiceOptionMemoryKey);
      final decoded =
          parsed == null ? null : jsonDecode(parsed) as Map<String, dynamic>?;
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
    final prefs = await _prefs();
    await prefs.setString(
        _voiceOptionMemoryKey, jsonEncode(state.voiceOptionMemory.toJson()));
  }

  UiSettingsState _readStateFromPrefs(
    SharedPreferences prefs,
    UiSettingsState base,
  ) {
    return base.copyWith(
      lastView: _read<String>(prefs, 'last_view', 'home'),
      groupByType: _read<bool>(prefs, 'group_by_type', false),
      sortOption: _read<String>(prefs, 'sort_option', 'newest'),
      sortPriorities: _readSortPriorities(prefs),
      statusGroupOrder: deserializeStatusGroupOrder(
        prefs.getStringList('${_prefix}status_group_order'),
      ),
      statusFilter: _read<String>(prefs, 'status_filter', 'all'),
      bookPageMinutes:
          _readStoredNumber(prefs, _bookPageMinutesKey, defaultBookPageMinutes),
      mangaChapterMinutes: _readStoredNumber(
          prefs, _mangaChapterMinutesKey, defaultMangaChapterMinutes),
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
      statsScope: prefs.getString('stats_scope') == 'all' ? 'all' : 'completed',
      onCloseAction: OnCloseActionPref.tryFromWire(
              prefs.getString(_onCloseActionKey) ?? '') ??
          OnCloseActionPref.ask,
      voiceOptionMemory: _readVoiceOptionMemory(prefs),
      appIcon: _read<String>(prefs, 'app_icon', 'default'),
      theme: prefs.getString('$_prefix' 'theme') == 'obsidian'
          ? 'obsidian'
          : 'obsidian',
      importPresets: _readImportPresets(prefs),
      paceByKind: _readPaceByKind(prefs),
      window: WindowGeometry.fromJson(_read<Object?>(prefs, 'window_geometry', null)),
    );
  }

  Map<String, ImportPreset> _readImportPresets(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_importPresetsKey);
      if (raw == null) return <String, ImportPreset>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return <String, ImportPreset>{};
      return decoded.map(
        (k, v) => MapEntry(k, ImportPreset.fromJson(v)),
      );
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

  /// Асинхронная инициализация из persisted-значений + сервера (аналог
  /// конструктора с read*/load()).
  List<SortRule> _readSortPriorities(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_sortPrioritiesKey);
      if (raw == null || raw.isEmpty) return defaultSortPriorities;
      return deserializeSortPriorities(jsonDecode(raw));
    } catch (_) {
      return defaultSortPriorities;
    }
  }

  Future<void> loadPersisted() async {
    final prefs = await _prefs();
    state = _readStateFromPrefs(prefs, state);
    await load();
    await loadUnified();
  }

  double _readStoredNumber(SharedPreferences prefs, String key, double fallback) {
    final val = prefs.getString(key);
    if (val == null || val.isEmpty) return fallback;
    final num = double.tryParse(val);
    return (num == null || num <= 0) ? fallback : num;
  }

  // ------------------------------------------------------------------
  // Setters (write → persist).
  // ------------------------------------------------------------------

  /// setLastView: DETAIL_VIEWS не пишутся (deep-link поверх restored view).
  Future<void> setLastView(String view) async {
    if (_detailViews.contains(view)) return;
    state = state.copyWith(lastView: view);
    await _write('last_view', view);
  }

  Future<void> setGroupByType(bool enabled) async {
    state = state.copyWith(groupByType: enabled);
    await _write('group_by_type', enabled);
    _writeUnifiedLibraryView(defaultGroupBy: enabled ? 'type' : 'status');
  }

  Future<void> setSortOption(String sort) async {
    state = state.copyWith(sortOption: sort);
    await _write('sort_option', sort);
    // Направление зашито в wire-значении: старые/алфавитные — по возрастанию.
    final descending = !const {'oldest', 'title'}.contains(sort);
    _writeUnifiedLibraryView(defaultSort: sort, sortDescending: descending);
  }

  Future<void> setSortPriorities(List<SortRule> priorities) async {
    final normalized = normalizeSortPriorities(priorities);
    state = state.copyWith(sortPriorities: normalized);
    final prefs = await _prefs();
    await prefs.setString(
      _sortPrioritiesKey,
      jsonEncode([for (final r in normalized) r.toJson()]),
    );
    SortRule? primary;
    for (final rule in normalized) {
      if (rule.enabled) {
        primary = rule;
        break;
      }
    }
    _writeUnifiedLibraryView(
      defaultSort: primary?.criterion.toSortBy().wire,
      sortDescending: primary == null ? null : primary.direction == SortOrder.desc,
      sortPriorities: [for (final r in normalized) r.toJson()],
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
    final prefs = await _prefs();
    await prefs.setStringList('${_prefix}status_group_order', names);
  }

  Future<void> setStatsScope(String scope) async {
    state = state.copyWith(statsScope: scope);
    final prefs = await _prefs();
    await prefs.setString('stats_scope', scope);
  }

  Future<void> setOnCloseAction(OnCloseActionPref value) async {
    state = state.copyWith(onCloseAction: value);
    final prefs = await _prefs();
    await prefs.setString(_onCloseActionKey, value.wire);
    _writeUnifiedWindow(closeBehavior: value.wire);
  }

  Future<void> setAppIcon(String iconId) async {
    state = state.copyWith(appIcon: iconId);
    await _write('app_icon', iconId);
    _writeUnifiedAppearance(appIcon: iconId);
    // applyAppIcon: favicon/DOM-манипуляции web — во Flutter не применимы.
  }

  Future<void> setTheme(String theme) async {
    state = state.copyWith(theme: theme);
    final prefs = await _prefs();
    await prefs.setString('$_prefix' 'theme', theme);
    _writeUnifiedAppearance(theme: theme);
    // applyTheme: html[data-theme] — во Flutter применяет TsundokuTheme
    // (AppShell смотрит на theme-поле).
  }

  /// Язык интерфейса: единые настройки +prefs-ключ i18n + живая локаль.
  Future<void> setLanguage(String wire) async {
    if (wire != 'ru' && wire != 'en') return;
    _writeUnifiedAppearance(language: wire);
    final target =
        wire == 'en' ? app_i18n.Locale.en : app_i18n.Locale.ru;
    if (ref.read(app_i18n.i18nProvider) != target) {
      await ref.read(app_i18n.i18nProvider.notifier).setLocale(target);
    }
  }

  PeopleCardSize getCastSize(String category) =>
      state.castSizeByCategory[category] ?? PeopleCardSize.large;

  Future<void> setCastSize(String category, PeopleCardSize size) async {
    final next = <String, PeopleCardSize>{...state.castSizeByCategory, category: size};
    state = state.copyWith(castSizeByCategory: next);
    await _writeStoredMap(_castSizeByCategoryKey, next);
    _writeUnifiedAppearance(
      castSizeByCategory:
          next.map((k, v) => MapEntry(k, v.wire)),
    );
  }

  PeopleCardSize getStaffSize(String category) =>
      state.staffSizeByCategory[category] ?? PeopleCardSize.large;

  Future<void> setStaffSize(String category, PeopleCardSize size) async {
    final next = <String, PeopleCardSize>{...state.staffSizeByCategory, category: size};
    state = state.copyWith(staffSizeByCategory: next);
    await _writeStoredMap(_staffSizeByCategoryKey, next);
    _writeUnifiedAppearance(
      staffSizeByCategory:
          next.map((k, v) => MapEntry(k, v.wire)),
    );
  }

  VoiceOptionMemory getVoiceOptions(VoiceOptionScope scope) =>
      state.voiceOptionMemory.byScope(scope);

  /// A user-applied value lands in the permanent list and is starred
  /// automatically.
  Future<void> rememberVoiceOption(VoiceOptionScope scope, String rawValue) async {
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
    await _writeVoiceOptionMemory();
    _writeUnifiedMediaDetail(
      custom: (scope, next.custom),
      favorites: (scope, next.favorites),
    );
  }

  Future<void> toggleVoiceFavorite(VoiceOptionScope scope, String rawValue) async {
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
    await _writeVoiceOptionMemory();
    _writeUnifiedMediaDetail(
      custom: (scope, next.custom),
      favorites: (scope, next.favorites),
    );
  }

  // ------------------------------------------------------------------
  // Пресеты импорта (settings.importPresets[providerId]).
  // ------------------------------------------------------------------

  ImportPreset getImportPreset(String providerId) =>
      state.importPresets[providerId] ?? const ImportPreset();

  /// Любое изменение выбора в ImportPanel попадает сюда: стейт + prefs +
  /// settings.jsonc (локально и на сервере).
  Future<void> setImportPreset(String providerId, ImportPreset preset) async {
    final next = <String, ImportPreset>{...state.importPresets, providerId: preset};
    state = state.copyWith(importPresets: next);
    final prefs = await _prefs();
    await prefs.setString(_importPresetsKey, jsonEncode(
      next.map((k, v) => MapEntry(k, v.toJson())),
    ));
    _writeUnifiedImportPresets(next);
  }

  // ------------------------------------------------------------------
  // Темп прогресса (чипы [1] [2] [3] [5] → readingAndPace).
  // ------------------------------------------------------------------

  int paceFor(String kind, int fallback) => state.paceByKind[kind] ?? fallback;

  Future<void> setPace(String kind, int value) async {
    if (value <= 0) return;
    final next = <String, int>{...state.paceByKind, kind: value};
    state = state.copyWith(paceByKind: next);
    final prefs = await _prefs();
    await prefs.setString(_paceByKindKey, jsonEncode(next));
    _writeUnifiedReadingPaceKind(kind, value);
  }

  // ------------------------------------------------------------------
  // Геометрия окна (settings.window).
  // ------------------------------------------------------------------

  /// Вызывается из sync-виджета с дебаунсом 400 мс: resize/move/maximize.
  Future<void> setWindowGeometry(WindowGeometry geometry) async {
    if (geometry == state.window) return;
    state = state.copyWith(window: geometry);
    final prefs = await _prefs();
    await prefs.setString(_windowGeometryKey, jsonEncode(geometry.toJson()));
    _writeUnifiedWindow(
      width: geometry.width,
      height: geometry.height,
      x: geometry.x,
      y: geometry.y,
      isMaximized: geometry.isMaximized,
    );
  }

  // ------------------------------------------------------------------
  // load() — серверные ReadingSettings перекрывают persisted-значения.
  // ------------------------------------------------------------------

  Future<void> load() async {
    try {
      final data = await ref.read(apiClientProvider).getReadingSettings();
      var bookPageMinutes = state.bookPageMinutes;
      var mangaChapterMinutes = state.mangaChapterMinutes;
      if (data.bookPageMinutes > 0) {
        bookPageMinutes = data.bookPageMinutes.toDouble();
        final prefs = await _prefs();
        await prefs.setString(_bookPageMinutesKey, '${data.bookPageMinutes}');
      }
      if (data.mangaChapterMinutes > 0) {
        mangaChapterMinutes = data.mangaChapterMinutes.toDouble();
        final prefs = await _prefs();
        await prefs.setString(_mangaChapterMinutesKey, '${data.mangaChapterMinutes}');
      }
      state = state.copyWith(
        bookPageMinutes: bookPageMinutes,
        mangaChapterMinutes: mangaChapterMinutes,
      );
    } catch (_) {
      // Keep localStorage / default values if backend is unreachable.
    } finally {
      state = state.copyWith(isLoaded: true);
    }
  }

  Future<ReadingSettings> setReadingSpeed(
      double bookPageMinutes, double mangaChapterMinutes) async {
    state = state.copyWith(
      bookPageMinutes: bookPageMinutes,
      mangaChapterMinutes: mangaChapterMinutes,
    );
    final prefs = await _prefs();
    await prefs.setString(_bookPageMinutesKey, '$bookPageMinutes');
    await prefs.setString(_mangaChapterMinutesKey, '$mangaChapterMinutes');
    _writeUnifiedReadingAndPace(
      bookMinutesPerPage: bookPageMinutes,
      mangaMinutesPerChapter: mangaChapterMinutes,
    );
    return ref
        .read(apiClientProvider)
        .saveReadingSettings(ReadingSettings(
          bookPageMinutes: bookPageMinutes.toInt(),
          mangaChapterMinutes: mangaChapterMinutes.toInt(),
        ));
  }

  void disposeWatchers() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  // ------------------------------------------------------------------
  // Единый settings.jsonc: загрузка и двусторонняя синхронизация.
  // ------------------------------------------------------------------

  SettingsJsoncFileStore get _fileStore =>
      _fileStoreOverride ?? createSettingsJsoncFileStore();

  /// Стартовая синхронизация: сервер (GET /unified) → иначе локальный файл →
  /// иначе дефолты. Серверный снимок зеркалится в локальный файл.
  Future<void> loadUnified() async {
    if (_unifiedLoaded) return;
    _unifiedLoaded = true;

    final server = await ref.read(apiClientProvider).getUnifiedSettings();
    if (server != null) {
      _unified = _mergeInto(_unified, server);
    } else {
      final localRaw = await _fileStore.read();
      final local = localRaw == null ? null : _tryParseJsoncMap(localRaw);
      if (local != null) {
        _unified = _mergeInto(_unified, local);
      } else {
        _unified = _mergeInto(_unified, _defaultUnified());
      }
    }
    _applyUnifiedToState();
    // Зеркалим актуальный снимок в локальный файл (офлайн-старт, телефон).
    await _fileStore.write(composeLocalJsonc(_unified));
    // Изменения, случившиеся до завершения стартовой загрузки, уходят сейчас.
    if (_unifiedDirty) {
      unawaited(_syncNow());
    }
  }

  /// Импорт settings.jsonc (перенос с другого устройства): применяет всё
  /// локально и отправляет на сервер. Возвращает null при ошибке разбора.
  Future<String?> applyImportedJsonc(String raw) async {
    final parsed = _tryParseJsoncMap(raw);
    if (parsed == null) return 'Файл не является корректным JSON/JSONC.';
    _unified = _mergeInto(_unified, parsed);
    final prefs = await _prefs();
    state = _readStateFromPrefs(prefs, state);
    _applyUnifiedToState();
    await _fileStore.write(composeLocalJsonc(_unified));
    final saved = await ref.read(apiClientProvider).importUnifiedSettings(raw);
    if (saved != null) {
      _unified = _mergeInto(_unified, saved);
    } else {
      // Сервер недоступен — локально применили; уйдёт следующим PUT.
      _unifiedDirty = true;
      _scheduleSync();
    }
    return null;
  }

  /// Текущий снимок единых настроек (для экспорта, если сервер недоступен).
  Map<String, dynamic> unifiedSnapshot() =>
      Map<String, dynamic>.of(_unified);

  Map<String, dynamic>? _tryParseJsoncMap(String raw) {
    try {
      final parsed = parseJsonc(raw);
      return parsed is Map<String, dynamic> ? parsed : null;
    } catch (_) {
      return null;
    }
  }

  /// Сливает [incoming] поверх [base] на глубину секций: вложенные карты
  /// мерджатся по ключам, остальное заменяется.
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

  /// Гидратация Riverpod-стейта из единого снимка. Поля, у которых нет
  /// серверного значения, не трогаются (persisted-значения остаются).
  void _applyUnifiedToState() {
    final window = WindowGeometry.fromJson(_unified['window']);
    final appearance = _mapOrEmpty(_unified['appearance']);
    final reading = _mapOrEmpty(_unified['readingAndPace']);
    final library = _mapOrEmpty(_unified['libraryView']);
    final presetsRaw = _unified['importPresets'];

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
        OnCloseActionPref.tryFromWire(_readCloseBehavior()) ??
            state.onCloseAction;

    state = state.copyWith(
      onCloseAction: closeBehavior,
      window: window,
      castSizeByCategory: _readPeopleSizeMap(appearance['castSizeByCategory']) ?? state.castSizeByCategory,
      staffSizeByCategory: _readPeopleSizeMap(appearance['staffSizeByCategory']) ?? state.staffSizeByCategory,
      appIcon: _readWire(appearance['appIcon'], const {'default', 'alt'}) ?? state.appIcon,
      theme: _readWire(appearance['theme'], const {'obsidian'}) ?? state.theme,
      importPresets: presets.isNotEmpty ? presets : state.importPresets,
      paceByKind: pace.isNotEmpty ? pace : state.paceByKind,
      sortOption: _mapServerSort('${library['defaultSort'] ?? ''}') ?? state.sortOption,
      sortPriorities: library['sortPriorities'] is List
          ? deserializeSortPriorities(library['sortPriorities'])
          : state.sortPriorities,
      statusGroupOrder: library['statusGroupOrder'] is List
          ? deserializeStatusGroupOrder(library['statusGroupOrder'])
          : state.statusGroupOrder,
      groupByType: library['defaultGroupBy'] == 'type'
          ? true
          : library['defaultGroupBy'] == 'status'
              ? false
              : state.groupByType,
      bookPageMinutes: _positiveDouble(reading['bookMinutesPerPage']) ?? state.bookPageMinutes,
      mangaChapterMinutes:
          _positiveDouble(reading['mangaMinutesPerChapter']) ?? state.mangaChapterMinutes,
    );

    // Язык из единых настроек: применяем к i18n, если он там задан и отличается.
    final language = appearance['language'];
    if ((language == 'ru' || language == 'en') &&
        ref.read(app_i18n.i18nProvider).wire != language) {
      unawaited(ref.read(app_i18n.i18nProvider.notifier).setLocale(
            language == 'en' ? app_i18n.Locale.en : app_i18n.Locale.ru,
          ));
    }
  }

  String _readCloseBehavior() {
    final window = _unified['window'];
    if (window is Map<String, dynamic>) {
      return '${window['closeBehavior'] ?? ''}';
    }
    return '';
  }

  Map<String, dynamic> _mapOrEmpty(Object? raw) =>
      raw is Map<String, dynamic> ? raw : <String, dynamic>{};

  PeopleSizeMap? _readPeopleSizeMap(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    return raw.map((k, v) => MapEntry(
        k, PeopleCardSize.tryFromWire('$v') ?? PeopleCardSize.large));
  }

  String? _readWire(Object? raw, Set<String> allowed) {
    final value = '$raw';
    return allowed.contains(value) ? value : null;
  }

  double? _positiveDouble(Object? raw) {
    final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
    return (value == null || value <= 0) ? null : value;
  }

  /// Серверный слаг сортировки → клиентский wire-значение (алиасы
  /// семантических эквивалентов), неизвестные значения игнорируются.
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

  // ---- Точечные обновления секций единого снимка ----

  void _ensureUnified() {
    if (_unified.isNotEmpty) return;
    _unified = _mergeInto(_unified, _defaultUnified());
  }

  Map<String, dynamic> _section(String name) {
    _ensureUnified();
    final existing = _unified[name];
    return existing is Map<String, dynamic>
        ? existing
        : <String, dynamic>{};
  }

  void _writeUnifiedWindow({
    int? width,
    int? height,
    int? x,
    int? y,
    bool? isMaximized,
    String? closeBehavior,
  }) {
    final section = _section('window');
    void set(String key, Object? value) {
      if (value != null) section[key] = value;
    }

    set('width', width);
    set('height', height);
    if (x != null) section['x'] = x;
    if (y != null) section['y'] = y;
    set('isMaximized', isMaximized);
    set('closeBehavior', closeBehavior);
    _unified['window'] = section;
    _scheduleSync();
  }

  void _writeUnifiedAppearance({
    String? language,
    String? theme,
    String? appIcon,
    Map<String, String>? castSizeByCategory,
    Map<String, String>? staffSizeByCategory,
  }) {
    final section = _section('appearance');
    void set(String key, Object? value) {
      if (value != null) section[key] = value;
    }

    set('language', language);
    set('theme', theme);
    set('appIcon', appIcon);
    if (castSizeByCategory != null) section['castSizeByCategory'] = castSizeByCategory;
    if (staffSizeByCategory != null) section['staffSizeByCategory'] = staffSizeByCategory;
    _unified['appearance'] = section;
    _scheduleSync();
  }

  void _writeUnifiedLibraryView({
    String? defaultSort,
    bool? sortDescending,
    String? defaultGroupBy,
    List<Map<String, dynamic>>? sortPriorities,
    List<String>? statusGroupOrder,
  }) {
    final section = _section('libraryView');
    void set(String key, Object? value) {
      if (value != null) section[key] = value;
    }

    set('defaultSort', defaultSort);
    set('sortDescending', sortDescending);
    set('defaultGroupBy', defaultGroupBy);
    if (sortPriorities != null) section['sortPriorities'] = sortPriorities;
    if (statusGroupOrder != null) {
      section['statusGroupOrder'] = statusGroupOrder;
    }
    _unified['libraryView'] = section;
    _scheduleSync();
  }

  void _writeUnifiedReadingAndPace({
    double? bookMinutesPerPage,
    double? mangaMinutesPerChapter,
  }) {
    final section = _section('readingAndPace');
    if (bookMinutesPerPage != null) section['bookMinutesPerPage'] = bookMinutesPerPage;
    if (mangaMinutesPerChapter != null) {
      section['mangaMinutesPerChapter'] = mangaMinutesPerChapter;
    }
    _unified['readingAndPace'] = section;
    _scheduleSync();
  }

  void _writeUnifiedReadingPaceKind(String kind, int value) {
    final section = _section('readingAndPace');
    switch (kind) {
      case paceKindEpisode:
        section['defaultEpisodePace'] = value;
      case paceKindChapter:
        section['defaultChapterPace'] = value;
      case paceKindPage:
        section['defaultPagePace'] = value;
    }
    _unified['readingAndPace'] = section;
    _scheduleSync();
  }

  void _writeUnifiedMediaDetail({
    (VoiceOptionScope, List<String>)? custom,
    (VoiceOptionScope, List<String>)? favorites,
  }) {
    final section = _section('mediaDetail');
    final customMap = section['customVoiceOptions'] is Map<String, dynamic>
        ? Map<String, dynamic>.of(section['customVoiceOptions'] as Map<String, dynamic>)
        : <String, dynamic>{};
    final favoritesMap = section['voiceFavorites'] is Map<String, dynamic>
        ? Map<String, dynamic>.of(section['voiceFavorites'] as Map<String, dynamic>)
        : <String, dynamic>{};
    if (custom != null) customMap[voiceScopeKey(custom.$1)] = custom.$2;
    if (favorites != null) favoritesMap[voiceScopeKey(favorites.$1)] = favorites.$2;
    section['customVoiceOptions'] = customMap;
    section['voiceFavorites'] = favoritesMap;
    _unified['mediaDetail'] = section;
    _scheduleSync();
  }

  void _writeUnifiedImportPresets(Map<String, ImportPreset> presets) {
    _ensureUnified();
    _unified['importPresets'] =
        presets.map((k, v) => MapEntry(k, v.toJson()));
    _scheduleSync();
  }

  // ---- Запись: локальный файл + PUT (дебаунс) ----

  void _scheduleSync() {
    _unifiedDirty = true;
    if (!_unifiedLoaded) {
      // Стартовая загрузка ещё не прошла: ничего не планируем, но грязный
      // флаг стоит — loadUnified вытолкнет изменения сразу после загрузки.
      return;
    }
    _syncTimer?.cancel();
    _syncTimer = Timer(_syncDebounce, () {
      // Цепочка: не начинаем новую запись, пока не закончилась предыдущая.
      final previous = _syncInFlight;
      _syncInFlight = previous == null
          ? _syncNow()
          : previous.whenComplete(() => _syncNow());
    });
  }

  /// Тест-хелпер: сбрасывает дебаунс и синхронизирует немедленно.
  Future<void> flushUnifiedSync() async {
    _syncTimer?.cancel();
    _syncTimer = null;
    if (_syncInFlight != null) {
      await _syncInFlight;
    }
    _syncInFlight = _syncNow();
    await _syncInFlight;
  }

  Future<void> _syncNow() async {
    if (!_unifiedDirty) return;
    _unifiedDirty = false;
    final snapshot = Map<String, dynamic>.of(_unified);
    try {
      await _fileStore.write(composeLocalJsonc(snapshot));
      final saved = await ref.read(apiClientProvider).putUnifiedSettings(snapshot);
      if (saved != null && !_unifiedDirty) {
        // A queued edit is newer than the server's reply to this snapshot.
        _unified = _mergeInto(_unified, saved);
      }
    } catch (_) {
      // Сервер недоступен: локальный файл записан, попробуем при следующем
      // изменении (грязный флаг уже сброшен — это сознательно, чтобы не
      // копить бесконечные ретраи фоновых записей).
      _unifiedDirty = true;
    }
  }

  // ------------------------------------------------------------------
  // Локальный JSONC-композер: секции с русскими заголовками-комментариями.
  // ------------------------------------------------------------------

  static const Map<String, String> _sectionTitles = <String, String>{
    'window': 'Окно приложения',
    'appearance': 'Внешний вид',
    'storage': 'Хранилище',
    'network': 'Сеть и прокси',
    'sourcesAndSearch': 'Источники и поиск',
    'importPresets': 'Пресеты импорта',
    'readingAndPace': 'Чтение и темпы прогресса',
    'mediaDetail': 'Детали тайтла',
    'libraryView': 'Вид библиотеки',
  };

  /// settings.jsonc с комментариями-заголовками секций (локальное зеркало).
  static String composeLocalJsonc(Map<String, dynamic> config) {
    final buffer = StringBuffer();
    buffer.writeln(
        '// Tsundoku — локальное зеркало настроек (JSONC: допустимы // и /* */).');
    buffer.writeln('// Серверный settings.jsonc — источник истины; этот файл');
    buffer.writeln('// нужен для старта без сервера и переноса на другое устройство.');
    buffer.writeln('{');
    final keys = config.keys.toList();
    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      final title = _sectionTitles[key];
      if (title != null) buffer.writeln('    // ─── $title ───');
      final value = const JsonEncoder.withIndent('    ').convert(config[key]);
      final indented = value.split('\n').join('\n    ');
      buffer.writeln('    "$key": $indented,');
    }
    buffer.writeln('}');
    return buffer.toString();
  }

  Map<String, dynamic> _defaultUnified() => <String, dynamic>{
        '\$schema': './settings.schema.json',
        'window': const WindowGeometry().toJson()
          ..['closeBehavior'] = state.onCloseAction.wire,
        'appearance': <String, dynamic>{
          'language': 'ru',
          'theme': state.theme,
          'appIcon': state.appIcon,
          'castSizeByCategory':
              state.castSizeByCategory.map((k, v) => MapEntry(k, v.wire)),
          'staffSizeByCategory':
              state.staffSizeByCategory.map((k, v) => MapEntry(k, v.wire)),
        },
        'importPresets':
            state.importPresets.map((k, v) => MapEntry(k, v.toJson())),
        'readingAndPace': <String, dynamic>{
          'bookMinutesPerPage': state.bookPageMinutes,
          'mangaMinutesPerChapter': state.mangaChapterMinutes,
          'defaultEpisodePace': state.paceByKind[paceKindEpisode] ?? 2,
          'defaultChapterPace': state.paceByKind[paceKindChapter] ?? 5,
          'defaultPagePace': state.paceByKind[paceKindPage] ?? 20,
        },
        'libraryView': <String, dynamic>{
          'defaultSort': state.sortOption,
          'sortDescending':
              !const {'oldest', 'title'}.contains(state.sortOption),
          'defaultGroupBy': state.groupByType ? 'type' : 'status',
        },
      };
}

final uiSettingsProvider =
    NotifierProvider<UiSettingsController, UiSettingsState>(
        UiSettingsController.new);
