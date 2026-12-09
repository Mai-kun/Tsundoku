/// Uses a native player on desktop, an iframe on web, and an external browser
/// on other platforms.
library;

export 'trailer_player_stub.dart'
    if (dart.library.js_interop) 'trailer_player_web.dart'
    if (dart.library.io) 'trailer_player_io.dart';
