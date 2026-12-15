import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/entities/media/ui/media_poster.dart';
import 'package:tsundoku_flutter/entities/media/ui/placeholder404.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';

// Valid 1x1 transparent PNG.
final Uint8List _kOneByOnePng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _TestBaseUrl extends ApiBaseUrlController {
  @override
  String build() => 'http://127.0.0.1:5000';
}

class _NoopJobs extends JobsClientController {
  @override
  void connect() {}
}

class _RealHttpOverrides extends HttpOverrides {}

class _FakeHttpOverrides extends HttpOverrides {
  final int Function(Uri uri) statusCodeFor;
  final List<Uri> requestedUris = <Uri>[];

  _FakeHttpOverrides(this.statusCodeFor);

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _FakeHttpClient(this);
}

class _FakeHttpClient implements HttpClient {
  final _FakeHttpOverrides _owner;
  _FakeHttpClient(this._owner);

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    _owner.requestedUris.add(url);
    return _FakeHttpClientRequest(_owner.statusCodeFor(url));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  final int _statusCode;
  _FakeHttpClientRequest(this._statusCode);

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  Future<HttpClientResponse> close() async =>
      _FakeHttpClientResponse(_statusCode);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  final int _statusCode;
  _FakeHttpClientResponse(this._statusCode);

  @override
  int get statusCode => _statusCode;

  @override
  int get contentLength => _statusCode == 200 ? _kOneByOnePng.length : 0;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final Stream<List<int>> inner = _statusCode == 200
        ? Stream<List<int>>.value(_kOneByOnePng)
        : const Stream<List<int>>.empty();
    return inner.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('resolveTsundokuImageUrl', () {
    const baseUrl = 'http://127.0.0.1:5000';

    test('null or empty url returns empty string', () {
      expect(resolveTsundokuImageUrl(null, baseUrl), '');
      expect(resolveTsundokuImageUrl('', baseUrl), '');
      expect(resolveTsundokuImageUrl('   ', baseUrl), '');
    });

    test('placeholder URLs like default.jpg and missing_original return empty string', () {
      expect(
        resolveTsundokuImageUrl(
          'https://s4.anilist.co/file/anilistcdn/staff/large/default.jpg',
          baseUrl,
        ),
        '',
      );
      expect(
        resolveTsundokuImageUrl(
          'https://shikimori.one/assets/globals/missing_original.jpg',
          baseUrl,
        ),
        '',
      );
      expect(isPlaceholderImageUrl('https://example.com/no-image.png'), isTrue);
      expect(
        isPlaceholderImageUrl(
          'https://s4.anilist.co/file/anilistcdn/staff/large/n123.jpg',
        ),
        isFalse,
      );
    });

    test('relative /media-assets path is prefixed with baseUrl', () {
      final resolved = resolveTsundokuImageUrl(
        '/media-assets/item1/cover/thumb.webp',
        baseUrl,
      );
      expect(
        resolved,
        'http://127.0.0.1:5000/media-assets/item1/cover/thumb.webp',
      );
    });

    test('relative /api path is prefixed with baseUrl', () {
      final resolved = resolveTsundokuImageUrl(
        '/api/external/image-proxy?url=https%3A%2F%2Fexample.com%2Fpic.jpg',
        baseUrl,
      );
      expect(
        resolved,
        'http://127.0.0.1:5000/api/external/image-proxy?url=https%3A%2F%2Fexample.com%2Fpic.jpg',
      );
    });

    test(
      'external https URL is wrapped via image-proxy and prefixed with baseUrl',
      () {
        const rawUrl = 'https://cdn.myanimelist.net/images/anime/13/11467.jpg';
        final resolved = resolveTsundokuImageUrl(rawUrl, baseUrl);
        expect(
          resolved,
          'http://127.0.0.1:5000/api/external/image-proxy?url=https%3A%2F%2Fcdn.myanimelist.net%2Fimages%2Fanime%2F13%2F11467.jpg',
        );
      },
    );

    test(
      'external http URL is wrapped via image-proxy and prefixed with baseUrl',
      () {
        const rawUrl = 'http://image.tmdb.org/t/p/w500/poster.jpg';
        final resolved = resolveTsundokuImageUrl(rawUrl, baseUrl);
        expect(
          resolved,
          'http://127.0.0.1:5000/api/external/image-proxy?url=http%3A%2F%2Fimage.tmdb.org%2Ft%2Fp%2Fw500%2Fposter.jpg',
        );
      },
    );

    test('external URL with forceRefresh=true appends &forceRefresh=true', () {
      const rawUrl = 'https://cdn.example.com/image.png';
      final resolved = resolveTsundokuImageUrl(
        rawUrl,
        baseUrl,
        forceRefresh: true,
      );
      expect(
        resolved,
        'http://127.0.0.1:5000/api/external/image-proxy?url=https%3A%2F%2Fcdn.example.com%2Fimage.png&forceRefresh=true',
      );
    });

    test(
      'baseUrl with trailing slash is handled cleanly without double slashes',
      () {
        const slashBase = 'http://127.0.0.1:5000/';
        final resolved = resolveTsundokuImageUrl(
          '/media-assets/item1/original.webp',
          slashBase,
        );
        expect(
          resolved,
          'http://127.0.0.1:5000/media-assets/item1/original.webp',
        );
      },
    );

    test('already resolved baseUrl URL is not double-wrapped', () {
      const alreadyResolved =
          'http://127.0.0.1:5000/media-assets/item1/thumb.webp';
      expect(
        resolveTsundokuImageUrl(alreadyResolved, baseUrl),
        alreadyResolved,
      );

      const alreadyProxied =
          'http://127.0.0.1:5000/api/external/image-proxy?url=https%3A%2F%2Fexample.com';
      expect(resolveTsundokuImageUrl(alreadyProxied, baseUrl), alreadyProxied);
    });

    test('a different host with a matching prefix goes through the proxy', () {
      const base = 'https://library.example.test';
      const foreign = 'https://library.example.test.example.org/cover.png';
      final resolved = Uri.parse(resolveTsundokuImageUrl(foreign, base));
      expect(resolved.host, 'library.example.test');
      expect(resolved.path, '/api/external/image-proxy');
      expect(resolved.queryParameters['url'], foreign);
    });
  });

