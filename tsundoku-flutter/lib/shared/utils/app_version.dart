library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Compile-time application version injected via `--dart-define=TSUNDOKU_VERSION=X.Y.Z`
/// (kept in sync with `pubspec.yaml` and root `VERSION`).
const String kBuiltAppVersion = String.fromEnvironment(
  'TSUNDOKU_VERSION',
  defaultValue: '0.3.3',
);

const String _cachedAppVersionKey = 'tsundoku_last_known_app_version';

/// Resolves the initial version synchronously at startup before `runApp`.
String resolveInitialAppVersion(SharedPreferences? prefs) {
  final cached = _normalizeVersion(prefs?.getString(_cachedAppVersionKey));
  final built = _normalizeVersion(kBuiltAppVersion);
  if (cached == null) return built ?? '0.3.3';
  if (built == null) return cached;
  return _compareSemver(cached, built) >= 0 ? cached : built;
}

String? _normalizeVersion(String? raw) {
  if (raw == null) return null;
  final clean = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
  return clean.isEmpty ? null : clean;
}

int _compareSemver(String a, String b) {
  final pa = a.split('-').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final pb = b.split('-').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}

class AppVersionController extends Notifier<String> {
  final String _initialVersion;
  final SharedPreferences? _prefs;

  AppVersionController([
    this._initialVersion = kBuiltAppVersion,
    this._prefs,
  ]);

  @override
  String build() => _normalizeVersion(_initialVersion) ?? kBuiltAppVersion;

  void setConfirmedVersion(String version) {
    final normalized = _normalizeVersion(version);
    if (normalized == null || normalized == state) return;
    state = normalized;
    _prefs?.setString(_cachedAppVersionKey, normalized);
  }
}

final appVersionProvider =
    NotifierProvider<AppVersionController, String>(AppVersionController.new);
