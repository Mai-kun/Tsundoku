library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../api/server_session.dart';

/// Compile-time application version injected via `--dart-define=TSUNDOKU_VERSION=X.Y.Z`
/// (kept in sync with `pubspec.yaml` and root `VERSION`).
const String kBuiltAppVersion = String.fromEnvironment('TSUNDOKU_VERSION');
const String _unknownVersion = '0.0.0';

/// Reads the version of this build. A backend version is scoped to the current
/// update check because the app can connect to different servers.
Future<String> resolveInitialAppVersion() async {
  final built = _normalizeVersion(kBuiltAppVersion);
  if (built != null) return built;

  try {
    final package = await PackageInfo.fromPlatform();
    return _normalizeVersion(package.version) ?? _unknownVersion;
  } on Exception {
    return _unknownVersion;
  }
}

String? _normalizeVersion(String? raw) {
  if (raw == null) return null;
  final clean = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
  return clean.isEmpty ? null : clean;
}

class AppVersionController extends Notifier<String> {
  final String _initialVersion;

  AppVersionController([this._initialVersion = kBuiltAppVersion]);

  @override
  String build() {
    ref.watch(serverSessionEpochProvider);
    return _normalizeVersion(_initialVersion) ?? _unknownVersion;
  }

  void setConfirmedVersion(String version) {
    final normalized = _normalizeVersion(version);
    if (normalized == null || normalized == state) return;
    state = normalized;
  }
}

final appVersionProvider = NotifierProvider<AppVersionController, String>(
  AppVersionController.new,
);
