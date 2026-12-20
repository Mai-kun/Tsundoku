/// Fallback for platforms without dart:io or dart:js_interop.
library;

import 'dart:typed_data';
import 'dart:ui' show Rect, VoidCallback;

import 'platform_service.dart';
import '../utils/window_geometry.dart';

PlatformService platformService = _UnsupportedPlatformService();

class _UnsupportedPlatformService implements PlatformService {
  @override
  Future<void> initWindow({WindowGeometry? initialGeometry}) async {}

  @override
  Future<WindowGeometry?> getWindowGeometry() async => null;

  @override
  Future<void> applyWindowGeometry(WindowGeometry geometry) async {}

  @override
  Future<List<Rect>> getDisplayBounds() async => const <Rect>[];

  @override
  VoidCallback addWindowGeometryListener(VoidCallback onChanged) => () {};

  @override
  Future<void> setPreventClose(bool prevent) async {}

  @override
  VoidCallback addWindowCloseListener(VoidCallback onClose) => () {};

  @override
  Future<void> copyText(String text) async => _unsupported();

  @override
  Future<void> copyImagePng(Uint8List pngBytes) async => _unsupported();

  @override
  Future<({Uint8List bytes, String mimeType})?> pasteImage() async => null;

  @override
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    bool atomic = false,
  }) async => _unsupported();

  @override
  Future<({String name, Uint8List bytes})?> pickFile({
    List<String>? allowedExtensions,
  }) async => _unsupported();

  @override
  Future<void> openExternalUrl(String url) async => _unsupported();

  @override
  Future<void> closeWindow() async => _unsupported();

  Never _unsupported() => throw UnsupportedError(
    'PlatformService requires dart:io or dart:js_interop.',
  );
}
