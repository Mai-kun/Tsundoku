import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodCall, StandardMethodCodec;
import 'package:flutter_test/flutter_test.dart';

/// Send the drop plugin's in-memory payload through its actual channel.
Future<void> simulateImageDrop(WidgetTester tester, Finder target) async {
  final messenger = tester.binding.defaultBinaryMessenger;
  final bytes = Uint8List.fromList([137, 80, 78, 71]);
  // desktop_drop converts native screen coordinates to logical pixels on
  // Windows and Android. Other hosts supply logical coordinates already.
  final scale = Platform.isWindows || Platform.isAndroid
      ? tester.view.devicePixelRatio
      : 1.0;
  final position = tester.getCenter(target) * scale;
  Future<void> deliver(String method, List<Object> args) async {
    await messenger.handlePlatformMessage(
      'desktop_drop',
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  await deliver('entered', [position.dx, position.dy]);
  await deliver('performOperation_web', [
    {
      'uri': 'dropped.png',
      'name': 'dropped.png',
      'relativePath': 'dropped.png',
      'type': 'image/png',
      'data': bytes,
      'size': bytes.length,
      'lastModified': 0,
    },
  ]);
}
