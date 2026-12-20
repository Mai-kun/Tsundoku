/// Native implementation for clipboard access, file dialogs, links, and
/// window geometry.
library;

// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size, VoidCallback;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:nativeapi/nativeapi.dart' as nativeapi;
import 'package:super_clipboard/super_clipboard.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/legacy.dart';

import 'platform_service.dart';
import '../utils/window_geometry.dart';

PlatformService platformService = const IoPlatformService();

class _NativeCloseListener with WindowListener {
  final VoidCallback _onClose;
  _NativeCloseListener(this._onClose);

  @override
  void onWindowClose() => _onClose();
}

/// Send size, position, and maximize changes to the same listener.
class _NativeGeometryListener with WindowListener {
  final VoidCallback _onChanged;
  _NativeGeometryListener(this._onChanged);

  @override
  void onWindowResize() => _onChanged();

  @override
  void onWindowMove() => _onChanged();

  @override
  void onWindowMaximize() => _onChanged();

  @override
  void onWindowUnmaximize() => _onChanged();
}

class IoPlatformService implements PlatformService {
  const IoPlatformService();

  static bool _windowInitialized = false;

  bool get _isDesktopWindow =>
      _windowInitialized &&
      (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

  @override
  Future<void> initWindow({WindowGeometry? initialGeometry}) async {
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      await windowManager.ensureInitialized();
      _windowInitialized = true;

      // Clamp saved geometry because the display configuration may have
      // changed.
      WindowGeometry restored = initialGeometry ?? const WindowGeometry();
      if (initialGeometry != null) {
        restored = clampWindowGeometry(
          initialGeometry,
          minimumSize: const Size(960, 640),
          displays: await _readDisplayBounds(),
        );
      }
      final size = Size(restored.width.toDouble(), restored.height.toDouble());
      final position = restored.x != null && restored.y != null
          ? Offset(restored.x!.toDouble(), restored.y!.toDouble())
          : null;

      final windowOptions = WindowOptions(
        size: size,
        minimumSize: const Size(960, 640),
        center: position == null,
        backgroundColor: Color(0xFF0D0F14),
        skipTaskbar: false,
        title: 'Tsundoku',
      );
      await windowManager.waitUntilReadyToShow(windowOptions, () async {
        await windowManager.setPreventClose(true);
        // WindowOptions cannot set the position. Apply the clamped bounds
        // after the window is ready.
        if (position != null) {
          await windowManager.setBounds(
            Rect.fromLTWH(position.dx, position.dy, size.width, size.height),
          );
        }
        if (restored.isMaximized) {
          await windowManager.maximize();
        }
        await windowManager.show();
        await windowManager.focus();
      });
      if (Platform.isLinux &&
          Platform.environment['TSUNDOKU_MANAGED_WINDOW'] == '1') {
        await _listenForWindowActivation();
      }
    }
  }

  Future<void> _listenForWindowActivation() async {
    final runtime = Platform.environment['XDG_RUNTIME_DIR'];
    if (runtime == null || runtime.isEmpty) return;
    try {
      final directory = await Directory('$runtime/tsundoku').create();
      final request = File('${directory.path}/activate-$pid');
      Future<void> activate() async {
        try {
          await request.delete();
        } on FileSystemException {
          return;
        }
        await windowManager.show();
        await windowManager.focus();
      }

      directory.watch(events: FileSystemEvent.create).listen((event) {
        if (event.path == request.path) unawaited(activate());
      }, onError: (Object _) {});
      await activate();
    } on FileSystemException {
      // Some Linux sessions have no writable runtime directory.
    }
  }

  Future<List<Rect>> _readDisplayBounds() async {
    try {
      if (!Platform.isLinux && !Platform.isWindows && !Platform.isMacOS) {
        return const <Rect>[];
      }
      return nativeapi.DisplayManager.instance
          .getAll()
          .map(
            (display) => Rect.fromLTWH(
              display.position.x.toDouble(),
              display.position.y.toDouble(),
              display.size.width.toDouble(),
              display.size.height.toDouble(),
            ),
          )
          .toList();
    } catch (_) {
      return const <Rect>[];
    }
  }

