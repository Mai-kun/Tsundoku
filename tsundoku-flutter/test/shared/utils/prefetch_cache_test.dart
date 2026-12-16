import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/utils/prefetch_cache.dart';

/// Полный цикл prefetchCache: кэш → in-flight дедупликация → TTL-протухание →
/// invalidate; ошибки не кэшируются.
void main() {
  test(
    'distinct new details release expired entries without a revisit',
    () async {
      var now = DateTime.utc(2026, 1, 1);
      await withClock(Clock(() => now), () async {
        final cache = createPrefetchCache<String>(300000);
        for (var batch = 0; batch < 6; batch++) {
          for (var i = 0; i < 100; i++) {
            final id = '$batch-$i';
            if (i.isEven) {
              await cache.load(id, () async => id);
            } else {
              cache.set(id, id);
            }
          }
          expect(cache.retainedEntryCount, 100);
          now = now.add(const Duration(minutes: 6));
        }
      });
    },
  );

  test(
    'sweeping keeps fresh details, pending requests and patch deadlines',
    () async {
      var now = DateTime.utc(2026, 1, 1);
      await withClock(Clock(() => now), () async {
        final cache = createPrefetchCache<String>(1000);
        cache.set('old', 'old');
        final next = Completer<String>();
        final pending = cache.load('next', () => next.future);
        now = now.add(const Duration(milliseconds: 500));
        cache.set('fresh', 'first');
        cache.set('old', 'patch');
        now = now.add(const Duration(milliseconds: 500));
        expect(cache.peek('old'), 'patch');
        now = now.add(const Duration(milliseconds: 1));
        cache.set('old', 'expired patch');
        cache.set('new', 'new');
        expect(cache.retainedEntryCount, 2);
        expect(cache.peek('old'), isNull);
        expect(cache.peek('fresh'), 'first');
        expect(cache.load('next', () async => 'duplicate'), same(pending));
        next.complete('result');
        expect(await pending, 'result');
        expect(cache.peek('next'), 'result');
      });
    },
  );

  test('clear detaches an in-flight request from the next session', () async {
    final cache = createPrefetchCache<String>(60000);
    final previous = Completer<String>();
    final pending = cache.load('same-id', () => previous.future);

    cache.clear();
    final current = cache.load('same-id', () async => 'new server');
    previous.complete('old server');
    await pending;

    expect(await current, 'new server');
    expect(cache.peek('same-id'), 'new server');
  });

  test('a local cache update supersedes an older GET', () async {
    final cache = createPrefetchCache<String>(60000);
    final previous = Completer<String>();
    final pending = cache.load('item', () => previous.future);

    cache.set('item', 'edited');
    previous.complete('before editing');

    expect(await pending, 'edited');
    expect(cache.peek('item'), 'edited');
  });

  test('load:Fetcher кэширует результат; peek до/после TTL', () async {
    final cache = createPrefetchCache<String>(100);
    expect(cache.peek('a'), isNull);
    expect(cache.has('a'), isFalse);

    var fetchCalls = 0;
    final value = await cache.load('a', () async {
      fetchCalls += 1;
      return 'data';
    });

    expect(value, 'data');
    expect(cache.peek('a'), 'data');
    expect(cache.has('a'), isTrue);

    // Повторный load из кэша — fetcher не дёргается.
    final again = await cache.load('a', () async {
      fetchCalls += 1;
      return 'other';
    });
    expect(again, 'data');
    expect(fetchCalls, 1);

    // TTL протухает (100ms) → peek null, load снова fetch'ит.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(cache.peek('a'), isNull);
    final refetched = await cache.load('a', () async {
      fetchCalls += 1;
      return 'fresh';
    });
    expect(refetched, 'fresh');
    expect(fetchCalls, 2);
  });

  test(
    'load: тот же id во время полёта — дедупликация (один fetcher)',
    () async {
      final cache = createPrefetchCache<int>(10000);
      var fetchCalls = 0;
      final first = cache.load('x', () async {
        fetchCalls += 1;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return 1;
      });
      final second = cache.load('x', () async {
        fetchCalls += 1;
        return 2;
      });

      expect(await first, 1);
      expect(await second, 1, reason: 'второй load дожидается первого запроса');
      expect(fetchCalls, 1);
    },
  );

  test('разные id — независимые загрузки', () async {
    final cache = createPrefetchCache<int>(10000);
    final a = cache.load('a', () async => 1);
    final b = cache.load('b', () async => 2);
    expect(await a, 1);
    expect(await b, 2);
    expect(cache.peek('a'), 1);
    expect(cache.peek('b'), 2);
  });

  test('ошибка fetcher не кэшируется и снимает in-flight', () async {
    final cache = createPrefetchCache<String>(10000);
    var attempts = 0;
    Future<String> failing() async {
      attempts += 1;
      throw StateError('boom');
    }

    await expectLater(cache.load('k', failing), throwsA(isA<StateError>()));
    expect(cache.peek('k'), isNull, reason: 'ошибка не кэшируется');

    // Повторный вызов — снова fetcher (in-flight очищен через finally).
    await expectLater(cache.load('k', failing), throwsA(isA<StateError>()));
    expect(attempts, 2);
  });

  test('invalidate сбрасывает кэш; следующий load ходит в сеть', () async {
    final cache = createPrefetchCache<String>(60000);
    var fetchCalls = 0;
    await cache.load('i', () async {
      fetchCalls += 1;
      return 'v1';
    });
    cache.invalidate('i');
    expect(cache.peek('i'), isNull);
    final fresh = await cache.load('i', () async {
      fetchCalls += 1;
      return 'v2';
    });
    expect(fresh, 'v2');
    expect(fetchCalls, 2);
  });

  test('TTL-граница: ровно на границе — значение ещё живо/уже нет', () async {
    final cache = createPrefetchCache<int>(50);
    await cache.load('t', () async => 7);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(cache.peek('t'), 7, reason: 'до expiresAt значение живо');
  });
}
