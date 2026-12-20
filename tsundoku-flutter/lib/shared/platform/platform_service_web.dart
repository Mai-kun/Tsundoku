/// Browser implementation of clipboard access, blob downloads, and external
/// links.
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'dart:ui' show Rect, VoidCallback;

import 'package:web/web.dart' as web;

import 'platform_service.dart';
import '../utils/window_geometry.dart';

PlatformService platformService = const WebPlatformService();

class WebPlatformService implements PlatformService {
  const WebPlatformService();

  @override
  Future<void> initWindow({WindowGeometry? initialGeometry}) async {
    // The browser controls window size and title.
  }

  @override
  Future<void> setPreventClose(bool prevent) async {}

  @override
  VoidCallback addWindowCloseListener(VoidCallback onClose) => () {};

  @override
  Future<void> copyText(String text) async {
    await web.window.navigator.clipboard.writeText(text).toDart;
  }

  @override
  Future<void> copyImagePng(Uint8List pngBytes) async {
    final blob = web.Blob(
      [pngBytes.toJS].toJS,
      web.BlobPropertyBag(type: 'image/png'),
    );
    final items = JSObject();
    items['image/png'] = blob;
    await web.window.navigator.clipboard
        .write([web.ClipboardItem(items)].toJS)
        .toDart;
  }

  @override
  Future<({Uint8List bytes, String mimeType})?> pasteImage() async {
    // Image paste requires the browser's Clipboard API or a paste event.
    return null;
  }

  @override
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    bool atomic = false,
  }) async {
    // Download through a blob URL and an anchor element.
    final blob = web.Blob([bytes.toJS].toJS);
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
    anchor.href = url;
    anchor.download = suggestedName;
    anchor.rel = 'noopener';
    web.document.body!.appendChild(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
  }

  @override
  Future<({String name, Uint8List bytes})?> pickFile({
    List<String>? allowedExtensions,
  }) {
    // Read the selected file as an array buffer on change.
    final completer = Completer<({String name, Uint8List bytes})?>();
    final input = web.document.createElement('input') as web.HTMLInputElement;
    input.type = 'file';
    if (allowedExtensions != null) {
      input.accept = allowedExtensions.map((ext) => '.$ext').join(',');
    }
    input.style.display = 'none';
    input.addEventListener(
      'cancel',
      ((web.Event event) {
        if (!completer.isCompleted) completer.complete(null);
        input.remove();
      }).toJS,
    );
    input.onChange.listen((_) async {
      final file = input.files?.item(0);
      if (file == null) {
        completer.complete(null);
        input.remove();
        return;
      }
      try {
        final buffer = await file.arrayBuffer().toDart;
        completer.complete((
          name: file.name,
          bytes: buffer.toDart.asUint8List(),
        ));
      } catch (_) {
        completer.complete(null);
      }
      input.remove();
    });
    web.document.body!.appendChild(input);
    input.click();
    return completer.future;
  }

  @override
  Future<void> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return;
    }
    web.window.open(uri.toString(), '_blank', 'noopener,noreferrer');
  }

  @override
  Future<void> closeWindow() async {
    web.window.close();
  }

  @override
  Future<WindowGeometry?> getWindowGeometry() async => null;

  @override
  Future<void> applyWindowGeometry(WindowGeometry geometry) async {}

  @override
  Future<List<Rect>> getDisplayBounds() async => const <Rect>[];

  @override
  VoidCallback addWindowGeometryListener(VoidCallback onChanged) => () {};
}