  @override
  Future<WindowGeometry?> getWindowGeometry() async {
    if (!_isDesktopWindow) return null;
    try {
      final bounds = await windowManager.getBounds();
      return WindowGeometry(
        width: bounds.width.round(),
        height: bounds.height.round(),
        x: bounds.left.round(),
        y: bounds.top.round(),
        isMaximized: await windowManager.isMaximized(),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> applyWindowGeometry(WindowGeometry geometry) async {
    if (!_isDesktopWindow) return;
    try {
      if (geometry.isMaximized) {
        await windowManager.maximize();
        return;
      }
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      }
      await windowManager.setBounds(
        Rect.fromLTWH(
          (geometry.x ?? 0).toDouble(),
          (geometry.y ?? 0).toDouble(),
          geometry.width.toDouble(),
          geometry.height.toDouble(),
        ),
      );
    } catch (_) {
      // Keep the current geometry if the window manager rejects the change.
    }
  }

  @override
  Future<List<Rect>> getDisplayBounds() => _readDisplayBounds();

  @override
  VoidCallback addWindowGeometryListener(VoidCallback onChanged) {
    if (!_isDesktopWindow) return () {};
    final listener = _NativeGeometryListener(onChanged);
    windowManager.addListener(listener);
    return () => windowManager.removeListener(listener);
  }

  @override
  Future<void> setPreventClose(bool prevent) async {
    if (!_windowInitialized) return;
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      await windowManager.setPreventClose(prevent);
    }
  }

  @override
  VoidCallback addWindowCloseListener(VoidCallback onClose) {
    if (!_windowInitialized ||
        !(Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      return () {};
    }
    final listener = _NativeCloseListener(onClose);
    windowManager.addListener(listener);
    return () => windowManager.removeListener(listener);
  }

  @override
  Future<void> copyText(String text) async {
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) return;
    final item = DataWriterItem()..add(Formats.plainText(text));
    await clipboard.write([item]);
  }

  @override
  Future<void> copyImagePng(Uint8List pngBytes) async {
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) return;
    final item = DataWriterItem(suggestedName: 'cover.png')
      ..add(Formats.png(pngBytes));
    await clipboard.write([item]);
  }

  @override
  Future<({Uint8List bytes, String mimeType})?> pasteImage() async {
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) return null;
    final reader = await clipboard.read();
    if (reader.canProvide(Formats.png)) {
      final completer = Completer<Uint8List?>();
      reader.getFile(Formats.png, (file) async {
        try {
          final bytes = await file.readAll();
          completer.complete(bytes);
        } catch (_) {
          completer.complete(null);
        }
      }, onError: (_) => completer.complete(null));
      final bytes = await completer.future;
      if (bytes != null && bytes.isNotEmpty) {
        return (bytes: bytes, mimeType: 'image/png');
      }
    }
    if (reader.canProvide(Formats.jpeg)) {
      final completer = Completer<Uint8List?>();
      reader.getFile(Formats.jpeg, (file) async {
        try {
          final bytes = await file.readAll();
          completer.complete(bytes);
        } catch (_) {
          completer.complete(null);
        }
      }, onError: (_) => completer.complete(null));
      final bytes = await completer.future;
      if (bytes != null && bytes.isNotEmpty) {
        return (bytes: bytes, mimeType: 'image/jpeg');
      }
    }
    return null;
  }

  @override
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    bool atomic = false,
  }) async {
    if (atomic &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      final path = await FilePicker.saveFile(fileName: suggestedName);
      if (path == null) return;
      final target = File(path);
      final staging = await target.parent.createTemp('.tsundoku-export-');
      try {
        final temporary = File(
          '${staging.path}${Platform.pathSeparator}backup.zip',
        );
        await temporary.writeAsBytes(bytes, flush: true);
        await temporary.rename(target.path);
      } finally {
        await staging.delete(recursive: true);
      }
      return;
    }
    await FilePicker.saveFile(fileName: suggestedName, bytes: bytes);
  }

  @override
  Future<({String name, Uint8List bytes})?> pickFile({
    List<String>? allowedExtensions,
  }) async {
    final result = await FilePicker.pickFiles(
      withData: true,
      type: allowedExtensions == null ? FileType.any : FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    final file = result?.files.singleOrNull;
    if (file == null || file.bytes == null) return null;
    return (name: file.name, bytes: file.bytes!);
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
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Future<void> closeWindow() async {
    if (Platform.isAndroid) {
      await SystemNavigator.pop();
      return;
    }
    if (!_windowInitialized) return;
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      await windowManager.destroy();
    }
  }
}
