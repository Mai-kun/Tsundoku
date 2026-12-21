import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/theme/system_accent.dart';

const _channel = MethodChannel('dev.tsundoku/system_accent');

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  Future<void> changed() async {
    await messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(const MethodCall('changed')),
      null,
    );
  }

  Future<void> settle(ProviderContainer container) async {
    // Drain codec and stream microtasks before waiting for provider updates.
    await Future<void>.delayed(Duration.zero);
    await container.pump();
  }

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.windows);
  tearDown(() {
    messenger.setMockMethodCallHandler(_channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'picker and theme share one read and release their last watch',
    () async {
      final calls = <String>[];
      final lateReply = Completer<int>();
      messenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call.method);
        if (calls.length == 1) return lateReply.future;
        return 0x123456;
      });
      final container = ProviderContainer.test();
      final first = container.listen(systemAccentProvider, (_, _) {});
      final second = container.listen(systemAccentProvider, (_, _) {});
      expect(first.read(), isNull);
      expect(calls, ['read']);
      await changed();
      await settle(container);
      expect(second.read(), const Color(0xff123456));
      lateReply.complete(0xabcdef);
      await settle(container);
      expect(first.read(), const Color(0xff123456));
      first.close();
      await container.pump();
      expect(calls, ['read', 'read']);
      second.close();
      await container.pump();
      await settle(container);
      await changed();
      expect(calls, ['read', 'read', 'stop']);
    },
  );

  test('Linux portal absence or invalid samples revert to palette', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final responses = <Object?>[0, null, 0xffffff, -1, 0x1000000, 'bad'];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      if (call.method != 'read') return null;
      if (responses.isEmpty) throw PlatformException(code: 'unavailable');
      return responses.removeAt(0);
    });
    final container = ProviderContainer.test();
    final sample = container.listen(systemAccentProvider, (_, _) {});
    await settle(container);
    expect(sample.read(), const Color(0xff000000));
    for (final expected in [
      null,
      const Color(0xffffffff),
      null,
      null,
      null,
      null,
    ]) {
      await changed();
      await settle(container);
      expect(sample.read(), expected);
    }
  });

  test('absent native host falls back without a provider error', () async {
    final container = ProviderContainer.test();
    final sample = container.listen(systemAccentProvider, (_, _) {});
    await settle(container);
    expect(sample.read(), isNull);
  });

  test('unsupported platforms never subscribe to accent events', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    var contacted = false;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      contacted = true;
      return 42;
    });
    final container = ProviderContainer.test();
    final sample = container.listen(systemAccentProvider, (_, _) {});
    await container.pump();
    expect(sample.read(), isNull);
    expect(contacted, isFalse);
  });
}
