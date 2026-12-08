/// 1:1 port of `mediatracker-ui/src/features/import-media/mangalibAuth.svelte.ts`.
///
/// MangaLib (SocialLib) auth state, shared by the import panel and the
/// settings sources tab. The Bearer token is picked up from the user's own
/// browser session (server-side detector, `detect-token` endpoint), persisted
/// through the encrypted source-key storage and never kept in the frontend;
/// only the non-secret User ID lives in persisted storage for one-click
/// imports.
///
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/api/api.dart';
import '../../shared/i18n/index.dart';
import '../../shared/ui/toast.dart';

const String userIdKey = 'mangalib_user_id';

/// Returns decimal user ID string when [raw] represents a positive integer (`> 0`);
/// rejects `0`, `"0"`, negative numbers, and non-numeric values.
String? normalizePositiveUserId(Object? raw) {
  if (raw == null) return null;
  if (raw is int) return raw > 0 ? '$raw' : null;
  if (raw is num) {
    final i = raw.toInt();
    return i > 0 ? '$i' : null;
  }
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = int.tryParse(trimmed);
    return parsed != null && parsed > 0 ? '$parsed' : null;
  }
  return null;
}

/// Decodes a JWT payload (Base64Url) and extracts a positive numeric user ID from
/// `sub`, `user_id`, `userId`, or `id`. Returns `null` when missing or `<= 0`.
String? extractUserIdFromJwt(String? token) {
  if (token == null) return null;
  var raw = token.trim();
  if (raw.isEmpty || raw.contains('•')) return null;
  if (raw.toLowerCase().startsWith('bearer ')) {
    raw = raw.substring(7).trim();
  }
  final parts = raw.split('.');
  if (parts.length < 2 || parts[1].isEmpty) return null;

  try {
    final decoded = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final payload = jsonDecode(decoded);
    if (payload is! Map<String, dynamic>) return null;

    for (final key in const ['sub', 'user_id', 'userId', 'id']) {
      final candidate = normalizePositiveUserId(payload[key]);
      if (candidate != null) return candidate;
    }

    final nestedUser = payload['user'];
    if (nestedUser is Map<String, dynamic>) {
      for (final key in const ['id', 'user_id', 'userId', 'sub']) {
        final candidate = normalizePositiveUserId(nestedUser[key]);
        if (candidate != null) return candidate;
      }
    }
  } catch (_) {
    return null;
  }
  return null;
}

@immutable
class MangalibAuthState {
  final bool checking;
  final bool connected;
  final String? maskedKey;
  final String userId;

  const MangalibAuthState({
    this.checking = true,
    this.connected = false,
    this.maskedKey,
    this.userId = '',
  });

  bool get hasActiveSession => connected;

  MangalibAuthState copyWith({
    bool? checking,
    bool? connected,
    String? maskedKey,
    String? userId,
  }) => MangalibAuthState(
    checking: checking ?? this.checking,
    connected: connected ?? this.connected,
    maskedKey: maskedKey ?? this.maskedKey,
    userId: userId ?? this.userId,
  );
}

class MangalibAuthController extends Notifier<MangalibAuthState> {
  int _statusRequest = 0;

  void _toast({
    required String title,
    required String description,
    ToastType type = ToastType.success,
  }) {
    ref
        .read(toastStoreProvider.notifier)
        .show(ToastOptions(title: title, description: description, type: type));
  }

  @override
  MangalibAuthState build() {
    ref.watch(apiClientProvider);
    return const MangalibAuthState(checking: true);
  }

