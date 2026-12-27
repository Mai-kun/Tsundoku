import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/lists/create_list_modal.dart';
import 'package:tsundoku_flutter/features/lists/smart_list_builder.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';

class _CapturingAdapter implements HttpClientAdapter {
  RequestOptions? lastRequest;
  Object? lastBody;
  final previews = <RequestOptions>[];
  Future<ResponseBody> Function()? previewResponse;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    lastBody = options.data;

    final path = options.uri.path;
    if (options.method == 'POST' && path == '/api/lists/preview') {
      previews.add(options);
      if (previewResponse != null) return previewResponse!();
      final rules = options.data as Map<String, dynamic>;
      return _response(rules['categories'] == null ? 501 : 0);
    }
    if (options.method == 'POST' && path.contains('/api/lists')) {
      return ResponseBody.fromString(
        jsonEncode({'id': 'new-list-id'}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (options.method == 'PUT' && path.contains('/api/lists/l1')) {
      return ResponseBody.fromString(
        jsonEncode(<String, dynamic>{}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    return ResponseBody.fromString(
      jsonEncode(<String, dynamic>{}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _response(int count) => ResponseBody.fromString(
  jsonEncode({'itemsCount': count, 'previewCovers': []}),
  200,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

CustomListSummary _smart(String json) => CustomListSummary.fromJson({
  'id': 'l1',
  'name': 'Smart',
  'itemsCount': 3,
  'updatedAt': '2024-01-01T00:00:00Z',
  'isSmart': true,
  'smartQueryJson': json,
});

Future<void> _waitForPreview(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

Widget _buildSubject({
  required bool isOpen,
  CustomListSummary? list,
  VoidCallback? onClose,
  VoidCallback? onSaved,
  _CapturingAdapter? adapter,
}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    child: MaterialApp(
      theme: buildTsundokuTheme(),
      home: Scaffold(
        body: CreateListModal(
          isOpen: isOpen,
          list: list,
          onClose: onClose ?? () {},
          onSaved: onSaved ?? () {},
        ),
      ),
    ),
  );
}

void main() {
  test('saved list colors stay independent from the display fallback', () {
    expect(customListColor('#473bb8'), const Color(0xff473bb8));
    expect(customListColor(null), const Color(0xff087f88));
    expect(customListColor('invalid'), customListColor(null));
    expect(customListForeground(customListColor('ffffff')), Colors.black);
    expect(customListForeground(customListColor('#000000')), Colors.white);
  });
  testWidgets('hides when isOpen is false', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_buildSubject(isOpen: false));
    await tester.pumpAndSettle();

    expect(find.text('Создать список'), findsNothing);
  });

  testWidgets('renders create form and saves new list', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final adapter = _CapturingAdapter();
    var saved = false;
    var closed = false;

    await tester.pumpWidget(
      _buildSubject(
        isOpen: true,
        onSaved: () => saved = true,
        onClose: () => closed = true,
        adapter: adapter,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Создать список'), findsWidgets);
    expect(find.text('Обычный список'), findsOneWidget);
    expect(find.text('Умный список'), findsOneWidget);
    expect(find.text('Напр. Любимая фантастика'), findsOneWidget);
    expect(find.text('О чём эта подборка...'), findsOneWidget);

    final saveButtonFinder = find.widgetWithText(
      FilledButton,
      'Создать список',
    );
    expect(saveButtonFinder, findsOneWidget);

    // Enter name & description
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), 'Мой список');
    await tester.enterText(textFields.at(1), 'Описание списка');
    await tester.pumpAndSettle();

    // Select color (click second color)
    final swatch = find.byKey(const ValueKey('#4a72b8'));
    await tester.ensureVisible(swatch);
    await tester.tap(swatch);
    await tester.pumpAndSettle();

    // Select heart icon
    await tester.ensureVisible(find.byIcon(LucideIcons.heart));
    await tester.tap(find.byIcon(LucideIcons.heart));
    await tester.pumpAndSettle();

    // Click Save
    await tester.tap(saveButtonFinder);
    await tester.pumpAndSettle();

    expect(adapter.lastRequest?.method, 'POST');
    expect(adapter.lastRequest?.path, contains('/api/lists'));
    expect(adapter.lastBody, {
      'name': 'Мой список',
      'description': 'Описание списка',
      'icon': 'heart',
      'color': '#4a72b8',
      'smartQueryJson': null,
    });
    expect(saved, isTrue);
    expect(closed, isTrue);
  });

  testWidgets('renders edit mode with existing values and updates list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final adapter = _CapturingAdapter();
    var saved = false;
    var closed = false;

    final existingList = CustomListSummary.fromJson(<String, dynamic>{
      'id': 'l1',
      'name': 'Существующий',
      'description': 'Существующее описание',
      'color': '#3f8f6b',
      'icon': 'star',
      'itemsCount': 5,
      'updatedAt': '2024-01-01T00:00:00Z',
      'isSmart': false,
    });

    await tester.pumpWidget(
      _buildSubject(
        isOpen: true,
        list: existingList,
        onSaved: () => saved = true,
        onClose: () => closed = true,
        adapter: adapter,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Редактировать список'), findsOneWidget);
    // Type switcher should not be visible in edit mode
    expect(find.text('Обычный список'), findsNothing);

    // Existing values populated
    expect(find.text('Существующий'), findsOneWidget);
    expect(find.text('Существующее описание'), findsOneWidget);

    // Update name
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), 'Обновленный');
    await tester.pumpAndSettle();

    // Click Save
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();

    expect(adapter.lastRequest?.method, 'PUT');
    expect((adapter.lastBody as Map<String, dynamic>)['color'], '#3f8f6b');
    expect(adapter.lastRequest?.path, contains('/api/lists/l1'));
    expect(saved, isTrue);
    expect(closed, isTrue);
  });

  testWidgets('cancel list draft leaves the server untouched', (tester) async {
    final adapter = _CapturingAdapter();
    var closed = false;
    await tester.pumpWidget(
      _buildSubject(
        isOpen: true,
        adapter: adapter,
        onClose: () => closed = true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Unsubmitted');
    final labels = translationsFor(Locale.ru).views.listModal;
    await tester.tap(find.text(labels.cancel));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(adapter.lastRequest, isNull);
  });

  group('server smart preview', () {
    Future<void> open(
      WidgetTester tester,
      _CapturingAdapter adapter, {
      String? rules,
    }) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _buildSubject(
          isOpen: true,
          adapter: adapter,
          list: rules == null ? null : _smart(rules),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('create counts beyond one page and shows confirmed zero', (
      tester,
    ) async {
      final adapter = _CapturingAdapter();
      await open(tester, adapter);
      expect(adapter.lastRequest, isNull);
      await tester.tap(find.text('Умный список'));
      await tester.pump();
      expect(find.text('Проверяем совпадения…'), findsOneWidget);
      await _waitForPreview(tester);
      expect(find.text('Сейчас подходит: 501 тайтл'), findsOneWidget);
      await tester.ensureVisible(find.text('Аниме'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Аниме'));
      await tester.pump();
      expect(find.text('Сейчас подходит: 501 тайтл'), findsNothing);
      await _waitForPreview(tester);
      expect(adapter.previews.last.data['categories'], ['anime']);
      expect(find.text('Сейчас подходит: 0 тайтлов'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('edit previews and saves the same release rules', (
      tester,
    ) async {
      final adapter = _CapturingAdapter();
      await open(
        tester,
        adapter,
        rules: '{"releaseStatus":"FINISHED","limit":510}',
      );
      await _waitForPreview(tester);
      final sent = adapter.previews.single.data;
      expect(sent['releaseStatus'], 'FINISHED');
      expect(sent['limit'], 510);
      expect(find.text('Сейчас подходит: 501 тайтл'), findsOneWidget);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(adapter.lastRequest!.method, 'PUT');
      final payload = adapter.lastBody as Map<String, dynamic>;
      expect(jsonDecode(payload['smartQueryJson'] as String), sent);
    });

    testWidgets('entered smart rules match both preview and saved query', (
      tester,
    ) async {
      final adapter = _CapturingAdapter();
      final t = translationsFor(Locale.ru).views;
      await open(tester, adapter, rules: '{}');
      await _waitForPreview(tester);
      final builder = find.byType(SmartListBuilder);
      Finder within(Finder child) =>
          find.descendant(of: builder, matching: child);
      final fields = within(find.byType(TextField));
      final menus = within(find.byType(DropdownButtonFormField<String>));
      Future<void> tap(Finder control) async {
        await tester.ensureVisible(control);
        await tester.pumpAndSettle();
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      Future<void> pick(int index, String label) async {
        await tap(menus.at(index));
        await tester.tap(find.text(label).hitTestable().last);
        await tester.pumpAndSettle();
      }

      await tap(within(find.byType(FilterChip)).at(6));
      await pick(0, t.smartReleaseStatusFinished);
      final unrated = within(find.byType(CheckboxListTile));
      await tap(unrated);
      await _waitForPreview(tester);
      expect(adapter.previews.last.data['onlyUnrated'], isTrue);
      await tap(unrated);
      const inputs = [
        '7',
        '8.5',
        '110',
        '12',
        '200',
        '55',
        '1985',
        '2005',
        'Writer',
        '37',
      ];
      expect(fields, findsNWidgets(inputs.length));
      for (var index = 0; index < inputs.length; index++) {
        final field = fields.at(index);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, inputs[index]);
        await tester.pump();
      }
      await pick(1, t.smartSortTitle);
      await pick(2, t.smartSortAsc);
      await _waitForPreview(tester);
      final sent = adapter.previews.last.data as Map<String, dynamic>;
      final expected = {
        'statuses': [0],
        'releaseStatus': 'FINISHED',
        'onlyUnrated': null,
        'minScore': 7,
        'minExternalRating': 8.5,
        'maxDurationMinutes': 110,
        'maxEpisodes': 12,
        'maxPages': 200,
        'maxChapters': 55,
        'releaseYearFrom': 1985,
        'releaseYearTo': 2005,
        'creatorContains': 'Writer',
        'sortBy': 'title',
        'sortOrder': 'asc',
        'limit': 37,
      };
      for (final entry in expected.entries) {
        expect(sent[entry.key], entry.value, reason: entry.key);
      }
      final save = translationsFor(Locale.ru).common.save;
      await tester.tap(find.widgetWithText(FilledButton, save));
      await tester.pumpAndSettle();
      expect(adapter.lastRequest!.method, 'PUT');
      final payload = adapter.lastBody as Map<String, dynamic>;
      expect(jsonDecode(payload['smartQueryJson'] as String), sent);
    });

    testWidgets('rejects invalid saved rules instead of previewing all', (
      tester,
    ) async {
      final adapter = _CapturingAdapter();
      await open(tester, adapter, rules: '{bad');
      await _waitForPreview(tester);
      expect(
        find.textContaining('Не удалось прочитать условия'),
        findsOneWidget,
      );
      expect(adapter.lastRequest, isNull);
      final save = find.widgetWithText(FilledButton, 'Сохранить');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    });

    testWidgets('unavailable is distinct from zero and supports retry', (
      tester,
    ) async {
      final adapter = _CapturingAdapter()
        ..previewResponse = () async => ResponseBody.fromString('{}', 404);
      await open(tester, adapter, rules: '{}');
      await _waitForPreview(tester);
      expect(find.text('Предпросмотр недоступен'), findsOneWidget);
      expect(find.textContaining('Сейчас подходит'), findsNothing);
      adapter.previewResponse = () async => _response(1);
      await tester.tap(find.text('Повторить'));
      await tester.pumpAndSettle();
      expect(find.text('Сейчас подходит: 1 тайтл'), findsOneWidget);
    });

    testWidgets(
      'debounces edits and discards late results after rules or profile change',
      (tester) async {
        final first = Completer<ResponseBody>();
        final second = Completer<ResponseBody>();
        final adapter = _CapturingAdapter()
          ..previewResponse = () => first.future;
        await open(tester, adapter, rules: '{}');
        await _waitForPreview(tester);
        expect(adapter.previews, hasLength(1));
        adapter.previewResponse = () => second.future;
        final builder = tester.widget<SmartListBuilder>(
          find.byType(SmartListBuilder),
        );
        builder.onQueryChange(const SmartListQuery(minScore: 4));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        builder.onQueryChange(const SmartListQuery(minScore: 8));
        await _waitForPreview(tester);
        expect(adapter.previews, hasLength(2));
        expect(adapter.previews.first.cancelToken!.isCancelled, isTrue);
        expect(adapter.previews.last.data['minScore'], 8);
        first.complete(_response(1));
        await tester.pump();
        expect(find.textContaining('Сейчас подходит'), findsNothing);
        final scope = ProviderScope.containerOf(
          tester.element(find.byType(CreateListModal)),
          listen: false,
        );
        scope.read(serverSessionProvider.notifier).activate((
          profileId: 'other',
          url: 'http://localhost',
          token: null,
        ));
        second.complete(_response(2));
        await tester.pumpAndSettle();
        expect(adapter.previews.last.cancelToken!.isCancelled, isTrue);
        expect(find.textContaining('Сейчас подходит'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
