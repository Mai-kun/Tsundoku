/// Управление профилями подключений к серверам Tsundoku (`connections.json`
/// рядом с UI-бинарником + fallback в `SharedPreferences`), автопоиск
/// локального сервера (`server-instance.json` + `http://127.0.0.1:5000`) и
/// горячее переключение между серверами со сбросом всех in-memory кэшей.
library;

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/prefetch-details/external_detail_prefetch.dart';
import '../../features/prefetch-details/media_detail_prefetch.dart';
import '../../features/update-progress/optimistic_progress.dart';
import '../../views/category_view.dart' show categoryCache, savedCategoryState;
import '../../views/home_view.dart' show homeCache;
import '../i18n/index.dart';
import '../ui/toast.dart';
import '../utils/progress_debounce.dart';
import '../utils/ui_settings.dart';
import 'api.dart';
import 'jobs_client.dart';
import 'navigation_categories.dart';
import 'server_connections_storage.dart';

const String kDefaultLocalServerUrl = 'http://127.0.0.1:5000';
const String kConnectionsPrefsKey = 'tsundoku_server_connections';

String normalizeServerUrl(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return '';
  if (!RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(value)) {
    final host = Uri.tryParse('https://$value')?.host.toLowerCase() ?? '';
    final scheme = isLoopbackServerHost(host) ? 'http' : 'https';
    value = '$scheme://$value';
  }
  return value.replaceAll(RegExp(r'/+$'), '');
}

