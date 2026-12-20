import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';

class _Loopback extends HttpOverrides {
  _Loopback([this.trust]);
  final SecurityContext? trust;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(trust ?? context)..findProxy = (_) => 'DIRECT';
}

class _MemoryProfiles implements ServerConnectionsStorage {
  _MemoryProfiles(this.data);
  ServerConnectionsData data;

  @override
  Future<List<String>> discoverLocalUrls() async => [];

  @override
  Future<ServerConnectionsData> load() async => data;

  @override
  Future<void> save(ServerConnectionsData data) async {
    this.data = data;
  }
}

const _old = 'synthetic-initial';
const _new = 'synthetic-replacement';

Future<(_MemoryProfiles, ServerConnectionsController)> _profiles(
  String url, {
  ServerPinger? pinger,
}) async {
  final storage = _MemoryProfiles(
    ServerConnectionsData(
      activeProfileId: 'original',
      profiles: [
        ServerProfile(id: 'original', name: 'First', url: url, apiToken: _old),
        const ServerProfile(
          id: 'other',
          name: 'Other',
          url: 'https://other.invalid',
        ),
      ],
    ),
  );
  final container = ProviderContainer.test(
    overrides: [
      serverConnectionsProvider.overrideWith(
        () => ServerConnectionsController(storage: storage, pinger: pinger),
      ),
    ],
  );
  final notifier = container.read(serverConnectionsProvider.notifier);
  await notifier.resolveStartup(cliUrl: url);
  return (storage, notifier);
}

String _url(HttpServer server) => 'http://127.0.0.1:${server.port}';

Future<HttpServer> _serve(
  void Function(HttpRequest) handler, {
  SecurityContext? tls,
}) async {
  final server = tls == null
      ? await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      : await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, tls);
  addTearDown(() => server.close(force: true));
  server.listen((request) {
    handler(request);
    unawaited(request.response.close());
  });
  return server;
}

// Only boolean outcomes leave the fixture, including on assertion failures.
(bool, bool) _received(HttpRequest request, String value) => (
  request.headers.value(HttpHeaders.authorizationHeader) == 'Bearer $value',
  request.headers.value('X-Api-Key') == value,
);

void _loopbackTest(String name, Future<void> Function() body) =>
    test(name, () => HttpOverrides.runWithHttpOverrides(body, _Loopback()));