  Future<String> readStoredMangalibUserId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(userIdKey);
      final normalized = normalizePositiveUserId(raw);
      if (normalized == null) {
        if (raw != null) {
          await prefs.remove(userIdKey);
        }
        return '';
      }
      return normalized;
    } catch (_) {
      return '';
    }
  }

  Future<void> refreshMangalibAuth() => readMangalibStatus();

  /// Reads the server-side key status. When [autoDetectIfMissing] is true and
  /// no token is saved yet, silently tries to pick up an active browser session.
  Future<void> readMangalibStatus({bool autoDetectIfMissing = false}) async {
    final api = ref.read(apiClientProvider);
    final request = ++_statusRequest;
    bool isCurrent() =>
        ref.mounted &&
        request == _statusRequest &&
        identical(api, ref.read(apiClientProvider));

    try {
      final status = await api.getSourceKeyStatus('mangalib');
      if (!isCurrent()) return;
      final storedId = await readStoredMangalibUserId();
      if (!isCurrent()) return;
      final serverId = normalizePositiveUserId(status.userId);
      final effectiveId = serverId ?? storedId;
      if (serverId != null && storedId != serverId) {
        try {
          final prefs = await SharedPreferences.getInstance();
          if (!isCurrent()) return;
          await prefs.setString(userIdKey, serverId);
        } catch (_) {}
      }
      if (!isCurrent()) return;
      state = state.copyWith(
        connected: status.hasKey,
        maskedKey: status.maskedKey,
        userId: effectiveId,
      );
      if (autoDetectIfMissing && !status.hasKey) {
        final detected = await api.detectMangalibBrowserSession();
        if (isCurrent() && detected != null && detected.success) {
          await adoptBrowserSession(detected.userId);
        }
      }
    } catch (_) {
      // Status is cosmetic; the import itself degrades to manual token entry.
    } finally {
      if (isCurrent()) state = state.copyWith(checking: false);
    }
  }

  /// Manual token fallback (when browser pickup is unavailable): persists the
  /// token the user pasted by hand. Returns true when the token was saved and
  /// the shared state now reports connected.
  Future<bool> saveMangalibToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return false;
    final dict = translationsFor(ref.read(i18nProvider));
    try {
      await ref.read(apiClientProvider).saveSourceKey('mangalib', trimmed);
      final jwtUserId = extractUserIdFromJwt(trimmed);
      if (jwtUserId != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(userIdKey, jwtUserId);
        } catch (_) {}
      }
      await readMangalibStatus();
      _toast(
        title: dict.importModal.mangalibAuth.connectedToast,
        description: dict.toast.descAuth,
      );
      return true;
    } catch (error) {
      _toast(
        title: dict.importModal.mangalibAuth.saveFailed,
        description: dict.toast.descRetry,
        type: ToastType.error,
      );
      return false;
    }
  }

  /// Applies a session picked up from the user's browser (server already
  /// stored the token encrypted): remembers the non-secret User ID for
  /// one-click imports and refreshes the shared state so the card flips to
  /// connected.
  Future<void> adoptBrowserSession(int? userId) async {
    final validId = normalizePositiveUserId(userId);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (validId != null) {
        await prefs.setString(userIdKey, validId);
      } else if (prefs.getString(userIdKey)?.trim() == '0') {
        await prefs.remove(userIdKey);
      }
    } catch (_) {
      // Storage unavailable: the user can still type the ID manually.
    }
    // Read the server status directly: the detector already persisted the
    // token.
    await readMangalibStatus();
    final dict = translationsFor(ref.read(i18nProvider));
    _toast(
      title: dict.importModal.mangalibAuth.connectedToast,
      description: dict.toast.descAuth,
    );
  }

  /// Clears the stored token and the remembered User ID.
  Future<bool> disconnectMangalib() async {
    final dict = translationsFor(ref.read(i18nProvider));
    try {
      await ref.read(apiClientProvider).saveSourceKey('mangalib', '');
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(userIdKey);
      } catch (_) {
        // Ignore: nothing to clean up locally.
      }
      await refreshMangalibAuth();
      _toast(
        title: dict.importModal.mangalibAuth.disconnectedToast,
        description: dict.toast.descAuthOff,
      );
      return true;
    } catch (_) {
      _toast(
        title: dict.importModal.mangalibAuth.saveFailed,
        description: dict.toast.descRetry,
        type: ToastType.error,
      );
      return false;
    }
  }
}

final mangalibAuthProvider =
    NotifierProvider<MangalibAuthController, MangalibAuthState>(
      MangalibAuthController.new,
    );
