import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A sampled RGB value belongs to the device, never to the saved preference.
/// The application root and picker share one subscription while either needs it.
final systemAccentProvider = Provider.autoDispose<Color?>((ref) {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.windows &&
          defaultTargetPlatform != TargetPlatform.linux)) {
    return null;
  }
  return ref.watch(_samples).asData?.value;
});

const _channel = MethodChannel('dev.tsundoku/system_accent');

Future<Object?> _invoke(String method) async {
  try {
    return await _channel.invokeMethod<Object?>(method);
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

final _samples = StreamProvider.autoDispose<Color?>((ref) {
  final samples = StreamController<Color?>();
  var generation = 0;
  Future<void> read() async {
    final request = ++generation;
    final rgb = await _invoke('read');
    if (!ref.mounted || generation != request) return;
    samples.add(
      rgb is int && rgb >= 0 && rgb <= 0xffffff
          ? Color(0xff000000 | rgb)
          : null,
    );
  }

  _channel.setMethodCallHandler((call) async {
    if (call.method == 'changed' && ref.mounted) await read();
  });
  ref.onDispose(() {
    _channel.setMethodCallHandler(null);
    unawaited(_invoke('stop'));
    unawaited(samples.close());
  });
  unawaited(read());
  return samples.stream.distinct();
});
