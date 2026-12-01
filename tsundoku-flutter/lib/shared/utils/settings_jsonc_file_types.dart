/// Контракт локального зеркала настроек: чтение/запись `settings.jsonc`
/// рядом с UI-бинарником (или в хранилище устройства). null path = локальное
/// зеркало недоступно (web, flutter-тестер) — синхронизация идёт через сервер.
library;

abstract interface class SettingsJsoncFileStore {
  /// Резолвленный путь к файлу или null, если платформа его не поддерживает.
  String? get path;

  Future<String?> read();

  /// false — записать не удалось (нет прав), настройки остаются в памяти/prefs.
  Future<bool> write(String content);
}
