import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/import-media/mangalib_auth.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';

class _AuthStubAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;
  _AuthStubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}

String _makeJwt(Map<String, dynamic> payload) {
  String encodePart(Object obj) =>
      base64Url.encode(utf8.encode(jsonEncode(obj))).replaceAll('=', '');
  return '${encodePart({'alg': 'HS256', 'typ': 'JWT'})}.${encodePart(payload)}.sig';
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('extractUserIdFromJwt & normalizePositiveUserId', () {
    test('extracts positive numeric sub, user_id, id and rejects 0', () {
      expect(extractUserIdFromJwt(_makeJwt({'sub': '123456'})), '123456');
      expect(extractUserIdFromJwt(_makeJwt({'sub': 654321})), '654321');
      expect(extractUserIdFromJwt(_makeJwt({'user_id': 9876})), '9876');
      expect(extractUserIdFromJwt(_makeJwt({'id': '42'})), '42');
      expect(extractUserIdFromJwt('Bearer ${_makeJwt({'sub': '777'})}'), '777');

      expect(extractUserIdFromJwt(_makeJwt({'sub': '0'})), isNull);
      expect(extractUserIdFromJwt(_makeJwt({'sub': 0})), isNull);
      expect(extractUserIdFromJwt(_makeJwt({'id': -5})), isNull);
      expect(extractUserIdFromJwt('eyJ0••••••••hbGc'), isNull);
      expect(extractUserIdFromJwt('invalid-token'), isNull);
      expect(extractUserIdFromJwt(null), isNull);

      expect(normalizePositiveUserId('0'), isNull);
      expect(normalizePositiveUserId(0), isNull);
      expect(normalizePositiveUserId(' 42 '), '42');
    });
  });

  group('MangalibAuthController', () {
    test(
      'never persists or exposes "0" and adopts server userId from status',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          userIdKey: '0',
        });

        final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5150'))
          ..httpClientAdapter = _AuthStubAdapter((options) {
            if (options.path == '/api/settings/sources/mangalib/key') {
              return ResponseBody.fromString(
                jsonEncode({
                  'success': true,
                  'hasKey': true,
                  'maskedKey': 'eyJ0••••••••abcd',
                  'userId': 543210,
                }),
                200,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            return ResponseBody.fromString('{}', 404);
          });

        final container = ProviderContainer(
          overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
        );
        addTearDown(container.dispose);

        await container
            .read(mangalibAuthProvider.notifier)
            .readMangalibStatus();
        final state = container.read(mangalibAuthProvider);

        expect(state.connected, isTrue);
        expect(state.userId, '543210');
        expect(state.maskedKey, 'eyJ0••••••••abcd');
      },
    );

    test(
      'adoptBrowserSession ignores userId <= 0 and clears stale "0"',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          userIdKey: '0',
        });

        final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5150'))
          ..httpClientAdapter = _AuthStubAdapter((options) {
            if (options.path == '/api/settings/sources/mangalib/key') {
              return ResponseBody.fromString(
                jsonEncode({
                  'success': true,
                  'hasKey': true,
                  'maskedKey': 'eyJ0••••••••xyz1',
                }),
                200,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            return ResponseBody.fromString('{}', 404);
          });

        final container = ProviderContainer(
          overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
        );
        addTearDown(container.dispose);

        await container
            .read(mangalibAuthProvider.notifier)
            .adoptBrowserSession(0);
        final state = container.read(mangalibAuthProvider);

        expect(state.connected, isTrue);
        expect(state.userId, isEmpty);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(userIdKey), isNull);
      },
    );

    test('saveMangalibToken extracts userId from JWT sub claim', () async {
      final jwt = _makeJwt({'sub': '314159'});
      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5150'))
        ..httpClientAdapter = _AuthStubAdapter((options) {
          if (options.path == '/api/settings/sources/mangalib/key') {
            return ResponseBody.fromString(
              jsonEncode({
                'success': true,
                'hasKey': true,
                'maskedKey': 'eyJ0••••••••1234',
              }),
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            );
          }
          return ResponseBody.fromString('{}', 404);
        });

      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(mangalibAuthProvider.notifier)
          .saveMangalibToken(jwt);
      expect(ok, isTrue);
      expect(container.read(mangalibAuthProvider).userId, '314159');
    });
  });
}
