import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tsundoku_flutter/features/settings/first_run_storage_modal.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/features/settings/settings_layout.dart';

class _FakeStorageAdapter implements HttpClientAdapter {
  Map<String, dynamic>? lastPostBody;
  bool reject = false;
  bool loadFailed = false;
  String? activeCustom;
  bool restart = false;
  bool switched = false;
  int posts = 0;
  bool wentDown = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path.contains('/api/settings/storage') &&
        options.method == 'GET') {
      if (loadFailed) return ResponseBody.fromString('', 503);
      if (restart && posts > 0 && !wentDown) {
        wentDown = true;
        return ResponseBody.fromString('', 503);
      }
      return ResponseBody.fromString(
        jsonEncode({
          'mode': lastPostBody?['mode'] ?? 'default',
          'dataDirectory':
              activeCustom ??
              (switched ? '/app/data' : '/home/user/.local/share/Tsundoku'),
          'defaultDirectory': '/home/user/.local/share/Tsundoku',
          'portableDirectory': '/app/data',
          'customPath': activeCustom,
          'isFirstRunSetupRequired': posts == 0,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }

    if (options.path.contains('/api/settings/storage') &&
        options.method == 'POST') {
      posts++;
      lastPostBody = options.data is Map<String, dynamic>
          ? options.data as Map<String, dynamic>
          : <String, dynamic>{};
      return ResponseBody.fromString(
        jsonEncode(
          reject
              ? {'detail': 'Folder is not writable'}
              : {'restartScheduled': restart},
        ),
        reject ? 400 : 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }

    return ResponseBody.fromString(
      jsonEncode({}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _buildSubject({
  bool isOpen = true,
  VoidCallback? onSaved,
  _FakeStorageAdapter? adapter,
}) {
  final dio = Dio();
  dio.httpClientAdapter = adapter ?? _FakeStorageAdapter();
  final api = TsundokuApi(dio);

  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(api)],
    child: MaterialApp(
      home: Scaffold(
        body: FirstRunStorageModal(isOpen: isOpen, onSaved: onSaved),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('hides when isOpen is false', (tester) async {
    await tester.pumpWidget(_buildSubject(isOpen: false));
    await tester.pumpAndSettle();

    expect(find.text('Где хранить ваши данные?'), findsNothing);
  });

  testWidgets('loads storage settings and displays 3 options', (tester) async {
    await tester.pumpWidget(_buildSubject(isOpen: true));
    await tester.pumpAndSettle();

    expect(find.textContaining('Где хранить ваши данные?'), findsOneWidget);
    expect(find.textContaining('По умолчанию'), findsOneWidget);
    expect(find.textContaining('Рядом с программой'), findsOneWidget);
    expect(find.textContaining('Свой путь'), findsOneWidget);
    expect(find.text('/home/user/.local/share/Tsundoku'), findsOneWidget);
    expect(find.text('/app/data'), findsOneWidget);
  });

  testWidgets('selecting custom shows path input and validates emptiness', (
    tester,
  ) async {
    await tester.pumpWidget(_buildSubject(isOpen: true));
    await tester.pumpAndSettle();

    final customOption = find.textContaining('Свой путь');
    await tester.tap(customOption);
    await tester.pumpAndSettle();

    final textField = find.byType(TextField);
    expect(textField, findsOneWidget);

    final startButton = tester.widget<ElevatedButton>(
      find.byType(ElevatedButton),
    );
    expect(startButton.onPressed, isNull);

    await tester.enterText(textField, '/custom/path');
    await tester.pumpAndSettle();

    final enabledButton = tester.widget<ElevatedButton>(
      find.byType(ElevatedButton),
    );
    expect(enabledButton.onPressed, isNotNull);
  });

  testWidgets('selecting portable and saving posts correct payload', (
    tester,
  ) async {
    final adapter = _FakeStorageAdapter();
    bool savedCalled = false;

    await tester.pumpWidget(
      _buildSubject(
        isOpen: true,
        adapter: adapter,
        onSaved: () => savedCalled = true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Рядом с программой'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(adapter.lastPostBody, isNotNull);
    expect(adapter.lastPostBody!['mode'], 'portable');
    expect(adapter.lastPostBody!['customPath'], '');
    expect(adapter.lastPostBody!['migrateExistingData'], false);
    expect(savedCalled, isTrue);
  });

  testWidgets('never shows restart spinner on open before Save is pressed', (
    tester,
  ) async {
    await tester.pumpWidget(_buildSubject(isOpen: true));
    await tester.pump();
    expect(find.text('Перезапуск сервера...'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('Перезапуск сервера...'), findsNothing);
    expect(find.textContaining('По умолчанию'), findsOneWidget);
    expect(find.textContaining('Рядом с программой'), findsOneWidget);
    expect(find.textContaining('Свой путь'), findsOneWidget);
  });

  testWidgets('F18b failed initial read cannot submit guessed defaults', (
    tester,
  ) async {
    final adapter = _FakeStorageAdapter()..loadFailed = true;
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    expect(find.text('Начать'), findsNothing);
    adapter.loadFailed = false;
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(find.text('Начать'), findsOneWidget);
    expect(adapter.posts, 0);
  });

  testWidgets('F18b custom target must match the submitted folder', (
    tester,
  ) async {
    final adapter = _FakeStorageAdapter()
      ..restart = true
      ..activeCustom = '/previous';
    var saves = 0;
    await tester.pumpWidget(
      _buildSubject(adapter: adapter, onSaved: () => saves++),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Свой путь'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '/chosen');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();
    expect(saves, 0);
    adapter.loadFailed = true;
    await tester.tap(find.text('Проверить снова'));
    await tester.pumpAndSettle();
    expect(saves, 0);
    await tester.tap(find.text('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('/chosen'), findsOneWidget);
    expect(adapter.posts, 1);
  });

  testWidgets('F18b rejected folder is explained and can be corrected', (
    tester,
  ) async {
    final adapter = _FakeStorageAdapter()..reject = true;
    var saves = 0;
    await tester.pumpWidget(
      _buildSubject(adapter: adapter, onSaved: () => saves++),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Свой путь'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '/unwritable');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();
    expect(saves, 0);
    expect(find.text('/unwritable'), findsOneWidget);
    expect(find.textContaining('Folder is not writable'), findsOneWidget);
  });

  testWidgets('F18b rechecks actual root without resubmitting a slow restart', (
    tester,
  ) async {
    final adapter = _FakeStorageAdapter()..restart = true;
    var saves = 0;
    await tester.pumpWidget(
      _buildSubject(adapter: adapter, onSaved: () => saves++),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Рядом с программой'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();
    expect(adapter.wentDown, isTrue);
    expect(saves, 0);
    expect(find.text('Проверить снова'), findsOneWidget);
    adapter.switched = true;
    await tester.tap(find.text('Проверить снова'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(adapter.posts, 1);
  });

  testWidgets('storage choices wrap and stay reachable at large text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final adapter = _FakeStorageAdapter();
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    final choices = find.byType(SettingsChoice);
    expect(choices, findsNWidgets(3));
    final portable = choices.at(1);
    await tester.ensureVisible(portable);
    await tester.pumpAndSettle();
    expect(tester.getSize(portable).height, greaterThanOrEqualTo(48));
    await tester.tap(portable);
    await tester.pumpAndSettle();
    expect(tester.widget<SettingsChoice>(portable).selected, isTrue);
    expect(adapter.posts, 0);
    expect(tester.takeException(), isNull);
  });
}
