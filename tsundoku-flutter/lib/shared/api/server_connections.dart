/// Manages connection profiles, local server discovery, and server switching.
/// Switching clears in-memory caches. Profiles use connections.json with a
/// SharedPreferences fallback.
library;

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/drop-reason/drop_reason_prompt.dart';
import '../../features/update-progress/optimistic_progress.dart';
import '../i18n/index.dart';
import '../ui/confirm_dialog.dart';
import '../ui/context_menu_controller.dart';
import '../ui/lightbox.dart';
import '../ui/toast.dart';
import '../utils/progress_debounce.dart';
import '../utils/ui_settings.dart';
import 'api.dart';
import 'jobs_client.dart';
import 'navigation_categories.dart';
import 'server_connections_storage.dart';
import 'server_session.dart';

export 'server_session.dart' show serverSessionEpochProvider;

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

/// Origin comparison for credentials, independent of the API base path.
bool sameServerOrigin(String first, String second) {
  if (!isValidServerUrl(first) || !isValidServerUrl(second)) return false;
  return Uri.parse(normalizeServerUrl(first)).origin ==
      Uri.parse(normalizeServerUrl(second)).origin;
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
    final token = (rawToken == null || rawToken.trim().isEmpty)
        ? null
        : rawToken.trim();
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
  }) => ServerProfile(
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
          final parsed = ServerProfile.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (parsed.url.isNotEmpty) profiles.add(parsed);
        }
      }
    }
    final activeId = json.containsKey('activeProfileId')
        ? json['activeProfileId'] as String?
        : profiles.firstOrNull?.id;
    return ServerConnectionsData(
      profiles: profiles,
      activeProfileId: (activeId == null || activeId.trim().isEmpty)
          ? null
          : activeId,
    );
  }

  Map<String, dynamic> toJson({bool includeTokens = true}) => <String, dynamic>{
    'activeProfileId': activeProfileId,
    'profiles': profiles
        .map((p) => p.toJson(includeToken: includeTokens))
        .toList(),
  };
}