  group('TsundokuImage Widget', () {
    testWidgets('eviction matches DPR, reload suffix and active credentials', (
      tester,
    ) async {
      const base = 'https://covers.invalid';
      const src = '/media-assets/m1/cover/thumb.webp?rev=9';
      final cache = PaintingBinding.instance.imageCache;
      final bitmap = (await tester.runAsync(() => createTestImage()))!;
      addTearDown(bitmap.dispose);
      Future<Object> seed(String token, String suffix) async {
        final provider = ResizeImage(
          AuthenticatedCoverImage(
            '$base$src$suffix',
            TsundokuApi.authHeadersForToken(token),
          ),
          width: 147,
        );
        final key = await provider.obtainKey(ImageConfiguration.empty);
        cache.putIfAbsent(
          key,
          () => OneFrameImageStreamCompleter(
            Future.value(ImageInfo(image: bitmap.clone())),
          ),
        );
        return key;
      }

      final initial = await seed('a', '');
      final reload = await seed('a', '&v=1');
      final other = await seed('b', '&v=1');
      final container = ProviderContainer.test(
        overrides: [
          apiBaseUrlProvider.overrideWith(() => ApiBaseUrlController(base)),
          apiTokenProvider.overrideWith(() => ApiTokenController('a')),
        ],
      );
      late WidgetRef current;
      Future<void> pump(int trigger) => tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 2),
            child: Consumer(
              builder: (_, ref, _) {
                current = ref;
                return TsundokuImage(
                  src: src,
                  width: 73.5,
                  reloadTrigger: trigger,
                );
              },
            ),
          ),
        ),
      );
      await pump(0);
      expect(cache.statusForKey(initial).live, isTrue);
      await pump(1);
      expect(cache.containsKey(initial), isFalse);
      expect(cache.statusForKey(reload).live, isTrue);
      evictTsundokuImages(current, [src]);
      expect(cache.containsKey(reload), isFalse);
      expect(cache.containsKey(other), isTrue);
    });

    test(
      'authenticated covers reject redirects at the selected origin',
      () => HttpOverrides.runWithHttpOverrides(() async {
        final selected = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final foreign = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => selected.close(force: true));
        addTearDown(() => foreign.close(force: true));
        final received = <String?>[];
        var foreignRequests = 0;
        final redirectTo = 'http://127.0.0.1:${foreign.port}/cover.png';
        selected.listen((request) async {
          received.add(request.headers.value(HttpHeaders.authorizationHeader));
          request.response
            ..statusCode = HttpStatus.found
            ..headers.set(HttpHeaders.locationHeader, redirectTo);
          await request.response.close();
        });
        foreign.listen((request) async {
          foreignRequests++;
          await request.response.close();
        });
        final url = 'http://127.0.0.1:${selected.port}/cover.png';
        final original = AuthenticatedCoverImage(url, {
          'Authorization': 'Bearer fixture-one',
        });
        final replacement = AuthenticatedCoverImage(url, {
          'Authorization': 'Bearer fixture-two',
        });
        expect(
          original,
          isNot(replacement),
          reason: 'Switched profiles must not share a decoded cache key.',
        );
        for (final image in [original, replacement]) {
          final stream = image.resolve(ImageConfiguration.empty);
          final failure = Completer<Object>();
          final listener = ImageStreamListener(
            (_, _) => failure.completeError(
              StateError('Unexpected successful decode'),
            ),
            onError: (error, _) => failure.complete(error),
          );
          stream.addListener(listener);
          try {
            expect(
              await failure.future,
              isA<NetworkImageLoadException>().having(
                (error) => error.statusCode,
                'status',
                HttpStatus.found,
              ),
            );
          } finally {
            stream.removeListener(listener);
          }
        }
        expect(received, ['Bearer fixture-one', 'Bearer fixture-two']);
        expect(foreignRequests, 0);
      }, _RealHttpOverrides()),
    );

    testWidgets('a blurred image clips the filter without a persistent icon', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiBaseUrlProvider.overrideWith(_TestBaseUrl.new)],
          child: const MaterialApp(
            home: TsundokuImage(src: '/covers/blur-test.webp', blurred: true),
          ),
        ),
      );

      final filter = find.byType(ImageFiltered);
      expect(filter, findsOneWidget);
      expect(
        find.ancestor(of: filter, matching: find.byType(ClipRRect)),
        findsOneWidget,
      );
      expect(find.byIcon(LucideIcons.eyeOff), findsNothing);
    });

    testWidgets('renders placeholder when src is null or empty', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [apiBaseUrlProvider.overrideWith(_TestBaseUrl.new)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: TsundokuImage(
              src: null,
              placeholder: KeyedSubtree(
                key: Key('custom-placeholder'),
                child: SizedBox(),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('custom-placeholder')), findsOneWidget);
    });

    testWidgets(
      'renders errorBuilder when empty URL and errorBuilder provided',
      (tester) async {
        final container = ProviderContainer(
          overrides: [apiBaseUrlProvider.overrideWith(_TestBaseUrl.new)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: TsundokuImage(
                src: '',
                errorBuilder: (_, _, _) => const Text('Failed to load'),
              ),
            ),
          ),
        );

        expect(find.text('Failed to load'), findsOneWidget);
      },
    );

    testWidgets('applies explicit cacheWidth unless fullSize is true', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [apiBaseUrlProvider.overrideWith(_TestBaseUrl.new)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Column(
              children: [
                TsundokuImage(
                  src: '/media-assets/item1/cover.webp',
                  cacheWidth: 480,
                ),
                TsundokuImage(
                  src: '/media-assets/item2/cover.webp',
                  cacheWidth: 480,
                  fullSize: true,
                ),
              ],
            ),
          ),
        ),
      );

      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      expect(images, hasLength(2));
      expect(images[0].image, isA<ResizeImage>());
      expect((images[0].image as ResizeImage).width, 480);
      expect(images[1].image, isA<NetworkImage>());
    });

    testWidgets(
      'retries transient 404 on /media-assets/... up to 3 times (1s -> 2s -> 3.5s) with ?retry=attempt and recovers',
      (tester) async {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();

        final overrides = _FakeHttpOverrides((uri) {
          // First 2 requests (initial + retry=1) return 404; retry=2 returns 200 PNG.
          return uri.queryParameters['retry'] == '2' ? 200 : 404;
        });
        debugNetworkImageHttpClientProvider = () => _FakeHttpClient(overrides);
        addTearDown(() => debugNetworkImageHttpClientProvider = null);

        final container = ProviderContainer(
          overrides: [
            apiBaseUrlProvider.overrideWith(_TestBaseUrl.new),
            jobsClientProvider.overrideWith(_NoopJobs.new),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: SizedBox(
                width: 200,
                height: 300,
                child: MediaPoster(
                  src: '/media-assets/anilist-1/cover/thumb.webp',
                  alt: 'AniList Title',
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(overrides.requestedUris.length, 1);
        expect(overrides.requestedUris.last.queryParameters['retry'], isNull);
        expect(find.byType(Placeholder404), findsOneWidget);

        // 1.0s -> retry=1 (still 404)
        await tester.pump(const Duration(milliseconds: 1000));
        await tester.pump();
        expect(overrides.requestedUris.length, 2);
        expect(overrides.requestedUris.last.queryParameters['retry'], '1');

        // 2.0s -> retry=2 (200 OK!)
        await tester.pump(const Duration(milliseconds: 2000));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
        await tester.pump();
        expect(overrides.requestedUris.length, 3);
        expect(overrides.requestedUris.last.queryParameters['retry'], '2');
        expect(find.byType(Placeholder404), findsNothing);
      },
    );

    testWidgets(
      'resets _imgError, evicts cache and reloads when jobsClient.settledVersion increments after exhausted retries',
      (tester) async {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();

        var allowSuccess = false;
        final overrides = _FakeHttpOverrides((_) => allowSuccess ? 200 : 404);
        debugNetworkImageHttpClientProvider = () => _FakeHttpClient(overrides);
        addTearDown(() => debugNetworkImageHttpClientProvider = null);

        final container = ProviderContainer(
          overrides: [
            apiBaseUrlProvider.overrideWith(_TestBaseUrl.new),
            jobsClientProvider.overrideWith(_NoopJobs.new),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: SizedBox(
                width: 200,
                height: 300,
                child: MediaPoster(
                  src: '/media-assets/anilist-2/cover/thumb.webp',
                  alt: 'AniList Title 2',
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1000));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 2000));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 3500));
        await tester.pump();
        await tester.pump();

        // Initial + 3 retries = 4 requests, all 404 -> exhausted.
        expect(overrides.requestedUris.length, 4);
        expect(find.byType(Placeholder404), findsOneWidget);

        // Background enrichment finishes on disk and settledVersion increments.
        allowSuccess = true;
        container
            .read(jobsClientProvider.notifier)
            .applyJson(
              jsonEncode({
                'jobId': 'j-cover',
                'mediaId': 'anilist-2',
                'title': 'Enrich',
                'progressPercent': 100,
                'currentStep': 'Done',
                'status': 'Completed',
                'startedAt': '2026-01-01T00:00:00Z',
              }),
            );
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
        await tester.pump();

        expect(overrides.requestedUris.length, 5);
        expect(find.byType(Placeholder404), findsNothing);
        // Clean up eviction timer inside JobsClientController.
        container.read(jobsClientProvider.notifier).disconnect();
      },
    );

    testWidgets(
      'TsundokuImage enables gaplessPlayback and configureTsundokuImageCache raises cache budget',
      (tester) async {
        final cache = PaintingBinding.instance.imageCache;
        final prevBytes = cache.maximumSizeBytes;
        final prevSize = cache.maximumSize;
        addTearDown(() {
          cache.maximumSizeBytes = prevBytes;
          cache.maximumSize = prevSize;
        });

        cache.maximumSizeBytes = 10 << 20;
        cache.maximumSize = 100;
        configureTsundokuImageCache();
        expect(cache.maximumSizeBytes, greaterThanOrEqualTo(320 << 20));
        expect(cache.maximumSize, greaterThanOrEqualTo(1000));

        final overrides = _FakeHttpOverrides((_) => 200);
        debugNetworkImageHttpClientProvider = () => _FakeHttpClient(overrides);
        addTearDown(() => debugNetworkImageHttpClientProvider = null);

        final container = ProviderContainer(
          overrides: [
            apiBaseUrlProvider.overrideWith(_TestBaseUrl.new),
            jobsClientProvider.overrideWith(_NoopJobs.new),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: TsundokuImage(
                src: '/media-assets/m-gapless/cover/thumb.webp',
                cacheWidth: 360,
              ),
            ),
          ),
        );

        final img = tester.widget<Image>(find.byType(Image));
        expect(img.gaplessPlayback, isTrue);
      },
    );
  });
}
