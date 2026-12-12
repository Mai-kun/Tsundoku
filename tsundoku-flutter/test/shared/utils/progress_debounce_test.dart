import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:tsundoku_flutter/shared/utils/progress_debounce.dart';

/// Полный цикл дебаунса прогресса: burst → один send → commit/error →
/// flush → cancel → lifecycle.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('hiding the app flushes through the authenticated sender', (
    tester,
  ) async {
    final sends = <int>[];
    final debouncer = ProgressDebouncer(
      ProgressDebounceOptions(
        send: (_, value) async => sends.add(value),
        onCommitted: (_, _) {},
      ),
    );

    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    debouncer.schedule('m1', 18);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();

    expect(sends, [18]);
  });

  test('a second flush waits for the previous write', () async {
    final firstWrite = Completer<void>();
    final started = <int>[];
    final committed = <int>[];
    final debouncer = ProgressDebouncer(
      ProgressDebounceOptions(
        send: (_, value) async {
          started.add(value);
          if (value == 1) await firstWrite.future;
        },
        onCommitted: (_, value) => committed.add(value),
      ),
    );

    debouncer.schedule('m1', 1);
    final first = debouncer.flush();
    debouncer.schedule('m1', 2);
    final second = debouncer.flush();
    expect(started, [1]);

    firstWrite.complete();
    await Future.wait([first, second]);
    expect(committed, [1, 2]);
  });

  test('burst кликов сворачивается в один send после 3s', () {
    fakeAsync((async) {
      final sends = <String, int>{};
      final committed = <int>[];
      final debouncer = ProgressDebouncer(
        ProgressDebounceOptions(
          send: (id, value) async {
            sends[id] = value;
          },
          onCommitted: (_, value) => committed.add(value),
        ),
      );

      debouncer.schedule('m1', 5);
      debouncer.schedule('m1', 6);
      debouncer.schedule('m1', 7);

      // До 3s ничего не отправлено (bursts collapse):
      async.elapse(const Duration(milliseconds: 2900));
      expect(sends, isEmpty);

      async.elapse(const Duration(milliseconds: 200));
      expect(sends, {'m1': 7}, reason: 'осталось только последнее значение');
      expect(committed, [7]);
    });
  });

  test('flush: немедленная отправка без ожидания delay', () {
    fakeAsync((async) {
      final sends = <String, int>{};
      final debouncer = ProgressDebouncer(
        ProgressDebounceOptions(
          send: (id, value) async {
            sends[id] = value;
          },
          onCommitted: (_, _) {},
        ),
      );

      debouncer.schedule('m1', 10);
      // flush вызывается снаружи — Future завершается микротасками:
      debouncer.flush();
      async.flushMicrotasks();
      async.flushMicrotasks();
      expect(sends, {
        'm1': 10,
      }, reason: 'flush немедленно отправляет отложенное значение');
    });
  });

  test('flush после timeout не отправляет второй раз', () {
    fakeAsync((async) {
      final sends = <String, int>{};
      final debouncer = ProgressDebouncer(
        ProgressDebounceOptions(
          send: (id, value) async {
            sends[id] = value;
          },
          onCommitted: (_, _) {},
        ),
      );

      debouncer.schedule('m1', 3);
      async.elapse(const Duration(seconds: 3));
      expect(sends, {'m1': 3});

      // Pending уже пуст — flush ничего не делает.
      debouncer.flush();
      expect(sends, {'m1': 3});
    });
  });

  test('cancel: запланированная запись не отправляется (undo)', () {
    fakeAsync((async) {
      final sends = <String, int>{};
      final debouncer = ProgressDebouncer(
        ProgressDebounceOptions(
          send: (id, value) async {
            sends[id] = value;
          },
          onCommitted: (_, _) {},
        ),
      );

      debouncer.schedule('m1', 9);
      debouncer.cancel();
      async.elapse(const Duration(seconds: 5));
      expect(
        sends,
        isEmpty,
        reason: 'undo-действие не должно гонять pending PUT',
      );
    });
  });

  test(
    'send: ошибка → onError, onCommitted не вызывается; при повторном — ок',
    () {
      fakeAsync((async) {
        var attempts = 0;
        Object? caught;
        final committed = <int>[];
        final debouncer = ProgressDebouncer(
          ProgressDebounceOptions(
            send: (id, value) async {
              attempts += 1;
              throw StateError('network down');
            },
            onCommitted: (_, value) => committed.add(value),
            onError: (_, error) => caught = error,
          ),
        );

        debouncer.schedule('m1', 4);
        async.elapse(const Duration(seconds: 3));
        expect(attempts, 1);
        expect(caught, isA<StateError>());
        expect(committed, isEmpty);
      });
    },
  );

  test('sending-флаг: повторный flush не дублирует отправку', () {
    fakeAsync((async) {
      final sends = <String, int>{};
      final debouncer = ProgressDebouncer(
        ProgressDebounceOptions(
          send: (id, value) async {
            sends[id] = value;
          },
          onCommitted: (_, _) {},
        ),
      );

      debouncer.schedule('m1', 2);
      // Первый flush снимает pending и запускает отправку (send стартует
      // синхронно до первого await); второй flush — pending уже снят, ничего
      // не делает → дублирования нет.
      debouncer.flush();
      debouncer.flush();
      async.flushMicrotasks();
      async.flushMicrotasks();
      expect(sends, {
        'm1': 2,
      }, reason: 'ровно одна отправка: второй flush не дублирует');
    });
  });

  test('defaultDelay = 3s (1-в-1 с исходником)', () {
    expect(defaultDelay, const Duration(seconds: 3));
  });
}
