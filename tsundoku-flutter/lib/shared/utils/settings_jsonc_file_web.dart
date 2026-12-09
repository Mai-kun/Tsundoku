/// Web settings are synchronized through the server and browser preferences.
library;

import 'settings_jsonc_file_types.dart';
export 'settings_jsonc_file_types.dart';

class WebSettingsJsoncFileStore implements SettingsJsoncFileStore {
  const WebSettingsJsoncFileStore();

  @override
  String? get path => null;

  @override
  Future<String?> read() async => null;

  @override
  Future<bool> write(String content) async => false;
}

SettingsJsoncFileStore createSettingsJsoncFileStore() =>
    const WebSettingsJsoncFileStore();
