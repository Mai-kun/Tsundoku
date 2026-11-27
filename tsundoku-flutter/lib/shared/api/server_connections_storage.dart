/// Условный импорт платформенного хранилища `connections.json` и автопоиска
/// `server-instance.json` (изоляция `dart:io` от веб/тест-слоя).
library;

export 'server_connections_storage_stub.dart'
    if (dart.library.io) 'server_connections_storage_io.dart';
