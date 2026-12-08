/// Exports the native implementation on I/O platforms and the browser
/// implementation on web. Other targets use the fallback facade.
library;

export 'platform_service.dart';
export 'drop_zone.dart';
export 'platform_service_stub.dart'
    if (dart.library.js_interop) 'platform_service_web.dart'
    if (dart.library.io) 'platform_service_io.dart';
