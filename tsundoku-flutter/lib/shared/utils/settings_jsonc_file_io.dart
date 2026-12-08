/// Native local settings mirror. Desktop stores settings.jsonc beside the
/// executable. Flutter tests can inject storage.
library;

import 'dart:io';

import 'settings_jsonc_file_types.dart';
export 'settings_jsonc_file_types.dart';

bool get _isDesktop =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

bool get _isFlutterTester =>
    Platform.resolvedExecutable.toLowerCase().contains('flutter_tester');

String? _defaultSettingsPath() {
  if (!_isDesktop || _isFlutterTester) return null;
  // The desktop file lives beside the executable. Android uses the server and
  // preferences.
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  return '$exeDir${Platform.pathSeparator}settings.jsonc';
}

class IoSettingsJsoncFileStore implements SettingsJsoncFileStore {
  IoSettingsJsoncFileStore({String? customPath})
      : path = customPath ?? _defaultSettingsPath();

  @override
  final String? path;

  @override
  Future<String?> read() async {
    final filePath = path;
    if (filePath == null) return null;
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> write(String content) async {
    final filePath = path;
    if (filePath == null) return false;
    try {
      final file = File(filePath);
      await file.parent.create(recursive: true);
      await file.writeAsString(content, flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }
}

SettingsJsoncFileStore createSettingsJsoncFileStore() {
  if (Platform.isAndroid || _isFlutterTester) {
    // Android and tests use the server and preferences instead of a settings
    // file.
    return _AndroidSettingsJsoncFileStore();
  }
  return IoSettingsJsoncFileStore();
}

/// No executable-side mirror is available on Android.
class _AndroidSettingsJsoncFileStore implements SettingsJsoncFileStore {
  @override
  String? get path => null;

  @override
  Future<String?> read() async => null;

  @override
  Future<bool> write(String content) async => false;
}
