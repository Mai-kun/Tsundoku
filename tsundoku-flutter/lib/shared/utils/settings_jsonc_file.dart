/// Точка входа локального зеркала настроек `settings.jsonc` (условный экспорт).
///
/// Desktop/Android — файл рядом с `tsundoku_flutter.exe` (см.
/// `settings_jsonc_file_io.dart`); Web — локального файла нет (только
/// серверная синхронизация), см. `settings_jsonc_file_web.dart`.
library;

export 'settings_jsonc_file_stub.dart'
    if (dart.library.io) 'settings_jsonc_file_io.dart'
    if (dart.library.js_interop) 'settings_jsonc_file_web.dart';
