import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/app/app.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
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

Future<ProviderContainer> _pumpShell(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5150'))
    ..httpClientAdapter = _ShellAdapter();
  await tester.pumpWidget(
    TsundokuApp(
      providerOverrides: [
        apiClientProvider.overrideWithValue(TsundokuApi(dio)),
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