enum ServerPingStatus { online, unauthorized, forbidden, offline }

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
  final dio = Dio(
    BaseOptions(
      baseUrl: normalized,
      headers: headers.isEmpty ? null : Map<String, dynamic>.from(headers),
      followRedirects: headers.isEmpty,
      connectTimeout: timeout,
      receiveTimeout: timeout,
      sendTimeout: timeout,
      // Classify denied requests even if the body is not valid JSON.
      responseType: ResponseType.plain,
      validateStatus: (_) => true,
    ),
  );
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
      // A reverse proxy can return a login page with status 200.
      // Only a sources response confirms that a saved profile is usable.
      final sources = jsonDecode(response.data as String);
      if (sources is! List || sources.any((source) => source is! Map)) {
        return ServerPingResult(ServerPingStatus.offline, labels.unavailable);
      }
      return const ServerPingResult(ServerPingStatus.online);
    }
    if (code == 401) {
      return ServerPingResult(
        ServerPingStatus.unauthorized,
        labels.tokenRequired,
      );
    }
    if (code == 403) {
      final problem = readProblemDetails(response.data);
      final reason = (problem.detail ?? problem.title ?? '').trim();
      final operation = t.profileFlow.sourcesDenied;
      // An upstream proxy may echo the submitted authorization header.
      final token = apiToken?.trim() ?? '';
      return ServerPingResult(
        ServerPingStatus.forbidden,
        reason.isEmpty || (token.isNotEmpty && reason.contains(token))
            ? operation
            : '$operation $reason',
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
    final encoded = const JsonEncoder.withIndent('  ')
        .convert(data.toJson(includeTokens: false));
    final published = await writeConnectionsJsonFile(
      encoded,
      customPath: customFilePath,
    );
    try {
      final prefs = await _prefs();
      if (!await prefs.setString(kConnectionsPrefsKey, encoded)) {
        throw StateError('Connection preferences could not be saved');
      }
    } catch (_) {
      if (!published) rethrow;
      // The desktop file is authoritative. Preferences are a fallback.
    }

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
    for (final p in profiles) {
      if (p.id == activeProfileId) return p;
    }
    return needsServerSelection ? null : profiles.firstOrNull;
  }

  bool get isLocalServer => !kIsWeb && (activeProfile?.isLocalAuto ?? false);

  ServerConnectionsState copyWith({
    List<ServerProfile>? profiles,
    Object? activeProfileId = _sentinel,
    bool? isInitialized,
    bool? needsServerSelection,
    Object? lastConnectionError = _sentinel,
  }) => ServerConnectionsState(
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
  Future<void> _profileOperations = Future<void>.value();
  int _validation = 0;
  static int _idCounter = 0;

  ServerConnectionsController({
    ServerConnectionsStorage? storage,
    ServerPinger? pinger,
  }) : _storageOverride = storage,
       _pingerOverride = pinger;

  ServerConnectionsStorage get _storage =>
      _storageOverride ?? const DefaultServerConnectionsStorage();

  ServerPinger get _pinger => _pingerOverride ?? defaultServerPinger;

  @override
  ServerConnectionsState build() => const ServerConnectionsState();

  bool isCurrentEpoch(int epoch) =>
      ref.mounted && epoch == ref.read(serverSessionEpochProvider);

  String _nextId() =>
      'srv_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${_idCounter++}';

  Future<T> _editProfiles<T>(Future<T> Function() operation) {
    final next = _profileOperations.then((_) => operation());
    _profileOperations = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> _persist(
    List<ServerProfile> profiles,
    String? activeProfileId,
  ) async {
    await _storage.save(
      ServerConnectionsData(
        profiles: profiles,
        activeProfileId: activeProfileId,
      ),
    );
  }

  ServerConnection _connectionFor(ServerProfile? profile) {
    final normalized = normalizeServerUrl(
      profile?.url ?? kDefaultLocalServerUrl,
    );
    final url = Uri.tryParse(normalized)?.toString() ?? normalized;
    final token = profile?.apiToken?.trim();
    return (
      profileId: profile?.id,
      url: url,
      token: token != null && token.isNotEmpty && serverUrlAllowsToken(url)
          ? token
          : null,
    );
  }

  bool _isConnectionChange(ServerConnection next) {
    final previous = ref.read(serverSessionProvider).connection;
    if (previous == null) return next.profileId != null;
    return previous.profileId != next.profileId ||
        previous.url != next.url ||
        previous.token != next.token;
  }

  void _activate(ServerProfile? profile) {
    final connection = _connectionFor(profile);
    if (!_isConnectionChange(connection)) return;
    if (ref.read(serverSessionProvider).connection != null) {
      _resetServerState();
    }
    ref.read(serverSessionProvider.notifier).activate(connection);
  }

  void _resetServerState() {
    ref.invalidate(optimisticProgressProvider);
    ref.invalidate(toastStoreProvider);
    ref.invalidate(dropPromptStateProvider);
    ref.invalidate(lightboxProvider);
    ref.invalidate(activeListPickerMediaIdProvider);
    ref.read(confirmDialogProvider.notifier).cancel();
    ref.read(contextMenuStoreProvider.notifier).close();
    ref.read(apiClientProvider).invalidateSourcesCache();
    ref.read(jobsClientProvider.notifier).reset();
    ref.read(navigationCategoriesProvider.notifier).reset();
    ref.read(uiSettingsProvider.notifier).resetUnified();
  }

  void clearAllInMemoryCaches() {
    _resetServerState();
    ref.read(serverSessionProvider.notifier).invalidateData();
  }

  bool _keepActiveConnection(String? error) {
    if (ref.read(serverSessionProvider).connection?.profileId == null) {
      return false;
    }
    state = state.copyWith(lastConnectionError: error);
    return true;
  }

  Future<void> resolveStartup({String? cliUrl, String? webOrigin}) =>
      _editProfiles(
        () => _resolveStartup(cliUrl: cliUrl, webOrigin: webOrigin),
      );

  Future<void> _resolveStartup({String? cliUrl, String? webOrigin}) async {
    final stored = await _storage.load();
    final existingProfiles = List<ServerProfile>.from(
      stored?.profiles ?? const <ServerProfile>[],
    );
    String? activeId = stored?.activeProfileId;

    // 1. Connect to the URL supplied by the server on the command line.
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
          apiToken: sameServerOrigin(prev.url, normalized)
              ? prev.apiToken
              : null,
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
      _activate(localProfile);
      state = ServerConnectionsState(
        profiles: existingProfiles,
        activeProfileId: activeId,
        isInitialized: true,
        needsServerSelection: false,
        lastConnectionError: null,
      );
      return;
    }

    // 2. When launched directly, check the active saved profile first.
    if (existingProfiles.isNotEmpty) {
      final active = existingProfiles
          .where((p) => p.id == activeId)
          .firstOrNull;
      if (active == null) {
        // Deleting the active profile leaves the next choice to the user,
        // including when the app is restarted before choosing a replacement.
        if (_keepActiveConnection(null)) return;
        state = ServerConnectionsState(
          profiles: existingProfiles,
          isInitialized: true,
          needsServerSelection: true,
        );
        return;
      }

      final ping = await _pinger(active.url, apiToken: active.apiToken);
      if (ping.isOnline) {
        _activate(active);
        state = ServerConnectionsState(
          profiles: existingProfiles,
          activeProfileId: activeId,
          isInitialized: true,
          needsServerSelection: false,
          lastConnectionError: null,
        );
        return;
      }

      if (_keepActiveConnection(ping.errorMessage)) return;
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
        _activate(profile);
      } else if (_keepActiveConnection(ping.errorMessage)) {
        return;
      }
      if (ping.isOnline ||
          ping.isUnauthorized ||
          ping.status == ServerPingStatus.forbidden) {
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

    // 3. Without profiles, try server-instance.json and 127.0.0.1:5000.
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
        _activate(localProfile);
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

    // 4. Show the server picker if discovery fails.
    if (_keepActiveConnection(null)) return;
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
    String? tokenUrl,
    bool Function()? stillEditing,
    bool skipPing = false,
  }) {
    final request = ++_validation;
    final epoch = ref.read(serverSessionEpochProvider);
    return _editProfiles(
      () => _connectAndSaveProfile(
        url: url,
        name: name,
        apiToken: apiToken,
        editingProfileId: editingProfileId,
        tokenUrl: tokenUrl,
        skipPing: skipPing,
        isCurrent: () =>
            request == _validation &&
            isCurrentEpoch(epoch) &&
            (stillEditing?.call() ?? true),
      ),
    );
  }

  Future<ServerPingResult> _connectAndSaveProfile({
    required String url,
    String? name,
    String? apiToken,
    String? editingProfileId,
    required String? tokenUrl,
    required bool skipPing,
    required bool Function() isCurrent,
  }) async {
    const cancelled = ServerPingResult(ServerPingStatus.offline);
    if (!isCurrent()) return cancelled;
    final normalized = normalizeServerUrl(url);
    if (!isValidServerUrl(normalized)) {
      return ServerPingResult(
        ServerPingStatus.offline,
        ref.read(tProvider).serverConnect.enterUrl,
      );
    }

    final editIdx = editingProfileId == null
        ? -1
        : state.profiles.indexWhere((p) => p.id == editingProfileId);
    if (editingProfileId != null && editIdx < 0) return cancelled;
    final previous = editIdx < 0 ? null : state.profiles[editIdx];
    final token = apiToken?.trim();

    // A prefilled token belongs to the saved endpoint. A newly typed token
    // belongs to the address shown at entry, even if the URL changes again.
    final boundUrl =
        tokenUrl ??
        (previous?.apiToken?.trim() == token ? previous?.url : null);
    final cleanToken =
        token == null ||
            token.isEmpty ||
            (boundUrl != null && !sameServerOrigin(boundUrl, normalized))
        ? null
        : token;
    if (cleanToken != null && !serverUrlAllowsToken(normalized)) {
      return ServerPingResult(
        ServerPingStatus.unauthorized,
        ref.read(tProvider).serverConnect.insecureToken,
      );
    }
    final canSkip =
        skipPing &&
        previous != null &&
        previous.id == state.activeProfileId &&
        previous.url == normalized &&
        previous.apiToken == cleanToken;
    final ping = canSkip
        ? const ServerPingResult(ServerPingStatus.online)
        : await _pinger(normalized, apiToken: cleanToken);
    if (!isCurrent()) return cancelled;
    if (!ping.isOnline) {
      state = state.copyWith(lastConnectionError: ping.errorMessage);
      return ping;
    }

    final cleanName = (name == null || name.trim().isEmpty)
        ? defaultProfileNameForUrl(normalized)
        : name.trim();

    final list = List<ServerProfile>.from(state.profiles);
    final ServerProfile saved;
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

    if (_isConnectionChange(_connectionFor(saved))) {
      await flushPendingProgressWrites();
    }
    if (!isCurrent()) return cancelled;
    await _persist(list, saved.id);
    _activate(saved);

    state = state.copyWith(
      profiles: list,
      activeProfileId: saved.id,
      isInitialized: true,
      needsServerSelection: false,
      lastConnectionError: null,
    );
    return ping;
  }

  /// A null result means the choice was superseded or its owner went away.
  Future<ServerPingResult?> switchToProfile(
    String profileId, {
    bool Function()? stillSelecting,
  }) {
    final request = ++_validation;
    final epoch = ref.read(serverSessionEpochProvider);
    final target = state.profiles.where((p) => p.id == profileId).firstOrNull;
    bool isCurrent() =>
        request == _validation &&
        isCurrentEpoch(epoch) &&
        (stillSelecting?.call() ?? true) &&
        state.profiles.contains(target);

    return _editProfiles(() async {
      if (target == null || !isCurrent()) return null;
      final result = await pingProfile(target);
      if (!isCurrent()) return null;
      if (!result.isOnline) return result;
      if (_isConnectionChange(_connectionFor(target))) {
        await flushPendingProgressWrites();
      }
      if (!isCurrent()) return null;
      await _persist(state.profiles, target.id);
      _activate(target);
      state = state.copyWith(
        activeProfileId: target.id,
        isInitialized: true,
        needsServerSelection: false,
        lastConnectionError: null,
      );
      return result;
    });
  }

  Future<void> setActiveProfileApiToken(
    String? apiToken, {
    int? expectedEpoch,
  }) => _editProfiles(() async {
    if (expectedEpoch != null &&
        expectedEpoch != ref.read(serverSessionEpochProvider)) {
      return;
    }
    await _setActiveProfileApiToken(apiToken);
  });

  Future<void> _setActiveProfileApiToken(String? apiToken) async {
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
    final isConnected =
        ref.read(serverSessionProvider).connection?.profileId == active.id;
    if (isConnected) await flushPendingProgressWrites();
    await _persist(nextProfiles, state.activeProfileId);
    if (isConnected) _activate(updated);
    state = state.copyWith(profiles: nextProfiles);
  }

  Future<void> deleteProfile(String profileId) {
    _validation++;
    return _editProfiles(() => _deleteProfile(profileId));
  }

  Future<void> _deleteProfile(String profileId) async {
    final nextProfiles = state.profiles
        .where((p) => p.id != profileId)
        .toList();
    if (nextProfiles.length == state.profiles.length) return;
    final deletedActive = state.activeProfileId == profileId;
    final nextActive = deletedActive ? null : state.activeProfileId;
    final deletedConnection =
        ref.read(serverSessionProvider).connection?.profileId == profileId;
    if (deletedConnection) await flushPendingProgressWrites();
    await _persist(nextProfiles, nextActive);
    if (deletedConnection) _activate(null);
    state = state.copyWith(
      profiles: nextProfiles,
      activeProfileId: nextActive,
      needsServerSelection: deletedActive || state.needsServerSelection,
      lastConnectionError: deletedActive ? null : state.lastConnectionError,
    );
  }

  Future<ServerProfile?> discoverLocalServer() =>
      _editProfiles(_discoverLocalServer);

  Future<ServerProfile?> _discoverLocalServer() async {
    final candidates = await _storage.discoverLocalUrls();
    for (final candidate in candidates) {
      final list = List<ServerProfile>.from(state.profiles);
      // Re-probe the existing local profile even when two saved profiles share the origin.
      final localIdx = list.indexWhere((p) => p.isLocalAuto);
      final sameOrigin =
          localIdx >= 0 && sameServerOrigin(list[localIdx].url, candidate)
          ? localIdx
          : list.indexWhere((p) => sameServerOrigin(p.url, candidate));
      final idx = sameOrigin >= 0 ? sameOrigin : localIdx;
      final token = sameOrigin < 0
          ? null
          : _connectionFor(list[sameOrigin]).token;
      final ping = await _pinger(candidate, apiToken: token);
      if (ping.isOnline) {
        final ServerProfile localProfile;
        if (idx >= 0) {
          final previous = list[idx];
          localProfile = previous.copyWith(
            url: candidate,
            apiToken: sameServerOrigin(previous.url, candidate)
                ? previous.apiToken
                : null,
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

        if (_isConnectionChange(_connectionFor(localProfile))) {
          await flushPendingProgressWrites();
        }
        await _persist(list, localProfile.id);
        _activate(localProfile);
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

  Future<void> openServerSelector() => _editProfiles(() async {
    await flushPendingProgressWrites();
    _activate(null);
    state = state.copyWith(needsServerSelection: true);
  });

  Future<void> closeServerSelector() {
    _validation++;
    return _editProfiles(() async {
      final profile = state.activeProfile;
      if (profile != null) {
        _activate(profile);
        state = state.copyWith(needsServerSelection: false);
      }
    });
  }
}

final serverConnectionsProvider =
    NotifierProvider<ServerConnectionsController, ServerConnectionsState>(
      ServerConnectionsController.new,
    );
