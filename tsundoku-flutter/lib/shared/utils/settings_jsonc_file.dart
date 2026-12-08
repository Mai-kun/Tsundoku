/// Selects the local settings mirror implementation. Web keeps server
/// synchronization without a local file.
library;

export 'settings_jsonc_file_stub.dart'
    if (dart.library.io) 'settings_jsonc_file_io.dart'
    if (dart.library.js_interop) 'settings_jsonc_file_web.dart';
