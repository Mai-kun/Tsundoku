import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/settings/tabs/reading_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  Completer<ResponseBody>? pendingSave;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;

    if (path.contains('/api/settings/reading')) {
      if (options.method == 'PUT') {
        if (pendingSave case final pending?) return pending.future;
        return ResponseBody.fromString(
          options.data.toString(),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode({'bookPageMinutes': 2, 'mangaChapterMinutes': 5}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _buildSubject({_CapturingAdapter? adapter}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    child: MaterialApp(
      theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
      home: const Scaffold(body: ReadingTab()),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ReadingTab renders title, inputs and save button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject());
    await tester.pumpAndSettle();

    expect(find.text('Темп чтения'), findsOneWidget);
    expect(find.text('Скорость чтения книг'), findsOneWidget);
    expect(find.text('Скорость чтения манги'), findsOneWidget);
    expect(
      find.text('По умолчанию: 1.5 мин/стр. · Диапазон: 0.2–10.0'),
      findsOneWidget,
    );
    expect(
      find.text('По умолчанию: 6.0 мин/гл. · Диапазон: 0.5–30.0'),
      findsOneWidget,
    );
    expect(find.text('мин/стр.'), findsOneWidget);
    expect(find.text('мин/гл.'), findsOneWidget);
    expect(find.text('Сохранить'), findsOneWidget);

    for (final tf in tester.widgetList<TsundokuTextField>(
      find.byType(TsundokuTextField),
    )) {
      expect(tf.width, 120.0);
      expect(tf.textAlign, TextAlign.center);
    }
  });

  testWidgets('ReadingTab supports stepper buttons and preset picker', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject());
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    expect(tester.widget<TextField>(fields.first).controller?.text, '1.5');

    // Increment book speed via + button (1.5 -> 1.6)
    await tester.tap(find.byIcon(LucideIcons.plus).first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(fields.first).controller?.text, '1.6');

    // Decrement book speed via - button (1.6 -> 1.5)
    await tester.tap(find.byIcon(LucideIcons.minus).first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(fields.first).controller?.text, '1.5');

    // Open preset picker and pick 2.5 мин/стр.
    await tester.tap(find.byIcon(LucideIcons.chevronDown).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2.5 мин/стр.'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(fields.first).controller?.text, '2.5');
  });

  testWidgets(
    'ReadingTab validates invalid input and rejects out-of-range value',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      // Enter out of range value for book speed (e.g. 20.0)
      final fields = find.byType(TextField);
      await tester.enterText(fields.first, '25.0');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();

      // Verify PUT request was NOT made
      expect(
        adapter.requests.any(
          (r) => r.path.contains('/api/settings/reading') && r.method == 'PUT',
        ),
        isFalse,
      );
    },
  );

  testWidgets('ReadingTab saves valid values and sends PUT request', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.first, '2.5');
    await tester.enterText(fields.last, '8.0');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();

    // Verify PUT request was made
    final putReq = adapter.requests.firstWhere(
      (r) => r.path.contains('/api/settings/reading') && r.method == 'PUT',
    );
    expect(putReq, isNotNull);
  });

  testWidgets(
    'previews reading pace immediately and preserves the draft on rejection',
    (tester) async {
      final response = Completer<ResponseBody>();
      final adapter = _CapturingAdapter()..pendingSave = response;
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(ReadingTab)),
      );
      final book = find.byType(TextField).first;
      await tester.enterText(book, '2.5');
      await tester.pump();
      await tester.tap(find.text('Сохранить'));
      await tester.pump();
      expect(container.read(uiSettingsProvider).bookPageMinutes, 2.5);

      response.complete(
        ResponseBody.fromString(
          '{"message":"save failed"}',
          500,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(uiSettingsProvider).bookPageMinutes,
        defaultBookPageMinutes,
      );
      expect(tester.widget<TextField>(book).controller!.text, '2.5');
    },
  );
}