bool isValidServerUrl(String raw) {
  final normalized = normalizeServerUrl(raw);
  if (normalized.isEmpty) return false;
  final uri = Uri.tryParse(normalized);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

String defaultProfileNameForUrl(String url) {
  final labels = t.serverConnect;
  final uri = Uri.tryParse(normalizeServerUrl(url));
  if (uri == null || uri.host.isEmpty) return labels.serverName;
  final host = uri.host.toLowerCase();
  if (isLoopbackServerHost(host)) {
    if (!uri.hasPort || uri.port == 5000) {
      return labels.localServer;
    }
    return labels.localPort(port: uri.port);
  }
  return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
}

@immutable
class ServerProfile {
  final String id;
  final String name;
  final String url;
  final String? apiToken;
  final bool isLocalAuto;

  const ServerProfile({
    required this.id,
    required this.name,
    required this.url,
    this.apiToken,
    this.isLocalAuto = false,
  });

  factory ServerProfile.fromJson(Map<String, dynamic> json) {
    final url = normalizeServerUrl(json['url'] as String? ?? '');
    final rawToken = json['apiToken'] as String?;
    final token =
        (rawToken == null || rawToken.trim().isEmpty) ? null : rawToken.trim();
    final rawName = (json['name'] as String? ?? '').trim();
    return ServerProfile(
      id: (json['id'] as String? ?? '').trim().isNotEmpty
          ? (json['id'] as String).trim()
          : url,
      name: rawName.isNotEmpty ? rawName : defaultProfileNameForUrl(url),
      url: url,
      apiToken: token,
      isLocalAuto: json['isLocalAuto'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson({bool includeToken = true}) => <String, dynamic>{
    'id': id,
    'name': name,
    'url': url,
    if (includeToken && apiToken != null && apiToken!.trim().isNotEmpty)
      'apiToken': apiToken!.trim(),
    'isLocalAuto': isLocalAuto,
  };

  ServerProfile copyWith({
    String? id,
    String? name,
    String? url,
    Object? apiToken = _sentinel,
    bool? isLocalAuto,
  }) =>
      ServerProfile(
        id: id ?? this.id,
        name: name ?? this.name,
        url: url ?? this.url,
        apiToken: identical(apiToken, _sentinel)
            ? this.apiToken
            : apiToken as String?,
        isLocalAuto: isLocalAuto ?? this.isLocalAuto,
      );

  static const Object _sentinel = Object();

  @override
  bool operator ==(Object other) =>
      other is ServerProfile &&
      other.id == id &&
      other.name == name &&
      other.url == url &&
      other.apiToken == apiToken &&
      other.isLocalAuto == isLocalAuto;

  @override
  int get hashCode => Object.hash(id, name, url, apiToken, isLocalAuto);
}

@immutable
class ServerConnectionsData {
  final List<ServerProfile> profiles;
  final String? activeProfileId;

  const ServerConnectionsData({
    this.profiles = const <ServerProfile>[],
    this.activeProfileId,
  });

  factory ServerConnectionsData.fromJson(Map<String, dynamic> json) {
    final rawList = json['profiles'];
    final profiles = <ServerProfile>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          final parsed = ServerProfile.fromJson(item);
          if (parsed.url.isNotEmpty) profiles.add(parsed);
        } else if (item is Map) {
          final parsed =
              ServerProfile.fromJson(Map<String, dynamic>.from(item));
          if (parsed.url.isNotEmpty) profiles.add(parsed);
        }
      }
    }
    final activeId = json['activeProfileId'] as String?;
    return ServerConnectionsData(
      profiles: profiles,
      activeProfileId:
          (activeId == null || activeId.trim().isEmpty) ? null : activeId,
    );
  }

  Map<String, dynamic> toJson({bool includeTokens = true}) => <String, dynamic>{
    'activeProfileId': activeProfileId,
    'profiles': profiles
        .map((p) => p.toJson(includeToken: includeTokens))
        .toList(),
  };
}

enum ServerPingStatus { online, unauthorized, offline }

@immutable
class ServerPingResult {
  final ServerPingStatus status;
  final String? errorMessage;

  const ServerPingResult(this.status, [this.errorMessage]);

  bool get isOnline => status == ServerPingStatus.online;
  bool get isUnauthorized => status == ServerPingStatus.unauthorized;
}

typedef ServerPinger = Future<ServerPingResult> Function(
  String url, {
  String? apiToken,
});

Future<ServerPingResult> defaultServerPinger(
  String url, {
  String? apiToken,
  HttpClientAdapter? adapter,
  Duration timeout = const Duration(milliseconds: 2000),
}) async {
  final labels = t.serverConnect;
  final normalized = normalizeServerUrl(url);
  if (!isValidServerUrl(normalized)) {
    return ServerPingResult(ServerPingStatus.offline, labels.enterUrl);
  }

  if (apiToken != null &&
      apiToken.trim().isNotEmpty &&
      !serverUrlAllowsToken(normalized)) {
    return ServerPingResult(
      ServerPingStatus.unauthorized,
      labels.insecureToken,
    );
  }
  final headers = TsundokuApi.authHeadersForToken(apiToken);
  final dio = Dio(BaseOptions(
    baseUrl: normalized,
    headers: headers.isEmpty ? null : Map<String, dynamic>.from(headers),
    followRedirects: headers.isEmpty,
    connectTimeout: timeout,
    receiveTimeout: timeout,
    sendTimeout: timeout,
    validateStatus: (_) => true,
  ));
  if (adapter != null) {
    dio.httpClientAdapter = adapter;
  }

  try {
    var response = await dio.get<dynamic>('/api/settings/sources');
    if (response.statusCode == 404) {
      response = await dio.get<dynamic>('/api/system/sources');
    }

    final code = response.statusCode ?? 0;
    if (code >= 200 && code < 300) {
      return const ServerPingResult(ServerPingStatus.online);
    }
    if (code == 401 || code == 403) {
      return ServerPingResult(
        ServerPingStatus.unauthorized,
        labels.tokenRequired,
      );
    }
    return ServerPingResult(
      ServerPingStatus.offline,
      labels.serverStatusCode(code: code),
    );
  } catch (e) {
    return ServerPingResult(ServerPingStatus.offline, labels.unavailable);
  } finally {
    dio.close(force: true);
  }
}

abstract interface class ServerConnectionsStorage {
  Future<ServerConnectionsData?> load();
  Future<void> save(ServerConnectionsData data);
  Future<List<String>> discoverLocalUrls();
}

class DefaultServerConnectionsStorage implements ServerConnectionsStorage {
  final SharedPreferences? prefsOverride;
  final String? customFilePath;

  const DefaultServerConnectionsStorage({
    this.prefsOverride,
    this.customFilePath,
  });

  Future<SharedPreferences> _prefs() async =>
      prefsOverride ?? await SharedPreferences.getInstance();

  static const _vault = FlutterSecureStorage();
  static const _tokenPrefix = 'tsundoku.profile.';
  static final _sessionTokens = <String, String>{};

  String _tokenKey(ServerProfile profile) =>
      '$_tokenPrefix${Uri.encodeComponent(profile.id)}/${Uri.encodeComponent(profile.url)}';

  ServerConnectionsData? _decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic>
          ? ServerConnectionsData.fromJson(decoded)
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _loadToken(ServerProfile profile) async {
    final key = _tokenKey(profile);
    if (_sessionTokens.containsKey(key)) return _sessionTokens[key];
    if (kIsWeb) return null;
    try {
      return await _vault.read(key: key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ServerConnectionsData?> load() async {
    final file = _decode(
      await readConnectionsJsonFile(customPath: customFilePath),
    );
    final prefs = _decode((await _prefs()).getString(kConnectionsPrefsKey));
    final stored = file ?? prefs;
    if (stored == null) return null;

    final profiles = <ServerProfile>[
      for (final profile in stored.profiles)
        profile.copyWith(
          apiToken: profile.apiToken ?? await _loadToken(profile),
        ),
    ];
    final result = ServerConnectionsData(
      profiles: profiles,
      activeProfileId: stored.activeProfileId,
    );
    final legacyTokens =
        (file?.profiles.any((p) => p.apiToken != null) ?? false) ||
        (prefs?.profiles.any((p) => p.apiToken != null) ?? false);
    if (legacyTokens) await save(result);
    return result;
  }

  @override
  Future<void> save(ServerConnectionsData data) async {
    final liveKeys = <String>{};
    for (final profile in data.profiles) {
      final key = _tokenKey(profile);
      final token = profile.apiToken;
      if (token == null) {
        _sessionTokens.remove(key);
        continue;
      }
      liveKeys.add(key);
      _sessionTokens[key] = token;
      if (!kIsWeb) {
        try {
          await _vault.write(key: key, value: token);
        } catch (_) {
          // A locked/unavailable keyring keeps the credential in this session.
        }
      }
    }
    _sessionTokens.removeWhere((key, _) => !liveKeys.contains(key));
    if (!kIsWeb) {
      try {
        for (final key in (await _vault.readAll()).keys) {
          if (key.startsWith(_tokenPrefix) && !liveKeys.contains(key)) {
            await _vault.delete(key: key);
          }
        }
      } catch (_) {
        // The metadata can still be saved when the OS keyring is unavailable.
      }
    }

    final encoded = const JsonEncoder.withIndent('  ')
        .convert(data.toJson(includeTokens: false));
    await writeConnectionsJsonFile(encoded, customPath: customFilePath);
    try {
      final prefs = await _prefs();
      await prefs.setString(kConnectionsPrefsKey, encoded);
    } catch (_) {
      // Ignore prefs errors in constrained environments.
    }
  }

  @override
  Future<List<String>> discoverLocalUrls() async {
    final discovered = await readDiscoveredServerInstanceUrls();
    final urls = <String>[...discovered];
    if (!urls.contains(kDefaultLocalServerUrl)) {
      urls.add(kDefaultLocalServerUrl);
    }
    return urls;
  }
}

class ServerSessionEpochController extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state += 1;
}

final serverSessionEpochProvider =
    NotifierProvider<ServerSessionEpochController, int>(
        ServerSessionEpochController.new);

@immutable
class ServerConnectionsState {
  final List<ServerProfile> profiles;
  final String? activeProfileId;
  final bool isInitialized;
  final bool needsServerSelection;
  final String? lastConnectionError;

  const ServerConnectionsState({
    this.profiles = const <ServerProfile>[],
    this.activeProfileId,
    this.isInitialized = false,
    this.needsServerSelection = false,
    this.lastConnectionError,
  });

  ServerProfile? get activeProfile {
    if (profiles.isEmpty) return null;
    if (activeProfileId != null) {
      for (final p in profiles) {
        if (p.id == activeProfileId) return p;
      }
    }
    return profiles.first;
  }

  bool get isLocalServer => !kIsWeb && (activeProfile?.isLocalAuto ?? false);

  ServerConnectionsState copyWith({
    List<ServerProfile>? profiles,
    Object? activeProfileId = _sentinel,
    bool? isInitialized,
    bool? needsServerSelection,
    Object? lastConnectionError = _sentinel,
  }) =>
      ServerConnectionsState(
        profiles: profiles ?? this.profiles,
        activeProfileId: identical(activeProfileId, _sentinel)
            ? this.activeProfileId
            : activeProfileId as String?,
        isInitialized: isInitialized ?? this.isInitialized,
        needsServerSelection: needsServerSelection ?? this.needsServerSelection,
        lastConnectionError: identical(lastConnectionError, _sentinel)
            ? this.lastConnectionError
            : lastConnectionError as String?,
      );

  static const Object _sentinel = Object();
}

class ServerConnectionsController extends Notifier<ServerConnectionsState> {
  final ServerConnectionsStorage? _storageOverride;
  final ServerPinger? _pingerOverride;
  static int _idCounter = 0;

  ServerConnectionsController({
    ServerConnectionsStorage? storage,
    ServerPinger? pinger,
  })  : _storageOverride = storage,
        _pingerOverride = pinger;

  ServerConnectionsStorage get _storage =>
      _storageOverride ?? const DefaultServerConnectionsStorage();

  ServerPinger get _pinger => _pingerOverride ?? defaultServerPinger;

  @override
  ServerConnectionsState build() => const ServerConnectionsState();

  String _nextId() =>
      'srv_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${_idCounter++}';

  Future<void> _persist(
    List<ServerProfile> profiles,
    String? activeProfileId,
  ) async {
    await _storage.save(ServerConnectionsData(
      profiles: profiles,
      activeProfileId: activeProfileId,
    ));
  }

  void _applyConnectionProviders(ServerProfile profile) {
    ref.read(apiBaseUrlProvider.notifier).set(profile.url);
    ref
        .read(apiTokenProvider.notifier)
        .set(serverUrlAllowsToken(profile.url) ? profile.apiToken : null);
  }

  void clearAllInMemoryCaches() {
    homeCache.clear();
    categoryCache.clear();
    savedCategoryState.clear();
    ref.read(mediaDetailCacheProvider).clear();
    ref.read(externalDetailsCacheProvider).clear();
    ref.invalidate(optimisticProgressProvider);
    ref.invalidate(toastStoreProvider);
    ref.read(apiClientProvider).invalidateSourcesCache();
    ref.read(jobsClientProvider.notifier).reset();
    ref.read(navigationCategoriesProvider.notifier).reset();
    ref.read(uiSettingsProvider.notifier).resetUnified();
    ref.read(serverSessionEpochProvider.notifier).bump();
  }

  Future<void> resolveStartup({String? cliUrl, String? webOrigin}) async {
    final stored = await _storage.load();
    final existingProfiles =
        List<ServerProfile>.from(stored?.profiles ?? const <ServerProfile>[]);
    String? activeId = stored?.activeProfileId;

    // 1. CLI --url <addr> (запуск сервером): подключиться и обновить «Локальный сервер».
    if (cliUrl != null && cliUrl.trim().isNotEmpty) {
      final normalized = normalizeServerUrl(cliUrl);
      final isLocal =
          isLoopbackServerHost(Uri.parse(normalized).host) ||
          (await _storage.discoverLocalUrls()).contains(normalized);
      final localIdx = existingProfiles.indexWhere(
        (p) => (isLocal && p.isLocalAuto) || p.url == normalized,
      );
      final ServerProfile localProfile;
      if (localIdx >= 0) {
        final prev = existingProfiles[localIdx];
        localProfile = prev.copyWith(
          name: prev.name.isNotEmpty
              ? prev.name
              : ref.read(tProvider).serverConnect.localServer,
          url: normalized,
          isLocalAuto: isLocal,
        );
        existingProfiles[localIdx] = localProfile;
      } else {
        localProfile = ServerProfile(
          id: 'local-auto',
          name: isLocal
              ? ref.read(tProvider).serverConnect.localServer
              : defaultProfileNameForUrl(normalized),
          url: normalized,
          isLocalAuto: isLocal,
        );
        existingProfiles.insert(0, localProfile);
      }

      activeId = localProfile.id;
      await _persist(existingProfiles, activeId);
      _applyConnectionProviders(localProfile);
      state = ServerConnectionsState(
        profiles: existingProfiles,
        activeProfileId: activeId,
        isInitialized: true,
        needsServerSelection: false,
        lastConnectionError: null,
      );
      return;
    }

    // 2. Прямой запуск UI: если есть сохранённые профили, проверяем активный.
    if (existingProfiles.isNotEmpty) {
      ServerProfile active = existingProfiles.first;
      if (activeId != null) {
        for (final p in existingProfiles) {
          if (p.id == activeId) {
            active = p;
            break;
          }
        }
      }
      activeId = active.id;

      final ping = await _pinger(active.url, apiToken: active.apiToken);
      if (ping.isOnline) {
        _applyConnectionProviders(active);
        state = ServerConnectionsState(
          profiles: existingProfiles,
          activeProfileId: activeId,
          isInitialized: true,
          needsServerSelection: false,
          lastConnectionError: null,
        );
        return;
      }

      state = ServerConnectionsState(
        profiles: existingProfiles,
        activeProfileId: activeId,
        isInitialized: true,
        needsServerSelection: true,
        lastConnectionError: ping.errorMessage,
      );
      return;
    }

    if (webOrigin != null && isValidServerUrl(webOrigin)) {
      final normalized = normalizeServerUrl(webOrigin);
      final ping = await _pinger(normalized);
      final profile = ServerProfile(
        id: 'web-origin',
        name: defaultProfileNameForUrl(normalized),
        url: normalized,
      );
      if (ping.isOnline) {
        _applyConnectionProviders(profile);
      }
      if (ping.isOnline || ping.isUnauthorized) {
        state = ServerConnectionsState(
          profiles: [profile],
          activeProfileId: profile.id,
          isInitialized: true,
          needsServerSelection: !ping.isOnline,
          lastConnectionError: ping.errorMessage,
        );
        return;
      }
    }

    // 3. Первый запуск без профилей: автопоиск через server-instance.json и 127.0.0.1:5000.
    final discoveredUrls = await _storage.discoverLocalUrls();
    for (final candidate in discoveredUrls) {
      final ping = await _pinger(candidate);
      if (ping.isOnline) {
        final localProfile = ServerProfile(
          id: 'local-auto',
          name: ref.read(tProvider).serverConnect.localServer,
          url: candidate,
          isLocalAuto: true,
        );
        final profiles = <ServerProfile>[localProfile];
        await _persist(profiles, localProfile.id);
        _applyConnectionProviders(localProfile);
        state = ServerConnectionsState(
          profiles: profiles,
          activeProfileId: localProfile.id,
          isInitialized: true,
          needsServerSelection: false,
          lastConnectionError: null,
        );
        return;
      }
    }

    // 4. Ничего не найдено — показать экран выбора сервера.
    state = const ServerConnectionsState(
      profiles: <ServerProfile>[],
      activeProfileId: null,
      isInitialized: true,
      needsServerSelection: true,
      lastConnectionError: null,
    );
  }

  Future<ServerPingResult> connectAndSaveProfile({
    required String url,
    String? name,
    String? apiToken,
    String? editingProfileId,
    bool skipPing = false,
  }) async {
    final normalized = normalizeServerUrl(url);
    if (!isValidServerUrl(normalized)) {
      return ServerPingResult(
        ServerPingStatus.offline,
        ref.read(tProvider).serverConnect.enterUrl,
      );
    }

    final cleanToken = (apiToken == null || apiToken.trim().isEmpty)
        ? null
        : apiToken.trim();
    if (cleanToken != null && !serverUrlAllowsToken(normalized)) {
      return ServerPingResult(
        ServerPingStatus.unauthorized,
        ref.read(tProvider).serverConnect.insecureToken,
      );
    }
    final ping = skipPing
        ? const ServerPingResult(ServerPingStatus.online)
        : await _pinger(normalized, apiToken: cleanToken);
    if (!ping.isOnline) {
      state = state.copyWith(lastConnectionError: ping.errorMessage);
      return ping;
    }

    final cleanName =
        (name == null || name.trim().isEmpty)
            ? defaultProfileNameForUrl(normalized)
            : name.trim();

    final list = List<ServerProfile>.from(state.profiles);
    final ServerProfile saved;
    final editIdx = editingProfileId == null
        ? -1
        : list.indexWhere((p) => p.id == editingProfileId);
    if (editIdx >= 0) {
      saved = list[editIdx].copyWith(
        name: cleanName,
        url: normalized,
        apiToken: cleanToken,
        isLocalAuto:
            list[editIdx].isLocalAuto && list[editIdx].url == normalized,
      );
      list[editIdx] = saved;
    } else {
      final duplicateIdx = list.indexWhere((p) => p.url == normalized);
      if (duplicateIdx >= 0) {
        saved = list[duplicateIdx].copyWith(
          name: cleanName,
          url: normalized,
          apiToken: cleanToken,
        );
        list[duplicateIdx] = saved;
      } else {
        saved = ServerProfile(
          id: _nextId(),
          name: cleanName,
          url: normalized,
          apiToken: cleanToken,
          isLocalAuto: false,
        );
        list.add(saved);
      }
    }

    final changedServer = state.activeProfileId != saved.id ||
        state.activeProfile?.url != saved.url ||
        state.activeProfile?.apiToken != saved.apiToken;

    if (changedServer) await flushPendingProgressWrites();
    await _persist(list, saved.id);
    _applyConnectionProviders(saved);
    if (changedServer && state.isInitialized && !state.needsServerSelection) {
      clearAllInMemoryCaches();
    }

    state = state.copyWith(
      profiles: list,
      activeProfileId: saved.id,
      isInitialized: true,
      needsServerSelection: false,
      lastConnectionError: null,
    );
    return ping;
  }

  Future<void> switchToProfile(String profileId) async {
    ServerProfile? target;
    for (final p in state.profiles) {
      if (p.id == profileId) {
        target = p;
        break;
      }
    }
    if (target == null) return;

    await flushPendingProgressWrites();
    await _persist(state.profiles, target.id);
    _applyConnectionProviders(target);
    clearAllInMemoryCaches();
    state = state.copyWith(
      activeProfileId: target.id,
      isInitialized: true,
      needsServerSelection: false,
      lastConnectionError: null,
    );
  }

  Future<void> setActiveProfileApiToken(String? apiToken) async {
    final active = state.activeProfile;
    if (active == null) return;
    final cleanToken = (apiToken == null || apiToken.trim().isEmpty)
        ? null
        : apiToken.trim();
    if (cleanToken != null && !serverUrlAllowsToken(active.url)) {
      throw StateError(ref.read(tProvider).serverConnect.insecureToken);
    }
    if (active.apiToken == cleanToken) return;
    final updated = active.copyWith(apiToken: cleanToken);
    final nextProfiles = state.profiles
        .map((p) => p.id == active.id ? updated : p)
        .toList();
    await _persist(nextProfiles, state.activeProfileId);
    ref.read(apiTokenProvider.notifier).set(cleanToken);
    state = state.copyWith(profiles: nextProfiles);
  }

  Future<void> deleteProfile(String profileId) async {
    final nextProfiles =
        state.profiles.where((p) => p.id != profileId).toList();
    String? nextActive = state.activeProfileId;
    final deletedActive = state.activeProfile?.id == profileId;
    if (deletedActive) {
      await flushPendingProgressWrites();
      nextActive = nextProfiles.isNotEmpty ? nextProfiles.first.id : null;
    }
    await _persist(nextProfiles, nextActive);
    if (deletedActive) {
      if (nextProfiles.isNotEmpty) {
        _applyConnectionProviders(nextProfiles.first);
      } else {
        ref.read(apiBaseUrlProvider.notifier).set(kDefaultLocalServerUrl);
        ref.read(apiTokenProvider.notifier).set(null);
      }
      clearAllInMemoryCaches();
    }
    state = state.copyWith(
      profiles: nextProfiles,
      activeProfileId: nextActive,
      needsServerSelection: deletedActive ? nextActive == null : null,
      lastConnectionError: deletedActive ? null : state.lastConnectionError,
    );
  }

  Future<ServerProfile?> discoverLocalServer() async {
    final candidates = await _storage.discoverLocalUrls();
    for (final candidate in candidates) {
      final ping = await _pinger(candidate);
      if (ping.isOnline) {
        final list = List<ServerProfile>.from(state.profiles);
        final idx = list.indexWhere(
          (p) => p.isLocalAuto || p.url == candidate,
        );
        final ServerProfile localProfile;
        if (idx >= 0) {
          localProfile = list[idx].copyWith(
            url: candidate,
            isLocalAuto: true,
          );
          list[idx] = localProfile;
        } else {
          localProfile = ServerProfile(
            id: 'local-auto',
            name: ref.read(tProvider).serverConnect.localServer,
            url: candidate,
            isLocalAuto: true,
          );
          list.insert(0, localProfile);
        }

        await flushPendingProgressWrites();
        await _persist(list, localProfile.id);
        _applyConnectionProviders(localProfile);
        if (state.isInitialized && !state.needsServerSelection) {
          clearAllInMemoryCaches();
        }
        state = state.copyWith(
          profiles: list,
          activeProfileId: localProfile.id,
          isInitialized: true,
          needsServerSelection: false,
          lastConnectionError: null,
        );
        return localProfile;
      }
    }
    return null;
  }

  Future<ServerPingResult> pingProfile(ServerProfile profile) =>
      _pinger(profile.url, apiToken: profile.apiToken);

  void openServerSelector() {
    state = state.copyWith(needsServerSelection: true);
  }

  void closeServerSelector() {
    if (state.activeProfile != null) {
      state = state.copyWith(needsServerSelection: false);
    }
  }
}

final serverConnectionsProvider =
    NotifierProvider<ServerConnectionsController, ServerConnectionsState>(
        ServerConnectionsController.new);
