/// Dio-based API client. The application supplies the base URL and network
/// activity callbacks. Requests time out after 15 seconds by default.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/index.dart';
import '../types/dtos.dart';
import '../types/enums.dart';
import '../types/models.dart';
import 'network_activity.dart';
import 'partial_search_results.dart';
import 'server_session.dart';

const String mediaEndpoint = '/api/media';
const String externalEndpoint = '/api/external';

typedef ValidationErrors = Map<String, List<String>>;

bool isLoopbackServerHost(String host) =>
    host == 'localhost' || host == '127.0.0.1' || host == '::1';

bool serverUrlAllowsToken(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      (uri.scheme == 'https' ||
          (uri.scheme == 'http' &&
              isLoopbackServerHost(uri.host.toLowerCase())));
}

class ApiError implements Exception {
  final int status;
  final String detail;
  final ValidationErrors validationErrors;

  ApiError(
    this.status, {
    this.detail = '',
    this.validationErrors = const <String, List<String>>{},
  });

  @override
  String toString() =>
      'ApiError($status, ${detail.isEmpty ? 'API request failed' : detail})';
}

/// Returns validation details before the general request error. Callers pass
/// the locale explicitly.
String errorMessage(Object error, Locale locale) =>
    _formatErrorMessage(error, locale);

String _formatErrorMessage(Object error, Locale locale) {
  if (error is ApiError) {
    final validationMessage = error.validationErrors.values
        .expand((messages) => messages)
        .firstOrNull;
    if (validationMessage != null && validationMessage.trim().isNotEmpty) {
      return validationMessage.trim();
    }
    final detail = error.detail.trim();
    if (error.status == 403) {
      final prefix = translationsFor(locale).errors.forbidden;
      return detail.isNotEmpty ? '$prefix: $detail' : prefix;
    }
    if (detail.isNotEmpty) return detail;
    return translationsFor(locale).errors.requestFailed;
  }
  if (error is DioException) {
    final problem = readProblemDetails(error.response?.data);
    final validationMessage = problem.errors.values
        .expand((messages) => messages)
        .firstOrNull;
    if (validationMessage != null && validationMessage.trim().isNotEmpty) {
      return validationMessage.trim();
    }
    final detail = problem.detail?.trim() ?? '';
    final dict = translationsFor(locale);
    if (error.response?.statusCode == 403) {
      final prefix = dict.errors.forbidden;
      return detail.isNotEmpty ? '$prefix: $detail' : prefix;
    }
    if (detail.isNotEmpty) {
      return detail;
    }
    if (problem.title != null && problem.title!.trim().isNotEmpty) {
      return problem.title!.trim();
    }
    switch (error.type) {
      case DioExceptionType.receiveTimeout:
        return dict.errors.receiveTimeout;
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
        return dict.errors.connectionTimeout;
      case DioExceptionType.connectionError:
        return dict.errors.connectionError;
      case DioExceptionType.cancel:
        return dict.errors.requestCancelled;
      case DioExceptionType.badCertificate:
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
      default:
        final errText = error.error?.toString() ?? '';
        if (errText.contains('SocketException') ||
            errText.contains('Connection refused')) {
          return dict.errors.connectionError;
        }
    }
    final rawMessage = error.message?.trim() ?? '';
    if (rawMessage.isNotEmpty &&
        !rawMessage.contains('DioException') &&
        !rawMessage.contains('RequestOptions.')) {
      return rawMessage;
    }
    return dict.errors.requestFailed;
  }
  if (error is Exception) {
    final str = error.toString();
    if (str.startsWith('Exception: ')) {
      return str.substring(11).trim();
    }
  }
  return translationsFor(locale).errors.unexpected;
}

class ProblemDetails {
  final String? detail;
  final String? title;
  final ValidationErrors errors;
  const ProblemDetails({this.detail, this.title, this.errors = const {}});
}

ProblemDetails readProblemDetails(Object? value) {
  if (value is String) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map) {
        return readProblemDetails(decoded);
      }
    } catch (_) {}
  }
  if (value is! Map) return const ProblemDetails();
  final errorsRaw = value['errors'];
  final errors = <String, List<String>>{};
  if (errorsRaw is Map) {
    errorsRaw.forEach((key, messages) {
      if (messages is List) {
        errors[key.toString()] = messages.map((m) => m.toString()).toList();
      } else if (messages is String) {
        errors[key.toString()] = [messages];
      }
    });
  }
  // Legacy ApiErrorMessage responses carry only a string named "error".
  final legacy = value['title'] == null ? value['error'] : null;
  final detail = value['detail'] ?? legacy;
  return ProblemDetails(
    detail: detail is String ? detail : null,
    title: value['title'] is String ? value['title'] as String : null,
    errors: errors,
  );
}

/// A library result row and the database total from the X-Total-Count header.
class MediaListPage {
  final List<MediaItem> items;
  final int totalCount;
  final bool hasTotalCount;
  final int? _wireLength;
  const MediaListPage({
    required this.items,
    required this.totalCount,
    this.hasTotalCount = true,
    this._wireLength,
  });

  // Unknown media types are filtered during decoding. Advance using the
  // number of records on the wire, independent of filtering and ID overlap.
  int? nextOffset(int offset, {int limit = TsundokuApi.libraryPageSize}) {
    final received = _wireLength ?? items.length;
    final next = offset + received;
    if (limit <= 0 || received < limit || hasTotalCount && next >= totalCount) {
      return null;
    }
    return next;
  }
}

class MangalibDetectResult {
  final bool success;
  final int? userId;
  final String? username;

  /// Where the session was found (browser profile), for the confirmation toast.
  final String? source;
  final String? message;

  const MangalibDetectResult({
    required this.success,
    required this.userId,
    required this.username,
    required this.source,
    required this.message,
  });

  factory MangalibDetectResult.fromJson(Map<String, dynamic> json) {
    final rawUserId = (json['userId'] as num?)?.toInt();
    return MangalibDetectResult(
      success: json['success'] as bool? ?? false,
      userId: rawUserId != null && rawUserId > 0 ? rawUserId : null,
      username: json['username'] as String?,
      source: json['source'] as String?,
      message: json['message'] as String?,
    );
  }
}

class ReadingSettings {
  final double bookPageMinutes;
  final double mangaChapterMinutes;

  const ReadingSettings({
    required this.bookPageMinutes,
    required this.mangaChapterMinutes,
  });