void main() {
  _loopbackTest(
    'editing a port never forwards prefilled credentials',
    () async {
      final original = await _serve((_) {});
      final requests = <(bool, bool)>[];
      final other = await _serve((request) {
        requests.add(_received(request, _old));
        request.response.statusCode = HttpStatus.unauthorized;
      });
      final (storage, profiles) = await _profiles(_url(original));
      final before = storage.data;
      final result = await profiles.connectAndSaveProfile(
        url: _url(other),
        editingProfileId: 'original',
        apiToken: _old,
      );
      expect(requests, [(false, false)]);
      expect(result.isUnauthorized, isTrue);
      expect(storage.data, same(before));
    },
  );

  _loopbackTest('explicit replacement authorizes only the new port', () async {
    final original = await _serve((_) {});
    final requests = <(bool, bool)>[];
    final other = await _serve((request) {
      requests.add(_received(request, _new));
      request.response
        ..headers.contentType = ContentType.json
        ..write('[]');
    });
    final (storage, profiles) = await _profiles(_url(original));
    final result = await profiles.connectAndSaveProfile(
      url: _url(other),
      editingProfileId: 'original',
      apiToken: _new,
    );
    expect(requests, [(true, true)]);
    expect(result.isOnline, isTrue);
    expect(storage.data.profiles.first.apiToken == _new, isTrue);
  });

  _loopbackTest('an empty 200 cannot replace a working profile', () async {
    final original = await _serve((_) {});
    final other = await _serve((_) {});
    final (storage, profiles) = await _profiles(_url(original));
    final before = storage.data;
    final result = await profiles.connectAndSaveProfile(
      url: _url(other),
      editingProfileId: 'original',
      apiToken: _new,
    );
    expect(result.isOnline, isFalse);
    expect(storage.data, same(before));
  });

  _loopbackTest('authenticated validation does not follow redirects', () async {
    var forwarded = 0;
    final other = await _serve((_) => forwarded++);
    final requests = <(bool, bool)>[];
    final original = await _serve((request) {
      requests.add(_received(request, _old));
      request.response.statusCode = HttpStatus.found;
      request.response.headers.set(HttpHeaders.locationHeader, _url(other));
    });
    final (storage, profiles) = await _profiles(_url(original));
    final before = storage.data;
    final result = await profiles.connectAndSaveProfile(
      url: _url(original),
      editingProfileId: 'original',
      apiToken: _old,
    );
    expect(requests, [(true, true)]);
    expect(forwarded, 0);
    expect(result.isOnline, isFalse);
    expect(storage.data, same(before));
  });

  const cert = String.fromEnvironment('TSU_TEST_CERT');
  const key = String.fromEnvironment('TSU_TEST_KEY');
  if (cert.isNotEmpty && key.isNotEmpty) {
    test('HTTPS sees only the explicitly replaced credential', () async {
      final tls = SecurityContext()
        ..useCertificateChain(cert)
        ..usePrivateKey(key);
      final trust = SecurityContext()..setTrustedCertificates(cert);
      final requests = <(bool, bool, bool, bool)>[];
      final server = await _serve((request) {
        final old = _received(request, _old);
        final replacement = _received(request, _new);
        requests.add((old.$1, old.$2, replacement.$1, replacement.$2));
        if (!replacement.$1) {
          request.response.statusCode = HttpStatus.unauthorized;
        } else {
          request.response
            ..headers.contentType = ContentType.json
            ..write('[]');
        }
      }, tls: tls);
      await HttpOverrides.runWithHttpOverrides(() async {
        final (storage, profiles) = await _profiles(_url(server));
        final before = storage.data;
        final url = 'https://127.0.0.1:${server.port}';
        final first = await profiles.connectAndSaveProfile(
          url: url,
          editingProfileId: 'original',
          apiToken: _old,
        );
        expect(first.isUnauthorized, isTrue);
        expect(storage.data, same(before));
        final result = await profiles.connectAndSaveProfile(
          url: url,
          editingProfileId: 'original',
          apiToken: _new,
        );
        expect(result.isOnline, isTrue);
        expect(requests, [
          (false, false, false, false),
          (false, false, true, true),
        ]);
      }, _Loopback(trust));
    });
  }

  test('only equivalent normalized origins retain the saved value', () async {
    final received = <bool>[];
    final (_, profiles) = await _profiles(
      'https://localhost',
      pinger: (_, {apiToken}) async {
        received.add(apiToken == _old);
        return const ServerPingResult(ServerPingStatus.offline);
      },
    );
    for (final url in [
      'https://LOCALHOST:443/base/',
      'https://localhost:444',
      'https://other.invalid',
      'http://localhost:443',
    ]) {
      await profiles.connectAndSaveProfile(
        url: url,
        editingProfileId: 'original',
        apiToken: _old,
      );
    }
    expect(received, [true, false, false, false]);
  });

  test(
    'stale credentials and missing profiles cannot bypass validation',
    () async {
      final received = <bool>[];
      final (storage, profiles) = await _profiles(
        'https://first.invalid',
        pinger: (_, {apiToken}) async {
          received.add(apiToken == null);
          return const ServerPingResult(ServerPingStatus.unauthorized);
        },
      );
      final before = storage.data;
      final result = await profiles.connectAndSaveProfile(
        url: 'https://third.invalid',
        apiToken: _new,
        tokenUrl: 'https://second.invalid',
        editingProfileId: 'original',
        skipPing: true,
      );
      expect(result.isUnauthorized, isTrue);
      final missing = await profiles.connectAndSaveProfile(
        url: 'https://third.invalid',
        apiToken: _old,
        editingProfileId: 'deleted',
      );
      expect(missing.isOnline, isFalse);
      expect(received, [true]);
      expect(storage.data, same(before));
    },
  );

  test('leaving a pending switch discards a late successful probe', () async {
    final started = Completer<void>();
    final reply = Completer<ServerPingResult>();
    final (storage, profiles) = await _profiles(
      'https://first.invalid',
      pinger: (_, {apiToken}) {
        started.complete();
        return reply.future;
      },
    );
    final before = storage.data;
    var selecting = true;
    final pending = profiles.switchToProfile(
      'other',
      stillSelecting: () => selecting,
    );
    await started.future;
    selecting = false;
    reply.complete(const ServerPingResult(ServerPingStatus.online));
    expect(await pending, isNull);
    expect(storage.data, same(before));
  });

  test('switch during validation discards stale successful edit', () async {
    final started = Completer<void>();
    final reply = Completer<ServerPingResult>();
    final (storage, profiles) = await _profiles(
      'https://first.invalid',
      pinger: (url, {apiToken}) {
        if (url == 'https://other.invalid') {
          expect(apiToken == null, isTrue);
          return Future.value(const ServerPingResult(ServerPingStatus.online));
        }
        started.complete();
        return reply.future;
      },
    );
    final before = storage.data.profiles.first;
    final pending = profiles.connectAndSaveProfile(
      url: 'https://new.invalid',
      editingProfileId: 'original',
      apiToken: _new,
    );
    await started.future;
    final switched = profiles.switchToProfile('other');
    reply.complete(const ServerPingResult(ServerPingStatus.online));
    final result = await pending;
    await switched;
    expect(result.isOnline, isFalse);
    expect(storage.data.activeProfileId, 'other');
    expect(storage.data.profiles.first, same(before));
  });
}
