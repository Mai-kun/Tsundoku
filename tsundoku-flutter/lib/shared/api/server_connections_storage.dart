/// Selects platform storage and local server discovery without exposing
/// dart:io to web or tests.
library;

export 'server_connections_storage_stub.dart'
    if (dart.library.io) 'server_connections_storage_io.dart';
