import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/platform/windows_update_close_io.dart';

void main() {
  late Directory directory;
  late File marker;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('tsundoku-close-test-');
    marker = File('${directory.path}${Platform.pathSeparator}close-for-update');
  });

  tearDown(() => directory.delete(recursive: true));

  test('an existing request flushes queued work before closing', () async {
    await marker.create();
    final flushing = Completer<void>();
    final releaseFlush = Completer<void>();
    final closed = Completer<void>();
    final stop = watchUpdateCloseMarker(
      marker,
      flush: () async {
        flushing.complete();
        await releaseFlush.future;
      },
      close: () async => closed.complete(),
    );
    addTearDown(stop);

    await flushing.future.timeout(const Duration(seconds: 5));
    expect(closed.isCompleted, isFalse);
    releaseFlush.complete();
    await closed.future.timeout(const Duration(seconds: 5));
  });

  test('a withdrawn request does not close the window', () async {
    final flushing = Completer<void>();
    final releaseFlush = Completer<void>();
    final closed = Completer<void>();
    final stop = watchUpdateCloseMarker(
      marker,
      flush: () async {
        flushing.complete();
        await releaseFlush.future;
      },
      close: () async => closed.complete(),
    );
    addTearDown(stop);

    await marker.create();
    await flushing.future.timeout(const Duration(seconds: 5));
    await marker.delete();
    releaseFlush.complete();
    await Future<void>.delayed(Duration.zero);
    expect(closed.isCompleted, isFalse);
  });
}
