import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/app/app.dart';
import 'package:tsundoku_flutter/features/settings/first_run_storage_modal.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/views/home_view.dart';

class _NoopJobs extends JobsClientController {
  @override
  void connect() {}
}

class _ShellAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = switch (options.path) {
      '/api/settings/storage' => {
        'mode': 'default',
        'defaultDirectory': '/default',
        'portableDirectory': '/portable',
        'isFirstRunSetupRequired': false,
      },
      _ => <dynamic>[],
    };
    return ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _storage = StorageSettings(
  mode: StorageMode.defaultMode,
  defaultDirectory: r'D:\Users\Example\AppData\Tsundoku',
  portableDirectory: r'E:\Library\Portable',
  customPath: null,
  isFirstRunSetupRequired: true,
);

class _StorageApi extends TsundokuApi {
  _StorageApi(super.dio);

  int reads = 0;
  bool setupRequired = true;
  final first = Completer<StorageSettings>();

  @override
  Future<StorageSettings> getStorageSettings() async {
    if (++reads == 1) return first.future;
    if (!setupRequired) return super.getStorageSettings();
    return _storage;
  }
}

Future<ProviderContainer> _pumpShell(
  WidgetTester tester, {
  bool checkStorage = false,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5150'))
    ..httpClientAdapter = _ShellAdapter();
  await tester.pumpWidget(
    TsundokuApp(
      providerOverrides: [
        apiClientProvider.overrideWithValue(
          checkStorage ? _StorageApi(dio) : TsundokuApi(dio),
        ),
        firstRunStorageEnabledProvider.overrideWithValue(checkStorage),
        jobsClientProvider.overrideWith(_NoopJobs.new),
      ],
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(HomeView)),
    listen: false,
  );
}

void main() {
  testWidgets('F18c startup retries once and reuses the reported paths', (
    tester,
  ) async {
    final container = await _pumpShell(tester, checkStorage: true);
    final api = container.read(apiClientProvider) as _StorageApi;
    api.first.completeError(StateError('simulated outage'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsOneWidget);
    expect(find.byType(FirstRunStorageModal), findsNothing);
    expect(api.reads, 1);
    await tester.tap(find.byKey(const ValueKey('retry-storage-check')));
    await tester.pumpAndSettle();
    expect(find.text(_storage.defaultDirectory), findsOneWidget);
    expect(find.text(_storage.portableDirectory), findsOneWidget);
    expect(api.reads, 2);
  });

  testWidgets('F18c ignores paths returned by a previous session', (
    tester,
  ) async {
    final container = await _pumpShell(tester, checkStorage: true);
    final api = container.read(apiClientProvider) as _StorageApi;
    api.setupRequired = false;
    container.read(serverSessionProvider.notifier).activate((
      profileId: 'other',
      url: 'http://127.0.0.1:5101',
      token: null,
    ));
    await tester.pumpAndSettle();
    api.first.complete(_storage);
    await tester.pumpAndSettle();
    expect(api.reads, 2);
    expect(find.byType(FirstRunStorageModal), findsNothing);
    expect(find.text(_storage.defaultDirectory), findsNothing);
  });

  testWidgets('F17c date picker uses the selected language and date order', (
    tester,
  ) async {
    final container = await _pumpShell(tester);
    final language = container.read(i18n.i18nProvider.notifier);
    final date = DateTime(2026, 4, 13);
    for (final (locale, input) in [
      (i18n.Locale.ru, '13.04.2026'),
      (i18n.Locale.en, '04/13/2026'),
    ]) {
      language.showLocale(locale);
      await tester.pumpAndSettle();
      final result = showDatePicker(
        context: tester.element(find.byType(HomeView)),
        initialDate: date,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(DatePickerDialog));
      expect(Localizations.localeOf(context).languageCode, locale.wire);
      final labels = MaterialLocalizations.of(context);
      expect(find.text(labels.cancelButtonLabel), findsOneWidget);
      expect(labels.parseCompactDate(input), date);
      await tester.tap(find.text(labels.cancelButtonLabel));
      await tester.pumpAndSettle();
      expect(await result, isNull);
    }
    language.showLocale(i18n.Locale.ru);
    await tester.pumpAndSettle();
  });
}
