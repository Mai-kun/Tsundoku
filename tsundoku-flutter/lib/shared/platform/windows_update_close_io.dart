import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

VoidCallback watchWindowsUpdateCloseRequest({
  required AsyncCallback flush,
  required AsyncCallback close,
}) {
  if (!Platform.isWindows) return () {};
  final path = Platform.environment['TSUNDOKU_WINDOWS_CLOSE_REQUEST'];
  if (path == null || path.isEmpty) return () {};
  return watchUpdateCloseMarker(File(path), flush: flush, close: close);
}

@visibleForTesting
VoidCallback watchUpdateCloseMarker(
  File marker, {
  required AsyncCallback flush,
  required AsyncCallback close,
}) {
  var disposed = false;
  var processing = false;
  Future<void> checkRequest() async {
    if (disposed || processing || !marker.existsSync()) return;
    processing = true;
    try {
      await flush();
      // The server can withdraw the request when its close deadline expires.
      if (!disposed && marker.existsSync()) await close();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    } finally {
      processing = false;
    }
  }

  final StreamSubscription<FileSystemEvent> subscription;
  try {
    subscription = marker.parent
        .watch(events: FileSystemEvent.create)
        .listen((_) => unawaited(checkRequest()), onError: (Object _) {});
  } on FileSystemException {
    return () {};
  }
  unawaited(checkRequest());
  return () {
    disposed = true;
    unawaited(subscription.cancel());
  };
}
