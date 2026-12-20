/// Platform facade for clipboard access, file dialogs, and window operations.
/// The implementation is selected in platform.dart.
library;

import 'dart:typed_data';
import 'dart:ui' show Rect, VoidCallback;

import '../utils/window_geometry.dart';

abstract interface class PlatformService {
  /// Initializes the desktop window. Saved geometry can override the centered
  /// 1440 × 900 default. The minimum size is 960 × 640. Does nothing on web.
  Future<void> initWindow({WindowGeometry? initialGeometry});

  /// Returns the current window size, position, and maximized state when
  /// available.
  Future<WindowGeometry?> getWindowGeometry();

  /// Applies the requested bounds and maximizes when indicated.
  Future<void> applyWindowGeometry(WindowGeometry geometry);

  /// Returns display bounds for clamping window geometry. An empty list means
  /// no bounds are available.
  Future<List<Rect>> getDisplayBounds();

  /// Registers a resize, move, maximize, or restore listener and returns a
  /// callback to remove it.
  VoidCallback addWindowGeometryListener(VoidCallback onChanged);

  /// Controls whether the application intercepts native window close
  /// requests.
  Future<void> setPreventClose(bool prevent);

  /// Listens for a native close request and returns a callback to remove the
  /// listener.
  VoidCallback addWindowCloseListener(VoidCallback onClose);

  /// Copies text to the platform clipboard.
  Future<void> copyText(String text);

  /// Copies image bytes that the caller has encoded as PNG.
  Future<void> copyImagePng(Uint8List pngBytes);

  /// Returns clipboard image bytes and MIME type, if an image is available.
  Future<({Uint8List bytes, String mimeType})?> pasteImage();

  /// Saves bytes using a native file dialog or a browser download.
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    bool atomic = false,
  });

  /// Returns a selected file, or null if canceled or unsupported.
  Future<({String name, Uint8List bytes})?> pickFile({
    List<String>? allowedExtensions,
  });

  /// Opens an external source page using the platform browser.
  Future<void> openExternalUrl(String url);

  /// Closes the application window.
  Future<void> closeWindow();
}
