/// Fallback mirror implementation for platforms without a local file.
library;

import 'settings_jsonc_file_types.dart';
export 'settings_jsonc_file_types.dart';

class NoopSettingsJsoncFileStore implements SettingsJsoncFileStore {
  const NoopSettingsJsoncFileStore();

  @override
  String? get path => null;

  @override
  Future<String?> read() async => null;

  @override
  Future<bool> write(String content) async => false;
}

SettingsJsoncFileStore createSettingsJsoncFileStore() =>
    const NoopSettingsJsoncFileStore();
