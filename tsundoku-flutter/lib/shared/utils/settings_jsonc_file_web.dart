/// Web-имплементация: локального файла нет, зеркало недоступно — все
/// настройки живут на сервере (и в localStorage через shared_preferences).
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