  factory ReadingSettings.fromJson(Map<String, dynamic> json) =>
      ReadingSettings(
        bookPageMinutes: (json['bookPageMinutes'] as num).toDouble(),
        mangaChapterMinutes: (json['mangaChapterMinutes'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'bookPageMinutes': bookPageMinutes,
    'mangaChapterMinutes': mangaChapterMinutes,
  };

  @override
  bool operator ==(Object other) =>
      other is ReadingSettings &&
      other.bookPageMinutes == bookPageMinutes &&
      other.mangaChapterMinutes == mangaChapterMinutes;

  @override
  int get hashCode => Object.hash(bookPageMinutes, mangaChapterMinutes);
}

/// `type AppLaunchMode = "app_window" | "browser_tab"`.
enum AppLaunchMode {
  appWindow('app_window'),
  browserTab('browser_tab');

  final String wire;
  const AppLaunchMode(this.wire);

  static AppLaunchMode? tryFromWire(String wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }

  static AppLaunchMode fromWire(String wire) =>
      tryFromWire(wire) ??
      (throw ArgumentError.value(wire, 'AppLaunchMode', 'unknown wire value'));
}

/// `type AppCloseAction = "minimize_to_tray" | "exit_all"`.
enum AppCloseAction {
  minimizeToTray('minimize_to_tray'),
  exitAll('exit_all');

  final String wire;
  const AppCloseAction(this.wire);

  static AppCloseAction? tryFromWire(String wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }

  static AppCloseAction fromWire(String wire) =>
      tryFromWire(wire) ??
      (throw ArgumentError.value(wire, 'AppCloseAction', 'unknown wire value'));
}

class AppSettings {
  final AppLaunchMode launchMode;
  final AppCloseAction closeAction;

  const AppSettings({required this.launchMode, required this.closeAction});

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    launchMode: AppLaunchMode.fromWire(json['launchMode'] as String),
    closeAction: AppCloseAction.fromWire(json['closeAction'] as String),
  );

  AppSettings copyWith({
    AppLaunchMode? launchMode,
    AppCloseAction? closeAction,
  }) {
    return AppSettings(
      launchMode: launchMode ?? this.launchMode,
      closeAction: closeAction ?? this.closeAction,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'launchMode': launchMode.wire,
    'closeAction': closeAction.wire,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.launchMode == launchMode &&
      other.closeAction == closeAction;

  @override
  int get hashCode => Object.hash(launchMode, closeAction);
}

/// Settings for selective proxying. The server masks stored passwords.
class ProxySettings {
  final bool enabled;
  final String proxyUrl;
  final String? username;
  final bool hasPassword;
  final String? maskedPassword;
  final List<String> proxiedSources;

  const ProxySettings({
    required this.enabled,
    required this.proxyUrl,
    required this.username,
    required this.hasPassword,
    required this.maskedPassword,
    required this.proxiedSources,
  });

  factory ProxySettings.fromJson(Map<String, dynamic> json) => ProxySettings(
    enabled: json['enabled'] as bool,
    proxyUrl: json['proxyUrl'] as String,
    username: json['username'] as String?,
    hasPassword: json['hasPassword'] as bool,
    maskedPassword: json['maskedPassword'] as String?,
    proxiedSources: (json['proxiedSources'] as List<Object?>? ?? const [])
        .cast<String>()
        .toList(),
  );

  ProxySettings copyWith({
    bool? enabled,
    String? proxyUrl,
    String? username,
    bool? hasPassword,
    String? maskedPassword,
    List<String>? proxiedSources,
  }) => ProxySettings(
    enabled: enabled ?? this.enabled,
    proxyUrl: proxyUrl ?? this.proxyUrl,
    username: username ?? this.username,
    hasPassword: hasPassword ?? this.hasPassword,
    maskedPassword: maskedPassword ?? this.maskedPassword,
    proxiedSources: proxiedSources ?? this.proxiedSources,
  );

  @override
  bool operator ==(Object other) =>
      other is ProxySettings &&
      other.enabled == enabled &&
      other.proxyUrl == proxyUrl &&
      other.hasPassword == hasPassword &&
      other.proxiedSources == proxiedSources;

  @override
  int get hashCode =>
      Object.hash(enabled, proxyUrl, hasPassword, proxiedSources);
}

/// A null password keeps the existing value. An empty string clears it. Any
/// other string replaces it.
class SaveProxySettingsInput {
  final bool enabled;
  final String proxyUrl;
  final String? username;
  final String? password;
  final List<String> proxiedSources;

  const SaveProxySettingsInput({
    required this.enabled,
    required this.proxyUrl,
    required this.username,
    required this.password,
    required this.proxiedSources,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enabled': enabled,
    'proxyUrl': proxyUrl,
    'username': username,
    'password': password,
    'proxiedSources': proxiedSources,
  };

  @override
  bool operator ==(Object other) =>
      other is SaveProxySettingsInput && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

class ReleaseEntry {
  final String tagName;
  final String? title;
  final String? notes;
  final String? publishedAt;
  final String? releaseUrl;

  const ReleaseEntry({
    required this.tagName,
    this.title,
    this.notes,
    this.publishedAt,
    this.releaseUrl,
  });

  factory ReleaseEntry.fromJson(Map<String, dynamic> json) => ReleaseEntry(
    tagName: json['tagName'] as String? ?? '',
    title: json['title'] as String?,
    notes: json['notes'] as String?,
    publishedAt: json['publishedAt'] as String?,
    releaseUrl: json['releaseUrl'] as String?,
  );
}

class UpdateCheckResult {
  final String currentVersion;
  final String? latestVersion;
  final bool isUpdateAvailable;
  final bool canSelfUpdate;
  final String? releaseTitle;
  final String? releaseNotes;
  final String? publishedAt;
  final String? releaseUrl;
  final String? downloadUrl;
  final int? assetSizeBytes;
  final String? selfUpdateUnavailableReason;
  final List<ReleaseEntry> releases;

  const UpdateCheckResult({
    required this.currentVersion,
    required this.latestVersion,
    required this.isUpdateAvailable,
    required this.canSelfUpdate,
    required this.releaseTitle,
    required this.releaseNotes,
    required this.publishedAt,
    required this.releaseUrl,
    required this.downloadUrl,
    required this.assetSizeBytes,
    this.selfUpdateUnavailableReason,
    this.releases = const <ReleaseEntry>[],
  });

  factory UpdateCheckResult.fromJson(Map<String, dynamic> json) =>
      UpdateCheckResult(
        currentVersion: json['currentVersion'] as String,
        latestVersion: json['latestVersion'] as String?,
        isUpdateAvailable: json['isUpdateAvailable'] as bool,
        canSelfUpdate: json['canSelfUpdate'] as bool,
        releaseTitle: json['releaseTitle'] as String?,
        releaseNotes: json['releaseNotes'] as String?,
        publishedAt: json['publishedAt'] as String?,
        releaseUrl: json['releaseUrl'] as String?,
        downloadUrl: json['downloadUrl'] as String?,
        assetSizeBytes: (json['assetSizeBytes'] as num?)?.toInt(),
        selfUpdateUnavailableReason:
            json['selfUpdateUnavailableReason'] as String?,
        releases: (json['releases'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(ReleaseEntry.fromJson)
            .toList(),
      );
}

class UpdateInstallProgress {
  final String stage;
  final int bytesReceived;
  final int? totalBytes;
  final int percent;
  final String? errorMessage;

  const UpdateInstallProgress({
    required this.stage,
    required this.bytesReceived,
    required this.totalBytes,
    required this.percent,
    this.errorMessage,
  });

  factory UpdateInstallProgress.fromJson(Map<String, dynamic> json) =>
      UpdateInstallProgress(
        stage: (json['stage'] as String?) ?? 'idle',
        bytesReceived: (json['bytesReceived'] as num?)?.toInt() ?? 0,
        totalBytes: (json['totalBytes'] as num?)?.toInt(),
        percent: (json['percent'] as num?)?.toInt() ?? 0,
        errorMessage: json['errorMessage'] as String?,
      );
}

class FranchiseReindexResult {
  final int scannedCount;
  final int suggestionsCreated;
  final int relationsUpdated;

  const FranchiseReindexResult({
    required this.scannedCount,
    required this.suggestionsCreated,
    required this.relationsUpdated,
  });

  factory FranchiseReindexResult.fromJson(Map<String, dynamic> json) =>
      FranchiseReindexResult(
        scannedCount: (json['scannedCount'] as num?)?.toInt() ?? 0,
        suggestionsCreated: (json['suggestionsCreated'] as num?)?.toInt() ?? 0,
        relationsUpdated: (json['relationsUpdated'] as num?)?.toInt() ?? 0,
      );
}

class OfflineModeResponse {
  final bool offlineMode;
  final bool hasDatabases;
  const OfflineModeResponse({
    required this.offlineMode,
    required this.hasDatabases,
  });

  factory OfflineModeResponse.fromJson(Map<String, dynamic> json) =>
      OfflineModeResponse(
        offlineMode: json['offlineMode'] as bool,
        hasDatabases: json['hasDatabases'] as bool,
      );
}

/// API client with an injected Dio instance and base URL. Tests can supply a
/// stub adapter.
class TsundokuApi {
  final Dio dio;
  final String? apiToken;
  final Duration connectionRetryDelay;

  /// Callbacks let the app track active requests and tests count requests.
  void Function()? onRequestStart;
  void Function()? onRequestEnd;

  Future<List<SourceInfo>>? _sourcesCachePromise;
  List<SourceInfo> _cachedSources = const [];

  List<SourceInfo> get cachedSources => _cachedSources;

  TsundokuApi(
    this.dio, {
    this.apiToken,
    this.connectionRetryDelay = const Duration(milliseconds: 150),
  });

  /// Credentials used with Authorization: Bearer or X-Api-Key.
  static Map<String, String> authHeadersForToken(String? token) {
    final trimmed = token?.trim();
    if (trimmed == null || trimmed.isEmpty) return const <String, String>{};
    return <String, String>{
      'Authorization': 'Bearer $trimmed',
      'X-Api-Key': trimmed,
    };
  }

  /// Current authorization headers for both ordinary requests and the SSE
  /// stream.
  Map<String, String> get authHeaders {
    if (!serverUrlAllowsToken(dio.options.baseUrl)) return const {};
    final fromToken = authHeadersForToken(apiToken);
    if (fromToken.isNotEmpty) return fromToken;
    final out = <String, String>{};
    final auth = dio.options.headers['Authorization'];
    final key = dio.options.headers['X-Api-Key'];
    if (auth is String && auth.trim().isNotEmpty) out['Authorization'] = auth;
    if (key is String && key.trim().isNotEmpty) out['X-Api-Key'] = key;
    return out;
  }

  /// Builds a Dio client with the supplied base URL and 15-second timeouts.
  factory TsundokuApi.create({required String baseUrl, String? apiToken}) {
    final headers = serverUrlAllowsToken(baseUrl)
        ? authHeadersForToken(apiToken)
        : const <String, String>{};
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        headers: headers.isEmpty ? null : Map<String, dynamic>.from(headers),
        followRedirects: headers.isEmpty,
        connectTimeout: requestTimeout,
        receiveTimeout: requestTimeout,
        sendTimeout: requestTimeout,
      ),
    );
    return TsundokuApi(dio, apiToken: apiToken);
  }

  /// Resolves the absolute URL used by platform integrations and tests.
  String absoluteUrl(String path) => '${dio.options.baseUrl}$path';

  static const Duration requestTimeout = Duration(milliseconds: 15000);
  static const Duration importTimeout = Duration(minutes: 5);
  static const int maxConnectionRetries = 10;

  static String errorMessage(Object error, Locale locale) =>
      _formatErrorMessage(error, locale);

  // Core request helpers.

  static bool _isLocalHost(Uri uri) {
    final host = uri.host.toLowerCase();
    return host.isEmpty || isLoopbackServerHost(host);
  }

  static bool _shouldRetryConnectionError(
    DioException error,
    RequestOptions opts,
  ) {
    if (opts.cancelToken?.isCancelled == true) return false;
    final data = opts.data;
    if (data is FormData && data.isFinalized) return false;
    if (!_isLocalHost(opts.uri)) return false;

    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout) {
      return true;
    }
    if (error.type == DioExceptionType.unknown && error.error != null) {
      final msg = error.error.toString();
      return msg.contains('SocketException') ||
          msg.contains('Connection refused');
    }
    return false;
  }

  Future<Response<T>> _fetch<T>(
    RequestOptions opts, {
    bool trackActivity = true,
  }) async {
    if (trackActivity) onRequestStart?.call();
    try {
      var attempt = 0;
      while (true) {
        try {
          return await dio.fetch<T>(opts);
        } on DioException catch (e) {
          if (attempt >= maxConnectionRetries ||
              !_shouldRetryConnectionError(e, opts)) {
            rethrow;
          }
          attempt += 1;
          await Future<void>.delayed(connectionRetryDelay);
        }
      }
    } finally {
      if (trackActivity) onRequestEnd?.call();
    }
  }

  RequestOptions _opts(
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, dynamic>? query,
    CancelToken? cancelToken,
    ResponseType? responseType,
    String? contentType,
    Duration? sendTimeout,
    Duration? receiveTimeout,
  }) {
    final headers = authHeaders;
    return RequestOptions(
      baseUrl: dio.options.baseUrl,
      path: path,
      method: method,
      data: body,
      headers: headers.isEmpty ? null : Map<String, dynamic>.from(headers),
      followRedirects: headers.isEmpty,
      queryParameters: query ?? const <String, dynamic>{},
      cancelToken: cancelToken,
      responseType: responseType ?? ResponseType.json,
      contentType: contentType,
      // Check unsuccessful status codes explicitly so API errors share the
      // same handling.
      validateStatus: (_) => true,
      sendTimeout: sendTimeout ?? requestTimeout,
      receiveTimeout: receiveTimeout ?? requestTimeout,
    );
  }

  Future<Never> _throwApiError(Response<dynamic> response) async {
    Object? payload;
    try {
      final data = response.data;
      payload = data is List<int>
          ? utf8.decode(data, allowMalformed: true)
          : data;
    } catch (_) {
      payload = null;
    }
    final problem = readProblemDetails(payload);
    throw ApiError(
      response.statusCode ?? 0,
      detail: (problem.detail ?? problem.title) ?? '',
      validationErrors: problem.errors,
    );
  }

  bool _isOk(Response<dynamic> response) {
    final code = response.statusCode ?? 0;
    return code >= 200 && code < 300;
  }

  Future<T> requestJson<T>(
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, dynamic>? query,
    T Function(Object? json)? parse,
    CancelToken? cancelToken,
    String? contentType,
    Duration? sendTimeout,
    Duration? receiveTimeout,
    bool trackActivity = true,
  }) async {
    final response = await _fetch<dynamic>(
      _opts(
        path,
        method: method,
        body: body,
        query: query,
        cancelToken: cancelToken,
        contentType: contentType,
        sendTimeout: sendTimeout,
        receiveTimeout: receiveTimeout,
      ),
      trackActivity: trackActivity,
    );
    if (!_isOk(response)) {
      await _throwApiError(response);
    }
    final json = response.data;
    if (parse != null) return parse(json);
    return json as T;
  }

  Future<void> requestVoid(
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, dynamic>? query,
    CancelToken? cancelToken,
    String? contentType,
    Duration? sendTimeout,
    Duration? receiveTimeout,
    bool trackActivity = true,
  }) async {
    final response = await _fetch<dynamic>(
      _opts(
        path,
        method: method,
        body: body,
        query: query,
        cancelToken: cancelToken,
        contentType: contentType,
        sendTimeout: sendTimeout,
        receiveTimeout: receiveTimeout,
      ),
      trackActivity: trackActivity,
    );
    if (!_isOk(response)) {
      await _throwApiError(response);
    }
  }

  Future<Uint8List> _exportBytes(String path) async {
    final response = await _fetch<List<int>>(
      _opts(path, responseType: ResponseType.bytes),
    );
    if (!_isOk(response)) {
      await _throwApiError(response);
    }
    return Uint8List.fromList(response.data ?? const <int>[]);
  }

  // ------------------------------------------------------------------
  // Media.
  // ------------------------------------------------------------------

  Future<List<MediaItem>> getMedia([
    MediaFilters filters = const MediaFilters(),
  ]) async {
    final page = await getMediaPage(filters, includeGroupMembers: true);
    return page.items;
  }

  Future<List<MediaItem>> getAllMediaMembers({
    bool includeSearchFields = false,
  }) => _getAllMedia(
    includeGroupMembers: true,
    includeSearchFields: includeSearchFields,
  );

  Future<List<MediaItem>> getAllLibraryCards({
    bool includeSearchFields = false,
  }) => _getAllMedia(
    includeGroupMembers: false,
    includeSearchFields: includeSearchFields,
  );

  Future<List<MediaItem>> _getAllMedia({
    required bool includeGroupMembers,
    bool includeSearchFields = false,
  }) async {
    final members = <MediaItem>[];
    int? offset = 0;
    while (offset != null) {
      final page = await getMediaPage(
        MediaFilters(limit: libraryPageSize, offset: offset),
        includeGroupMembers: includeGroupMembers,
        includeSearchFields: includeSearchFields,
      );
      members.addAll(page.items);
      offset = page.nextOffset(offset);
    }
    return members;
  }

  static const libraryPageSize = 500;

  Future<MediaListPage> getMediaWithCount([
    MediaFilters filters = const MediaFilters(),
  ]) => getMediaPage(filters);

  Future<MediaListPage> getMediaPage(
    MediaFilters filters, {
    bool includeGroupMembers = false,
    bool includeSearchFields = false,
    CancelToken? cancelToken,
  }) async {
    final query = <String, dynamic>{
      'sortBy': SortBy.createdAt.wire,
      'sortOrder': SortOrder.desc.wire,
      'includeGroupMembers': includeGroupMembers,
      if (includeSearchFields) 'includeSearchFields': true,
      ...filters.toQueryParameters(),
    };
    query.removeWhere((_, v) => v == null || v == '');
    final response = await _fetch<dynamic>(
      _opts(mediaEndpoint, query: query, cancelToken: cancelToken),
    );
    if (!_isOk(response)) {
      await _throwApiError(response);
    }
    final rows = response.data as List<Object?>?;
    final items = MediaItem.listFromJson(rows);
    // X-Total-Count: True DB-side total behind the server's limit window.
    final rawHeader = response.headers.value('x-total-count');
    final header = int.tryParse(rawHeader ?? '') ?? 0;
    return MediaListPage(
      items: items,
      totalCount: header > 0 ? header : items.length,
      hasTotalCount: header > 0,
      wireLength: rows?.length,
    );
  }

  Future<MediaDetail> getMediaItem(String id) => requestJson<MediaDetail>(
    '$mediaEndpoint/$id',
    parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
  );

  Future<CreatorSummaryDto?> getCreatorSummary(
    String name,
    CreatorRole role, {
    String? excludeId,
  }) async {
    final query = <String, dynamic>{'name': name, 'role': role.wire};
    if (excludeId != null) query['excludeId'] = excludeId;
    return requestJson<CreatorSummaryDto?>(
      '$mediaEndpoint/creator-summary',
      query: query,
      parse: (json) => json == null
          ? null
          : CreatorSummaryDto.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<AdvancedStats> getAdvancedStats({
    String scope = 'completed',
    CancelToken? cancelToken,
  }) {
    return requestJson<AdvancedStats>(
      '$mediaEndpoint/stats/advanced',
      query: {'scope': scope},
      cancelToken: cancelToken,
      parse: (json) => AdvancedStats.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<TasteProfile> getTasteProfile({
    String scope = 'completed',
    CancelToken? cancelToken,
  }) {
    return requestJson<TasteProfile>(
      '$mediaEndpoint/stats/taste-profile',
      query: {'scope': scope},
      cancelToken: cancelToken,
      parse: (json) => TasteProfile.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<List<ExternalMedia>> searchExternal(
    String type,
    String query, {
    CancelToken? cancelToken,
    String? source,
    bool? byCreator,
    bool? forceRefresh,
  }) async {
    final q = <String, dynamic>{'type': type, 'query': query.trim()};
    if (source != null) q['source'] = source;
    if (byCreator == true) q['byCreator'] = 'true';
    if (forceRefresh == true) q['refresh'] = 'true';
    final response = await _fetch<dynamic>(
      _opts('$externalEndpoint/search', query: q, cancelToken: cancelToken),
    );
    if (!_isOk(response)) await _throwApiError(response);
    final items = (response.data as List<dynamic>)
        .map((e) => ExternalMedia.fromJson(e as Map<String, dynamic>))
        .toList();
    return PartialSearchResults.withStatus(
      items,
      type,
      response.headers['x-tsundoku-search-failures'],
    );
  }

  Future<ExternalMedia?> getExternalDetails(
    String type,
    String id,
    String title, {
    String? source,
    CancelToken? cancelToken,
  }) async {
    final q = <String, dynamic>{'type': type, 'id': id, 'title': title};
    if (source != null) q['source'] = source;
    try {
      return await requestJson<ExternalMedia>(
        '$externalEndpoint/details',
        query: q,
        cancelToken: cancelToken,
        parse: (json) => ExternalMedia.fromJson(json as Map<String, dynamic>),
      );
    } catch (_) {
      return null;
    }
  }

  Future<MediaDetail> createMedia(CreateMediaBase payload) =>
      requestJson<MediaDetail>(
        mediaEndpoint,
        method: 'POST',
        body: payload.toJson(),
        contentType: 'application/json',
        parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
      );

  Future<MediaDetail> updateMedia(
    String id,
    UpdateMediaPayload payload, {
    String? cycleToken,
  }) => requestJson<MediaDetail>(
    '$mediaEndpoint/$id',
    method: 'PUT',
    body: {...payload.toJson(), 'cycleToken': ?cycleToken},
    contentType: 'application/json',
    parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
  );

  /// Fills empty fields from the chosen source. Existing field values stay in
  /// place.
  Future<MediaDetail> enrichMedia(String id, {String? source}) =>
      requestJson<MediaDetail>(
        '$mediaEndpoint/$id/enrich',
        method: 'POST',
        body: {'source': source},
        contentType: 'application/json',
        parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
      );

  Future<void> setProgress(
    String id,
    int currentProgress, {
    String? cycleToken,
  }) => requestVoid(
    '$mediaEndpoint/$id/progress',
    method: 'PUT',
    body: {'currentProgress': currentProgress, 'cycleToken': ?cycleToken},
  );

  Future<void> setSeasonProgress(
    String id,
    int currentEpisode, {
    String? cycleToken,
  }) => requestVoid(
    '/api/seasons/$id/progress',
    method: 'PUT',
    body: {'currentEpisode': currentEpisode, 'cycleToken': ?cycleToken},
  );

  /// Updates only the media status using a status payload.
  Future<void> updateStatus(
    String id,
    MediaStatus status, {
    String? cycleToken,
  }) => requestVoid(
    '$mediaEndpoint/$id/status',
    method: 'PUT',
    body: {'status': status.value, 'cycleToken': ?cycleToken},
  );

  /// Updates the status and optional drop fields. Null drop values are
  /// serialized explicitly.
  Future<void> updateStatusWithDropInfo(
    String id,
    MediaStatus status, {
    String? cycleToken,
    String? dropReason,
    String? dropNotes,
  }) => requestVoid(
    '$mediaEndpoint/$id/status',
    method: 'PUT',
    body: {
      'status': status.value,
      'cycleToken': ?cycleToken,
      'dropReason': dropReason,
      'dropNotes': dropNotes,
    },
  );

  Future<void> deleteMedia(String id) =>
      requestVoid('$mediaEndpoint/$id', method: 'DELETE');

  Future<MediaDetail> addCoverByUrl(
    String id,
    String url, {
    String? source,
    bool setAsActive = false,
  }) => requestJson<MediaDetail>(
    '$mediaEndpoint/$id/covers',
    method: 'POST',
    body: {'url': url, 'source': source, 'setAsActive': setAsActive},
    contentType: 'application/json',
    parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
  );

  Future<MediaDetail> addCoverByFile(
    String id,
    Uint8List fileBytes, {
    String fileName = 'cover',
    String? source,
    bool setAsActive = false,
  }) => requestJson<MediaDetail>(
    '$mediaEndpoint/$id/covers',
    method: 'POST',
    body: FormData.fromMap(<String, dynamic>{
      'file': MultipartFile.fromBytes(fileBytes, filename: fileName),
      'source': ?source,
      if (setAsActive) 'setAsActive': 'true',
    }),
    parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
  );

  Future<MediaDetail> selectCover(String id, String coverId) =>
      requestJson<MediaDetail>(
        '$mediaEndpoint/$id/covers/$coverId/select',
        method: 'PUT',
        parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
      );

  Future<MediaDetail> deleteCover(String id, String coverId) =>
      requestJson<MediaDetail>(
        '$mediaEndpoint/$id/covers/$coverId',
        method: 'DELETE',
        parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
      );

  Future<MediaDetail> fetchVolumeCovers(String id) => requestJson<MediaDetail>(
    '$mediaEndpoint/$id/covers/fetch-volumes',
    method: 'POST',
    parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
  );

  /// Attaches a file (book, archive, save) to the title; returns the
  /// refreshed attachment list.
  Future<List<MediaAttachment>> attachMediaFile(
    String id,
    Uint8List fileBytes, {
    String fileName = 'file',
  }) {
    final form = FormData.fromMap(<String, dynamic>{
      'file': MultipartFile.fromBytes(fileBytes, filename: fileName),
    });
    return requestJson<List<MediaAttachment>>(
      '$mediaEndpoint/$id/files',
      method: 'POST',
      body: form,
      parse: (json) => (json as List<dynamic>)
          .map((e) => MediaAttachment.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Removes one attachment from disk and from the index; returns the
  /// refreshed list.
  Future<List<MediaAttachment>> detachMediaFile(String id, String fileId) {
    final encoded = Uri.encodeComponent(fileId);
    return requestJson<List<MediaAttachment>>(
      '$mediaEndpoint/$id/files/$encoded',
      method: 'DELETE',
      parse: (json) => (json as List<dynamic>)
          .map((e) => MediaAttachment.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Attachment download path. The server sets Content-Disposition.
  String mediaFileDownloadUrl(String id, String fileId) {
    final encoded = Uri.encodeComponent(fileId);
    return '$mediaEndpoint/$id/files/$encoded/download';
  }

  /// Opens the stored file in the OS program associated with its type.
  Future<void> openMediaFile(String id, String fileId) {
    final encoded = Uri.encodeComponent(fileId);
    return requestVoid(
      '$mediaEndpoint/$id/files/$encoded/open',
      method: 'POST',
    );
  }

  /// Downloads an attachment. Use [MediaAttachment.fileName] as the suggested
  /// file name.
  Future<Uint8List> downloadMediaFile(String id, String fileId) {
    final encoded = Uri.encodeComponent(fileId);
    return _exportBytes('$mediaEndpoint/$id/files/$encoded/download');
  }

  /// Downloads bytes from a server path, such as a gallery image for copying
  /// or saving.
  Future<Uint8List> downloadMediaFileBytes(String path) => _exportBytes(path);

  /// Typed endpoints for a media item's linked external sources.
  Future<List<LinkedSource>> getLinkedSources(String id) {
    return requestJson<List<LinkedSource>>(
      '$mediaEndpoint/$id/linked-sources',
      parse: LinkedSource.listFromJson,
    );
  }

  Future<List<LinkedSource>> addLinkedSource(
    String id,
    String source,
    String externalId,
  ) {
    return requestJson<List<LinkedSource>>(
      '$mediaEndpoint/$id/linked-sources',
      method: 'POST',
      body: {'source': source, 'externalId': externalId},
      contentType: 'application/json',
      parse: LinkedSource.listFromJson,
    );
  }

  Future<List<LinkedSource>> makeLinkedSourcePrimary(String id, String source) {
    final encoded = Uri.encodeComponent(source);
    return requestJson<List<LinkedSource>>(
      '$mediaEndpoint/$id/linked-sources/$encoded/primary',
      method: 'PUT',
      parse: LinkedSource.listFromJson,
    );
  }

  Future<List<LinkedSource>> removeLinkedSource(String id, String source) {
    final encoded = Uri.encodeComponent(source);
    return requestJson<List<LinkedSource>>(
      '$mediaEndpoint/$id/linked-sources/$encoded',
      method: 'DELETE',
      parse: LinkedSource.listFromJson,
    );
  }

  /// Reveals a path relative to the server data directory in the platform
  /// file manager.
  Future<void> sendClientLog(String message, [String? stack]) => requestVoid(
    '/api/logs/client',
    method: 'POST',
    body: <String, dynamic>{'message': message, 'stack': stack},
  );

  Future<void> revealInExplorer(String relativePath) => requestVoid(
    '/api/system/reveal-in-explorer',
    method: 'POST',
    body: {'path': relativePath},
  );

  /// Adds a screenshot to the title's gallery; accepts bytes or a pasted
  /// clipboard blob.
  Future<MediaGalleryItem> uploadGalleryImage(
    String id,
    Uint8List image, {
    String? title,
  }) {
    final form = FormData.fromMap(<String, dynamic>{
      'image': MultipartFile.fromBytes(
        image,
        filename: title ?? 'screenshot.png',
      ),
      'title': ?title,
    });
    return requestJson<MediaGalleryItem>(
      '$mediaEndpoint/$id/gallery',
      method: 'POST',
      body: form,
      parse: (json) => MediaGalleryItem.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Removes one gallery screenshot (folder on disk + index entry).
  Future<void> deleteGalleryImage(String id, String imgId) {
    final encoded = Uri.encodeComponent(imgId);
    return requestVoid('$mediaEndpoint/$id/gallery/$encoded', method: 'DELETE');
  }

  /// Makes a gallery screenshot the title's active cover; returns the
  /// updated card.
  Future<MediaDetail> setGalleryAsCover(String id, String imgId) {
    final encoded = Uri.encodeComponent(imgId);
    return requestJson<MediaDetail>(
      '$mediaEndpoint/$id/gallery/$encoded/set-as-cover',
      method: 'POST',
      parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<ImportResultDto> importFile(FormData formData) =>
      requestJson<ImportResultDto>(
        '$mediaEndpoint/import/file',
        method: 'POST',
        body: formData,
        sendTimeout: importTimeout,
        receiveTimeout: importTimeout,
        parse: (json) => ImportResultDto.fromJson(json as Map<String, dynamic>),
      );

  Future<ImportResultDto> importSteamProfile(SteamImportPayload payload) =>
      requestJson<ImportResultDto>(
        '$mediaEndpoint/import/steam',
        method: 'POST',
        body: payload.toJson(),
        contentType: 'application/json',
        sendTimeout: importTimeout,
        receiveTimeout: importTimeout,
        parse: (json) => ImportResultDto.fromJson(json as Map<String, dynamic>),
      );

  Future<ImportResultDto> importAniListProfile(AniListProfilePayload payload) =>
      requestJson<ImportResultDto>(
        '$mediaEndpoint/import/anilist-profile',
        method: 'POST',
        body: payload.toJson(),
        contentType: 'application/json',
        sendTimeout: importTimeout,
        receiveTimeout: importTimeout,
        parse: (json) => ImportResultDto.fromJson(json as Map<String, dynamic>),
      );

  Future<ImportResultDto> importMangaLibProfile(
    MangaLibProfilePayload payload,
  ) => requestJson<ImportResultDto>(
    '$mediaEndpoint/import/mangalib-profile',
    method: 'POST',
    body: payload.toJson(),
    contentType: 'application/json',
    sendTimeout: importTimeout,
    receiveTimeout: importTimeout,
    parse: (json) => ImportResultDto.fromJson(json as Map<String, dynamic>),
  );

  Future<ImportPreviewResponseDto> previewImportFile(FormData formData) =>
      requestJson<ImportPreviewResponseDto>(
        '$mediaEndpoint/import/preview',
        method: 'POST',
        body: formData,
        sendTimeout: importTimeout,
        receiveTimeout: importTimeout,
        parse: (json) =>
            ImportPreviewResponseDto.fromJson(json as Map<String, dynamic>),
      );

  Future<ImportPreviewResponseDto> previewImportProfile(
    ImportPreviewRequest payload,
  ) => requestJson<ImportPreviewResponseDto>(
    '$mediaEndpoint/import/preview',
    method: 'POST',
    body: payload.toJson(),
    contentType: 'application/json',
    sendTimeout: importTimeout,
    receiveTimeout: importTimeout,
    parse: (json) =>
        ImportPreviewResponseDto.fromJson(json as Map<String, dynamic>),
  );

  Future<ImportResultDto> commitImport(ImportCommitRequest payload) =>
      requestJson<ImportResultDto>(
        '$mediaEndpoint/import/commit',
        method: 'POST',
        body: payload.toJson(),
        contentType: 'application/json',
        sendTimeout: importTimeout,
        receiveTimeout: importTimeout,
        parse: (json) => ImportResultDto.fromJson(json as Map<String, dynamic>),
      );

  // ------------------------------------------------------------------
  // Lists.
  // ------------------------------------------------------------------

  Future<List<CustomListSummary>> getLists() =>
      requestJson<List<CustomListSummary>>(
        '/api/lists',
        parse: (json) => (json as List<dynamic>)
            .map((e) => CustomListSummary.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Future<CustomListDetail> getListDetail(String id) =>
      requestJson<CustomListDetail>(
        '/api/lists/$id',
        parse: (json) =>
            CustomListDetail.fromJson(json as Map<String, dynamic>),
      );

  Future<String> createList(CreateListPayload payload) async {
    final json = await requestJson<Map<String, dynamic>>(
      '/api/lists',
      method: 'POST',
      body: payload.toJson(),
      contentType: 'application/json',
    );
    return json['id'] as String;
  }

  Future<void> updateList(String id, UpdateListPayload payload) =>
      requestVoid('/api/lists/$id', method: 'PUT', body: payload.toJson());

  Future<void> deleteList(String id) =>
      requestVoid('/api/lists/$id', method: 'DELETE');

  Future<void> addMediaToList(String listId, String mediaId) => requestVoid(
    '/api/lists/$listId/items',
    method: 'POST',
    body: {'mediaId': mediaId},
  );

  Future<void> removeMediaFromList(String listId, String mediaId) =>
      requestVoid('/api/lists/$listId/items/$mediaId', method: 'DELETE');

  Future<List<String>> getListsForMedia(String mediaId) =>
      requestJson<List<String>>(
        '$mediaEndpoint/$mediaId/lists',
        parse: (json) => (json as List<dynamic>).cast<String>().toList(),
      );

  /// Re-reads the provider. `fillMissing` turns the overwrite into a gap fill,
  /// which is what the "keep my edits" branch of the refresh dialog sends.
  Future<MediaDetail> refreshMetadata(
    String id, {
    bool fillMissing = false,
  }) async => (await queueMetadataRefresh(id, fillMissing: fillMissing)).detail;

  Future<({MediaDetail detail, String? jobId})> queueMetadataRefresh(
    String id, {
    bool fillMissing = false,
  }) async {
    final response = await _fetch<dynamic>(
      _opts(
        '$mediaEndpoint/$id/refresh',
        method: 'POST',
        body: {'fillMissing': fillMissing},
        contentType: 'application/json',
      ),
    );
    if (!_isOk(response)) await _throwApiError(response);
    final idHeader = response.headers.value('x-job-id')?.trim();
    return (
      detail: MediaDetail.fromJson(response.data as Map<String, dynamic>),
      jobId: idHeader == null || idHeader.isEmpty ? null : idHeader,
    );
  }

  /// Re-points an item at another provider's entity. Unlike refresh, which
  /// re-reads the id the row already stores, this takes a new id from a
  /// source the user picked explicitly.
  Future<MediaDetail> relinkMedia(
    String id, {
    required String externalId,
    required String source,
    required String type,
    String? title,
  }) => requestJson<MediaDetail>(
    '$mediaEndpoint/$id/relink',
    method: 'POST',
    body: {
      'externalId': externalId,
      'source': source,
      'type': type,
      'title': ?title,
    },
    contentType: 'application/json',
    parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
  );

  Future<List<SourceInfo>> getSources({bool forceRefresh = false}) {
    final cached = _sourcesCachePromise;
    if (!forceRefresh && cached != null) return cached;
    late final Future<List<SourceInfo>> promise;
    promise =
        requestJson<List<SourceInfo>>(
          '/api/settings/sources',
          parse: (json) => (json as List<dynamic>)
              .map((e) => SourceInfo.fromJson(e as Map<String, dynamic>))
              .toList(),
        ).then<List<SourceInfo>>(
          (list) {
            if (identical(_sourcesCachePromise, promise)) {
              _cachedSources = List.unmodifiable(list);
            }
            return list;
          },
          onError: (Object err) {
            if (identical(_sourcesCachePromise, promise)) {
              _sourcesCachePromise = null;
            }
            throw err;
          },
        );
    _sourcesCachePromise = promise;
    return promise;
  }

  void invalidateSourcesCache() {
    _sourcesCachePromise = null;
    _cachedSources = const [];
  }

  Future<ToggleResult> toggleSourceEnabled(String sourceId, bool enabled) {
    invalidateSourcesCache();
    return requestJson<ToggleResult>(
      '/api/settings/sources/$sourceId/toggle',
      method: 'PUT',
      body: {'enabled': enabled},
      contentType: 'application/json',
      parse: (json) => ToggleResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<ConnectionTestResult> testSourceConnection(String sourceId) =>
      requestJson<ConnectionTestResult>(
        '/api/settings/sources/$sourceId/test',
        method: 'POST',
        parse: (json) =>
            ConnectionTestResult.fromJson(json as Map<String, dynamic>),
      );

  Future<SourceKeyStatus> saveSourceKey(String sourceId, String apiKey) {
    invalidateSourcesCache();
    return _sourceKeyRequest(
      '/api/settings/sources/$sourceId/key',
      method: 'PUT',
      body: {'apiKey': apiKey},
    );
  }

  Future<SourceKeyStatus> getSourceKeyStatus(String sourceId) =>
      _sourceKeyRequest('/api/settings/sources/$sourceId/key', method: 'GET');

  Future<SourceKeyStatus> _sourceKeyRequest(
    String path, {
    required String method,
    Map<String, dynamic>? body,
  }) {
    return requestJson<SourceKeyStatus>(
      path,
      method: method,
      body: body,
      contentType: body != null ? 'application/json' : null,
      parse: (json) => SourceKeyStatus.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Picks up the SocialLib session from the user's own browsers (Zen /
  /// Firefox / the isolated Tsundoku Chromium profile). Returns null when no
  /// session exists (HTTP 404) — the caller shows the "open login page"
  /// fallback.
  Future<MangalibDetectResult?> detectMangalibBrowserSession() =>
      _detectBrowserSession('/api/settings/sources/mangalib/detect-token');

  /// Opens the MangaLib login page in the system browser.
  Future<void> openMangalibLoginPage() =>
      requestVoid('/api/settings/sources/mangalib/open-login', method: 'POST');

  /// Picks up the Simkl session from the user's own browsers. Returns null
  /// when no session exists (HTTP 404). The token lands in its own slot —
  /// Simkl's client_id key stays untouched, Auth V2 requires both.
  Future<MangalibDetectResult?> detectSimklBrowserSession() =>
      _detectBrowserSession('/api/settings/sources/simkl/detect-token');

  Future<MangalibDetectResult?> _detectBrowserSession(String path) async {
    final response = await _fetch<dynamic>(_opts(path, method: 'POST'));
    if (response.statusCode == 404) return null;
    if (!_isOk(response)) {
      await _throwApiError(response);
    }
    invalidateSourcesCache();
    return MangalibDetectResult.fromJson(response.data as Map<String, dynamic>);
  }

  /// Asks the Tsundoku server (tray + web) to shut down gracefully.
  Future<void> shutdownApp() =>
      requestVoid('/api/system/shutdown', method: 'POST');

  Future<List<String>> getCategoryOrder() => requestJson<List<String>>(
    '/api/settings/category-order',
    parse: (json) => (json as List<dynamic>).cast<String>().toList(),
  );

  Future<List<String>> saveCategoryOrder(List<String> order) =>
      requestJson<List<String>>(
        '/api/settings/category-order',
        method: 'PUT',
        body: order,
        contentType: 'application/json',
        parse: (json) => (json as List<dynamic>).cast<String>().toList(),
      );

  Future<Map<String, List<String>>> getSourcePriority() =>
      requestJson<Map<String, List<String>>>(
        '/api/settings/source-priority',
        parse: _parseStringListMap,
      );

  Future<Map<String, List<String>>> saveSourcePriority(
    Map<String, List<String>> priority,
  ) => requestJson<Map<String, List<String>>>(
    '/api/settings/source-priority',
    method: 'PUT',
    body: priority,
    contentType: 'application/json',
    parse: _parseStringListMap,
  );

  static Map<String, List<String>> _parseStringListMap(Object? json) {
    final raw = json as Map<String, dynamic>;
    return raw.map(
      (k, v) => MapEntry(k, (v as List<Object?>).cast<String>().toList()),
    );
  }

  Future<AppSettings> getAppSettings() => requestJson<AppSettings>(
    '/api/settings/app',
    parse: (json) => AppSettings.fromJson(json as Map<String, dynamic>),
  );

  Future<AppSettings> saveAppSettings(AppSettings settings) =>
      requestJson<AppSettings>(
        '/api/settings/app',
        method: 'PUT',
        body: settings.toJson(),
        contentType: 'application/json',
        parse: (json) => AppSettings.fromJson(json as Map<String, dynamic>),
      );

  Future<ProxySettings> getProxySettings() => requestJson<ProxySettings>(
    '/api/settings/proxy',
    parse: (json) => ProxySettings.fromJson(json as Map<String, dynamic>),
  );

  Future<ProxySaveResult> saveProxySettings(SaveProxySettingsInput input) {
    invalidateSourcesCache();
    return requestJson<ProxySaveResult>(
      '/api/settings/proxy',
      method: 'PUT',
      body: input.toJson(),
      contentType: 'application/json',
      parse: (json) => ProxySaveResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<ProxyTestResult> testProxy({
    required String proxyUrl,
    required String? username,

    /// Null tests the stored password. A string tests the supplied password.
    required String? password,
    required bool useStoredPassword,
  }) {
    return requestJson<ProxyTestResult>(
      '/api/settings/proxy/test',
      method: 'POST',
      body: {
        'proxyUrl': proxyUrl,
        'username': username,
        'password': password,
        'useStoredPassword': useStoredPassword,
      },
      contentType: 'application/json',
      parse: (json) => ProxyTestResult.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Routes requests for this source through the configured proxy.
  Future<SourceProxyToggleResult> toggleSourceProxy(
    String sourceId,
    bool proxied,
  ) {
    invalidateSourcesCache();
    return requestJson<SourceProxyToggleResult>(
      '/api/settings/proxy/sources/$sourceId/toggle',
      method: 'POST',
      body: {'proxied': proxied},
      contentType: 'application/json',
      parse: (json) =>
          SourceProxyToggleResult.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<ReadingSettings> getReadingSettings() => requestJson<ReadingSettings>(
    '/api/settings/reading',
    parse: (json) => ReadingSettings.fromJson(json as Map<String, dynamic>),
  );

  // Unified settings. The server owns the configuration and the client keeps
  // a local mirror.

  /// Fetches the complete settings map so saved sections survive a round trip
  /// without separate DTOs. Returns null when the server is unavailable or
  /// the request fails.
  Future<Map<String, dynamic>?> getUnifiedSettings() async {
    try {
      final json = await requestJson<Object?>('/api/settings/unified');
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      return null;
    }
  }

  /// Atomically writes the settings file and returns the saved snapshot, or
  /// null on failure.
  Future<Map<String, dynamic>?> putUnifiedSettings(
    Map<String, dynamic> config,
  ) => requestJson<Map<String, dynamic>?>(
    '/api/settings/unified',
    method: 'PUT',
    body: config,
    contentType: 'application/json',
    parse: (json) => json is Map<String, dynamic> ? json : null,
  ).catchError((Object _) => null);

  Future<Map<String, dynamic>?> patchUnifiedSettings(
    Map<String, dynamic> patch,
  ) => requestJson<Map<String, dynamic>?>(
    '/api/settings/unified',
    method: 'PATCH',
    body: patch,
    contentType: 'application/merge-patch+json',
    parse: (json) => json as Map<String, dynamic>,
  ).catchError((Object _) => null);

  /// Exports the settings file with its comments intact.
  Future<String?> getUnifiedSettingsRaw() async {
    try {
      final response = await _fetch<String>(
        _opts('/api/settings/unified/raw', responseType: ResponseType.plain),
      );
      if (!_isOk(response)) return null;
      final text = response.data;
      return text is String && text.isNotEmpty ? text : null;
    } catch (_) {
      return null;
    }
  }

  /// Imports the commented settings file from another device and returns the
  /// applied settings.
  Future<Map<String, dynamic>?> importUnifiedSettings(String raw) =>
      requestJson<Map<String, dynamic>?>(
        '/api/settings/unified/import',
        method: 'POST',
        body: raw,
        contentType: 'application/json',
        parse: (json) => json is Map<String, dynamic> ? json : null,
      ).catchError((Object _) => null);

  Future<ReadingSettings> saveReadingSettings(ReadingSettings settings) =>
      requestJson<ReadingSettings>(
        '/api/settings/reading',
        method: 'PUT',
        body: settings.toJson(),
        contentType: 'application/json',
        parse: (json) => ReadingSettings.fromJson(json as Map<String, dynamic>),
      );

  Future<String> translateText(
    String text, {
    String targetLanguage = 'ru',
  }) async {
    final json = await requestJson<Map<String, dynamic>>(
      '/api/external/translate',
      method: 'POST',
      body: {'text': text, 'targetLanguage': targetLanguage},
      contentType: 'application/json',
    );
    return json['translatedText'] as String;
  }

  Future<GameAchievementsResponse> getGameAchievements({
    String? steamAppId,
    String? rawgId,
    String? title,
    String? externalSource,
    String? externalId,
  }) {
    final query = <String, dynamic>{
      'steamAppId': ?steamAppId,
      'rawgId': ?rawgId,
      'title': ?title,
      'externalSource': ?externalSource,
      'externalId': ?externalId,
    };
    return requestJson<GameAchievementsResponse>(
      '/api/external/games/achievements',
      query: query,
      parse: (json) =>
          GameAchievementsResponse.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<MediaDetail> syncSteamAchievements(String mediaId) =>
      requestJson<MediaDetail>(
        '/api/external/games/achievements',
        method: 'POST',
        query: {'mediaId': mediaId},
        receiveTimeout: const Duration(seconds: 20),
        parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
      );

  Future<List<GameRelatedItem>> getGameRelated({
    String? rawgId,
    String? mediaId,
    String? title,
    String? externalSource,
    String? externalId,
    bool forceRefresh = false,
  }) {
    final query = <String, dynamic>{
      'rawgId': ?rawgId,
      'mediaId': ?mediaId,
      'title': ?title,
      'externalSource': ?externalSource,
      'externalId': ?externalId,
      if (forceRefresh) 'refresh': true,
    };
    return requestJson<List<GameRelatedItem>>(
      '/api/external/games/related',
      query: query,
      parse: (json) => (json as List<dynamic>)
          .map((e) => GameRelatedItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<List<ExternalRecommendation>> loadRecommendations(
    String id,
    String source, {
    required bool forceRefresh,
  }) => requestJson<List<ExternalRecommendation>>(
    '$mediaEndpoint/$id/recommendations',
    method: 'POST',
    query: {'source': source, 'forceRefresh': forceRefresh},
    parse: (json) => (json as List<dynamic>)
        .map((e) => ExternalRecommendation.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  /// Related / recommended titles for one source. `kind` is "related" or
  /// "recommendations"; the caller must name the source explicitly because
  /// these are only ever fetched on request.
  Future<List<ExternalRelation>> getExternalRelations({
    String? type,
    String? mediaId,
    String? externalId,
    String? externalSource,
    String? title,
    required String source,
    required String kind,
    bool forceRefresh = false,
  }) {
    final query = <String, dynamic>{
      'type': ?type,
      'mediaId': ?mediaId,
      'externalId': ?externalId,
      'externalSource': ?externalSource,
      'title': ?title,
      'source': source,
      'kind': kind,
      if (forceRefresh) 'refresh': true,
    };
    return requestJson<List<ExternalRelation>>(
      '/api/external/relations',
      query: query,
      parse: (json) => (json as List<dynamic>)
          .map((e) => ExternalRelation.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<CalendarScheduleDto> getCalendar({
    String? from,
    String? to,
    CancelToken? cancelToken,
  }) {
    final query = <String, dynamic>{'from': ?from, 'to': ?to};
    return requestJson<CalendarScheduleDto>(
      '$mediaEndpoint/calendar',
      query: query,
      cancelToken: cancelToken,
      parse: (json) =>
          CalendarScheduleDto.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<MediaDetail> triggerAutoRefresh(String mediaId) =>
      requestJson<MediaDetail>(
        '$mediaEndpoint/$mediaId/auto-refresh/trigger',
        method: 'POST',
        parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
      );

  Future<MediaDetail> setAutoRefreshInterval(String mediaId, int? days) =>
      requestJson<MediaDetail>(
        '$mediaEndpoint/$mediaId/auto-refresh',
        method: 'PUT',
        body: {'intervalDays': days},
        parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
      );

  /// RFC 5545 calendar feed (episodes + releases) for external calendars.
  Future<Uint8List> exportCalendarIcs() =>
      _exportBytes('$mediaEndpoint/calendar/ics');

  /// Titles with a release in the next 30 days the user is behind on
  /// (ongoings + franchise sequels).
  Future<List<BacklogDeadlineDto>> getBacklogDeadlines({
    CancelToken? cancelToken,
  }) {
    return requestJson<List<BacklogDeadlineDto>>(
      '$mediaEndpoint/calendar/backlog-deadlines',
      cancelToken: cancelToken,
      parse: (json) => (json as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .where(
            (e) => CalendarEventKind.tryFromWire(e['kind'] as String) != null,
          )
          .map(BacklogDeadlineDto.fromJson)
          .toList(),
    );
  }

  /// Library rows the enrichment job parked in `NeedsReview`, each with its
  /// candidate matches.
  Future<List<PendingMatchItemDto>> getPendingMatches() {
    return requestJson<List<PendingMatchItemDto>>(
      '$mediaEndpoint/pending-matches',
      parse: (json) => (json as List<dynamic>)
          .map((e) => PendingMatchItemDto.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Applies the candidate the user confirmed and returns the enriched row.
  Future<MediaDetail> resolvePendingMatch(
    String id, {
    required String externalId,
    required String source,
    String? type,
    String? title,
  }) => requestJson<MediaDetail>(
    '$mediaEndpoint/$id/resolve-match',
    method: 'POST',
    body: {
      'externalId': externalId,
      'source': source,
      'type': ?type,
      'title': ?title,
    },
    contentType: 'application/json',
    parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
  );

  /// Skips one review row: candidates are wiped, the row goes back to Ready.
  Future<void> dismissPendingMatch(String id) =>
      requestVoid('$mediaEndpoint/$id/dismiss-match', method: 'POST');

  /// Skips every review row at once.
  Future<void> dismissAllPendingMatches() =>
      requestVoid('$mediaEndpoint/dismiss-all-matches', method: 'POST');

  /// Auto-picks the top candidate of every review row that scans strong
  /// enough; weak rows stay in review.
  Future<ResolveAllResult> resolveAllPendingMatchesByPriority() =>
      requestJson<ResolveAllResult>(
        '$mediaEndpoint/resolve-all-by-priority',
        method: 'POST',
        parse: (json) =>
            ResolveAllResult.fromJson(json as Map<String, dynamic>),
      );

  /// Verdict "merge" on a duplicate-conflict review row: the duplicate's
  /// sources, ratings and missing data join the existing title and the
  /// duplicate row is deleted, so the library keeps one card.
  Future<MediaDetail> mergeDuplicateSources(
    String existingId,
    String duplicateId,
  ) => requestJson<MediaDetail>(
    '$mediaEndpoint/$existingId/merge-duplicate/$duplicateId',
    method: 'POST',
    parse: (json) => MediaDetail.fromJson(json as Map<String, dynamic>),
  );

  Future<List<HistoryEvent>> getHistoryEvents({String? mediaId, String? date}) {
    final query = <String, dynamic>{'mediaId': ?mediaId, 'date': ?date};
    // Both history pickers supply a local day. Keep date for older servers.
    // Construct the next midnight in local time since DST can change the offset.
    if (date != null) {
      final start = DateTime.parse(date);
      final end = DateTime(start.year, start.month, start.day + 1);
      query['fromUtc'] = start.toUtc().toIso8601String();
      query['toUtc'] = end.toUtc().toIso8601String();
    }
    return requestJson<List<HistoryEvent>>(
      '/api/history',
      query: query,
      parse: (json) => (json as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .where(
            (e) => HistoryEventType.tryFromWire(e['type'] as String) != null,
          )
          .map(HistoryEvent.fromJson)
          .toList(),
    );
  }

  Future<void> clearAllHistory() =>
      requestVoid('/api/history', method: 'DELETE');

  /// Removes one activity-log entry. `id` is the event id, as listed by
  /// getHistoryEvents.
  Future<void> deleteHistoryEvent(String id) =>
      requestVoid('/api/history/$id', method: 'DELETE');

  Future<Uint8List> exportBackup() =>
      _exportBytes('/api/settings/backup/export');

  /// Clean, import-compatible dump of the whole library (fields match the
  /// Custom Import parser).
  Future<Uint8List> exportLibraryJson() =>
      _exportBytes('/api/settings/export/json');

  /// RFC 4180 CSV dump of the whole library, UTF-8 BOM included for Excel.
  Future<Uint8List> exportLibraryCsv() =>
      _exportBytes('/api/settings/export/csv');

  /// Returns true if the archive is staged and the server needs a restart.
  Future<bool> restoreBackup(
    Uint8List backupBytes, {
    String fileName = 'backup',
  }) async {
    final form = FormData.fromMap(<String, dynamic>{
      'backupFile': MultipartFile.fromBytes(backupBytes, filename: fileName),
    });
    final response = await _fetch<dynamic>(
      _opts('/api/settings/backup/restore', method: 'POST', body: form),
    );
    if (!_isOk(response)) {
      await _throwApiError(response);
    }
    return response.statusCode == 202;
  }

  Future<void> resetAllData({bool keepApiKeys = true}) => requestVoid(
    '/api/settings/reset',
    method: 'POST',
    body: {'keepApiKeys': keepApiKeys},
  );

  Future<Map<String, int>> getResetCategoryCounts() => requestJson(
    '/api/settings/reset/categories',
    parse: (json) => (json as Map<String, dynamic>).map(
      (category, count) => MapEntry(category, (count as num).toInt()),
    ),
  );

  Future<void> resetMediaCategory(String category, int expectedCount) =>
      requestVoid(
        '/api/settings/reset',
        method: 'POST',
        body: {'mediaType': category, 'expectedCount': expectedCount},
      );

  Future<void> resetMediaCategories(Map<String, int> expectedCounts) {
    if (expectedCounts.length == 1) {
      final category = expectedCounts.entries.single;
      return resetMediaCategory(category.key, category.value);
    }

    return requestVoid(
      '/api/settings/reset/selected-categories',
      method: 'POST',
      body: expectedCounts,
    );
  }

  Future<ApiTokensResponse> getApiTokensWithPolicy() =>
      requestJson<ApiTokensResponse>(
        '/api/settings/api-tokens',
        parse: (json) {
          if (json is List<dynamic>) {
            return ApiTokensResponse(
              authRequirementMode: 'public_ip_only',
              tokens: json
                  .map(
                    (e) => ApiTokenSummary.fromJson(e as Map<String, dynamic>),
                  )
                  .toList(),
            );
          }
          return ApiTokensResponse.fromJson(json as Map<String, dynamic>);
        },
      );

  Future<List<ApiTokenSummary>> getApiTokens() async =>
      (await getApiTokensWithPolicy()).tokens;

  Future<CreateApiTokenResponse> createApiToken(
    String name, {
    int? expiresInDays,
    bool canRead = true,
    bool canWrite = true,
    bool canDelete = true,
    String endpointRuleMode = 'all',
    List<String> endpointScopes = const [],
  }) {
    return requestJson<CreateApiTokenResponse>(
      '/api/settings/api-tokens',
      method: 'POST',
      body: {
        'name': name,
        'expiresInDays': expiresInDays,
        'canRead': canRead,
        'canWrite': canWrite,
        'canDelete': canDelete,
        'endpointRuleMode': endpointRuleMode,
        'endpointScopes': endpointScopes,
      },
      contentType: 'application/json',
      parse: (json) =>
          CreateApiTokenResponse.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<ApiTokenSummary> updateApiToken(
    String id, {
    required String name,
    bool canRead = true,
    bool canWrite = true,
    bool canDelete = true,
    String endpointRuleMode = 'all',
    List<String> endpointScopes = const [],
  }) {
    return requestJson<ApiTokenSummary>(
      '/api/settings/api-tokens/$id',
      method: 'PUT',
      body: {
        'name': name,
        'canRead': canRead,
        'canWrite': canWrite,
        'canDelete': canDelete,
        'endpointRuleMode': endpointRuleMode,
        'endpointScopes': endpointScopes,
      },
      contentType: 'application/json',
      parse: (json) => ApiTokenSummary.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<void> revokeApiToken(String id) =>
      requestVoid('/api/settings/api-tokens/$id', method: 'DELETE');

  Future<String> getAuthPolicy() => requestJson<String>(
    '/api/settings/auth-policy',
    parse: (json) =>
        (json as Map<String, dynamic>)['authRequirementMode'] as String? ??
        'public_ip_only',
  );

  Future<String> saveAuthPolicy(String authRequirementMode) =>
      requestJson<String>(
        '/api/settings/auth-policy',
        method: 'PUT',
        body: {'authRequirementMode': authRequirementMode},
        contentType: 'application/json',
        parse: (json) =>
            (json as Map<String, dynamic>)['authRequirementMode'] as String? ??
            authRequirementMode,
      );

  Future<UpdateCheckResult> checkAppUpdate() => requestJson<UpdateCheckResult>(
    '/api/settings/update/check',
    trackActivity: false,
    parse: (json) => UpdateCheckResult.fromJson(json as Map<String, dynamic>),
  );

  Future<void> applyAppUpdate() => requestVoid(
    '/api/system/updates/apply',
    method: 'POST',
    receiveTimeout: const Duration(minutes: 5),
    trackActivity: false,
  );

  Future<UpdateInstallProgress> getUpdateProgress() =>
      requestJson<UpdateInstallProgress>(
        '/api/system/updates/progress',
        trackActivity: false,
        parse: (json) =>
            UpdateInstallProgress.fromJson(json as Map<String, dynamic>),
      );

  Future<StorageSettings> getStorageSettings() => requestJson<StorageSettings>(
    '/api/settings/storage',
    parse: (json) => StorageSettings.fromJson(json as Map<String, dynamic>),
  );

  Future<bool> saveStorageSettings(StorageRequest payload) async {
    final json = await requestJson<Map<String, dynamic>>(
      '/api/settings/storage',
      method: 'POST',
      body: payload.toJson(),
      contentType: 'application/json',
    );
    return json['restartScheduled'] as bool;
  }

  Future<List<GoalDto>> getGoals(int year) => requestJson<List<GoalDto>>(
    '/api/goals?year=$year',
    parse: (json) => (json as List<dynamic>)
        .map((e) => GoalDto.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<GoalDto> createGoal(CreateGoalPayload payload) => requestJson<GoalDto>(
    '/api/goals',
    method: 'POST',
    body: payload.toJson(),
    contentType: 'application/json',
    parse: (json) => GoalDto.fromJson(json as Map<String, dynamic>),
  );

  Future<void> deleteGoal(String id) =>
      requestVoid('/api/goals/$id', method: 'DELETE');

  Future<List<ApiRateLimitStatus>> getRateLimits() =>
      requestJson<List<ApiRateLimitStatus>>(
        '/api/system/rate-limits',
        parse: (json) => (json as List<dynamic>)
            .map((e) => ApiRateLimitStatus.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Future<OfflineDatabasesSummaryDto> getOfflineDatabases() =>
      requestJson<OfflineDatabasesSummaryDto>(
        '/api/settings/offline-databases',
        parse: (json) =>
            OfflineDatabasesSummaryDto.fromJson(json as Map<String, dynamic>),
      );

  Future<void> reindexOfflineDatabases() =>
      requestVoid('/api/settings/offline-databases/reindex', method: 'POST');

  Future<void> deleteOfflineDatabaseDump(String dumpFileName) => requestVoid(
    '/api/settings/offline-databases/dumps/${Uri.encodeComponent(dumpFileName)}',
    method: 'DELETE',
  );

  Future<SearchCacheInfoDto> getSearchCacheInfo() =>
      requestJson<SearchCacheInfoDto>(
        '/api/settings/search-cache',
        parse: (json) =>
            SearchCacheInfoDto.fromJson(json as Map<String, dynamic>),
      );

  Future<void> clearSearchCache() =>
      requestVoid('/api/settings/search-cache', method: 'DELETE');

  Future<FranchiseReindexResult> reindexFranchises() =>
      requestJson<FranchiseReindexResult>(
        '/api/settings/franchises/reindex',
        method: 'POST',
        receiveTimeout: Duration.zero,
        parse: (json) =>
            FranchiseReindexResult.fromJson(json as Map<String, dynamic>),
      );

  Future<OfflineModeResponse> getOfflineMode() =>
      requestJson<OfflineModeResponse>(
        '/api/settings/offline-mode',
        parse: (json) =>
            OfflineModeResponse.fromJson(json as Map<String, dynamic>),
      );

  Future<bool> setOfflineMode(bool offlineMode) async {
    final json = await requestJson<Map<String, dynamic>>(
      '/api/settings/offline-mode',
      method: 'PUT',
      body: {'offlineMode': offlineMode},
      contentType: 'application/json',
    );
    return json['offlineMode'] as bool;
  }
}

/// Response to a request to enable or disable a source.
class ToggleResult {
  final bool success;
  final bool isEnabled;
  const ToggleResult({required this.success, required this.isEnabled});

  factory ToggleResult.fromJson(Map<String, dynamic> json) => ToggleResult(
    success: json['success'] as bool,
    isEnabled: json['isEnabled'] as bool,
  );
}

/// Response returned when saving or reading a source key.
class SourceKeyStatus {
  final bool success;
  final bool hasKey;
  final String? maskedKey;
  final int? userId;
  const SourceKeyStatus({
    required this.success,
    required this.hasKey,
    required this.maskedKey,
    this.userId,
  });

  factory SourceKeyStatus.fromJson(Map<String, dynamic> json) {
    final rawUserId = (json['userId'] as num?)?.toInt();
    return SourceKeyStatus(
      success: json['success'] as bool,
      hasKey: json['hasKey'] as bool,
      maskedKey: json['maskedKey'] as String?,
      userId: rawUserId != null && rawUserId > 0 ? rawUserId : null,
    );
  }
}

/// Response to a proxy settings update.
class ProxySaveResult {
  final bool success;
  final bool enabled;
  final bool hasPassword;
  final String? maskedPassword;
  final List<String> proxiedSources;
  const ProxySaveResult({
    required this.success,
    required this.enabled,
    required this.hasPassword,
    required this.maskedPassword,
    required this.proxiedSources,
  });

  factory ProxySaveResult.fromJson(Map<String, dynamic> json) =>
      ProxySaveResult(
        success: json['success'] as bool,
        enabled: json['enabled'] as bool,
        hasPassword: json['hasPassword'] as bool,
        maskedPassword: json['maskedPassword'] as String?,
        proxiedSources: (json['proxiedSources'] as List<Object?>? ?? const [])
            .cast<String>()
            .toList(),
      );
}

/// Result of a proxy connectivity test.
class ProxyTestResult {
  final bool success;
  final int latencyMs;
  final String message;
  const ProxyTestResult({
    required this.success,
    required this.latencyMs,
    required this.message,
  });

  factory ProxyTestResult.fromJson(Map<String, dynamic> json) =>
      ProxyTestResult(
        success: json['success'] as bool,
        latencyMs: (json['latencyMs'] as num).toInt(),
        message: json['message'] as String,
      );
}

/// Response to a per-source proxy update.
class SourceProxyToggleResult {
  final bool success;
  final bool isProxied;
  final List<String> proxiedSources;
  const SourceProxyToggleResult({
    required this.success,
    required this.isProxied,
    required this.proxiedSources,
  });

  factory SourceProxyToggleResult.fromJson(Map<String, dynamic> json) =>
      SourceProxyToggleResult(
        success: json['success'] as bool,
        isProxied: json['isProxied'] as bool,
        proxiedSources: (json['proxiedSources'] as List<Object?>? ?? const [])
            .cast<String>()
            .toList(),
      );
}

/// Result of resolving all pending matches by priority.
class ResolveAllResult {
  final int resolvedCount;
  final int skippedCount;
  const ResolveAllResult({
    required this.resolvedCount,
    required this.skippedCount,
  });

  factory ResolveAllResult.fromJson(Map<String, dynamic> json) =>
      ResolveAllResult(
        resolvedCount: (json['resolvedCount'] as num).toInt(),
        skippedCount: (json['skippedCount'] as num).toInt(),
      );
}

/// Shared API client for the selected server. Startup supplies the base URL,
/// and the request callbacks update the global network activity provider.
class ApiBaseUrlController extends Notifier<String> {
  final String _initialUrl;

  ApiBaseUrlController([this._initialUrl = '']);

  @override
  String build() =>
      ref.watch(serverSessionProvider.select((s) => s.connection?.url)) ??
      _initialUrl;

  void set(String url) => state = url;
}

final apiBaseUrlProvider = NotifierProvider<ApiBaseUrlController, String>(
  ApiBaseUrlController.new,
);

class ApiTokenController extends Notifier<String?> {
  final String? _initialToken;

  ApiTokenController([this._initialToken]);

  @override
  String? build() {
    final connection = ref.watch(
      serverSessionProvider.select((s) => s.connection),
    );
    return connection == null ? _initialToken : connection.token;
  }

  void set(String? token) {
    final trimmed = token?.trim();
    state = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

final apiTokenProvider = NotifierProvider<ApiTokenController, String?>(
  ApiTokenController.new,
);

final apiClientProvider = Provider<TsundokuApi>((ref) {
  final connection = ref.watch(
    serverSessionProvider.select((s) => s.connection),
  );
  final api = TsundokuApi.create(
    baseUrl: connection?.url ?? ref.watch(apiBaseUrlProvider),
    apiToken: connection == null
        ? ref.watch(apiTokenProvider)
        : connection.token,
  );
  final activity = ref.read(networkActivityProvider.notifier);
  var disposed = false;
  var activeRequests = 0;
  api
    // Defer the update so requests started from widget lifecycle callbacks do
    // not mutate a provider during build.
    ..onRequestStart = () {
      Future<void>.microtask(() {
        if (disposed) return;
        activeRequests++;
        activity.begin();
      });
    }
    ..onRequestEnd = () {
      Future<void>.microtask(() {
        if (disposed) return;
        activeRequests--;
        activity.end();
      });
    };
  ref.onDispose(() {
    disposed = true;
    if (activeRequests > 0) {
      Future<void>.microtask(() => activity.end(activeRequests));
    }
    api
      ..onRequestStart = null
      ..onRequestEnd = null;
  });
  return api;
});
