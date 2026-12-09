/// Selects native debug tooling for I/O platforms and a stub on web. Only
/// debug builds enable the native tooling.
library;

export 'dev_tools_stub.dart'
    if (dart.library.io) 'dev_tools_io.dart';
