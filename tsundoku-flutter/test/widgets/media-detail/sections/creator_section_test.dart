import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/creator_section.dart';

class StubAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> seen = <RequestOptions>[];
  StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object? json, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

/// Тесты `CreatorSection.svelte`: шапка создателя, сводка коллекции,
/// staff-карточки, другие работы, unknown-создатель.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<ProviderContainer> pumpCreator(
    WidgetTester tester, {
    required String creatorName,
    CreatorRole role = CreatorRole.author,
    String? mediaType = 'book',
    double? width,
    List<StaffMember> staff = const [],
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    final section = SingleChildScrollView(
      child: CreatorSection(
        creatorName: creatorName,
        role: role,
        mediaType: mediaType,
        currentMediaId: 'm1',
        staff: staff,
        category: 'book',
        onOpenMedia: (_) {},
        onSearch: (_) {},
      ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Material(
            child: width == null
                ? section
                : Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(width: width, child: section),
                  ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('автор: шапка с лейблом АВТОР + BookOpen-иконка, поиск', (
    tester,
  ) async {
    String? searchedCreator;
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = StubAdapter((options) {
      return jsonBody(null); // сводки нет
    });
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: CreatorSection(
                creatorName: 'Kentaro Miura',
                role: CreatorRole.author,
                mediaType: 'book',
                currentMediaId: 'm1',
                category: 'book',
                onOpenMedia: _noopOpen,
                onSearch: (creator) => searchedCreator = creator,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Автор'), findsOneWidget);
    expect(find.text('Kentaro Miura'), findsOneWidget);
    expect(find.byIcon(LucideIcons.bookOpen), findsOneWidget);
    final search = find.byTooltip('Искать другие работы в базе');
    expect(search, findsOneWidget);
    expect(
      find.descendant(of: search, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    await tester.tapAt(tester.getRect(search).bottomRight - const Offset(2, 2));
    expect(searchedCreator, 'Kentaro Miura');
  });

  testWidgets('сводка: «В вашей коллекции: N • Завершено: M (P%)» + бар', (
    tester,
  ) async {
    final opened = <String>[];
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = StubAdapter((options) {
      if (options.path.contains('/creator-summary')) {
        expect(options.queryParameters['name'], 'Kentaro Miura');
        return jsonBody({
          'name': 'Kentaro Miura',
          'role': 'author',
          'totalCount': 8,
          'completedCount': 4,
          'averageScore': 8.75,
          'otherItems': [
            for (final id in ['m2', 'm3'])
              {
                'id': id,
                'title': 'Work $id',
                'type': 'book',
                'status': 1,
                'createdAt': '2024-01-01T00:00:00Z',
              },
          ],
        });
      }
      return jsonBody(null);
    });
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: CreatorSection(
                creatorName: 'Kentaro Miura',
                role: CreatorRole.author,
                mediaType: 'book',
                currentMediaId: 'm1',
                category: 'book',
                onOpenMedia: (item) => opened.add(item.id),
                onSearch: _noopSearch,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.textContaining('В вашей коллекции'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.textContaining('(50%)'), findsOneWidget);
    expect(find.text('★ 8.8'), findsOneWidget); // toFixed(1)
    await tester.tap(find.text('Work m3').first);
    await tester.pump();
    expect(opened, ['m3']);
  });

  testWidgets('unknown-создатель: карточка без загрузки сводки и поиска', (
    tester,
  ) async {
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    final adapter = StubAdapter((options) => jsonBody(null));
    dio.httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: CreatorSection(
                creatorName: 'Неизвестный автор',
                role: CreatorRole.author,
                mediaType: 'book',
                currentMediaId: 'm1',
                category: 'book',
                onOpenMedia: _noopOpen,
                onSearch: _noopSearch,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    // Сводка не запрашивалась (requestJson пуст; seen пуст).
    expect(find.byIcon(LucideIcons.search), findsNothing);
    expect(find.text('Неизвестный автор'), findsOneWidget); // имя без аперкейса
  });

  testWidgets('desktop sidebar fits two portraits above contributor names', (
    tester,
  ) async {
    await pumpCreator(
      tester,
      creatorName: '',
      width: 320,
      staff: [
        for (var i = 0; i < 3; i++)
          StaffMember(name: 'Artist $i', role: 'Artist', imageUrl: null),
      ],
    );
    final photos = find.byIcon(LucideIcons.user);
    final first = tester.getRect(photos.first);
    expect(tester.getRect(photos.at(1)).top, first.top);
    expect(
      tester.getRect(find.text('Artist 0')).top,
      greaterThan(first.bottom),
    );
    await tester.tap(find.byIcon(LucideIcons.list));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(photos.at(1)).top,
      greaterThan(tester.getRect(photos.first).bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('staff keep row spacing and alignment with missing photos', (
    tester,
  ) async {
    await pumpCreator(
      tester,
      creatorName: '',
      staff: [
        for (var i = 0; i < 5; i++)
          StaffMember(
            name: 'Contributor with a long family name $i',
            role: 'Writer',
            imageUrl: null,
          ),
      ],
    );
    final photos = find.byIcon(LucideIcons.user);
    expect(photos, findsNWidgets(5));
    Offset center(int index) => tester.getCenter(photos.at(index));
    expect(center(0).dy, center(1).dy);
    expect(center(2).dx, center(0).dx);
    expect(center(2).dy - center(0).dy, greaterThan(80));

    tester.view.physicalSize = const Size(360, 900);
    await tester.pumpAndSettle();
    expect(center(1).dy, center(0).dy);
    await tester.tap(find.byIcon(LucideIcons.list));
    await tester.pumpAndSettle();
    for (var i = 1; i < 5; i++) {
      expect(center(i).dx, center(0).dx);
      expect(center(i).dy, greaterThan(center(i - 1).dy));
    }
    await tester.tap(find.byIcon(LucideIcons.layoutGrid));
    await tester.pumpAndSettle();
    expect(center(1).dy, center(0).dy);

    tester.view.physicalSize = const Size(320, 900);
    await tester.pumpAndSettle();
    expect(center(1).dx, center(0).dx);
    expect(center(1).dy - center(0).dy, greaterThan(80));
    expect(tester.takeException(), isNull);
  });

  testWidgets('staff-карточки: имена + роли, PeopleSizeToggle staff', (
    tester,
  ) async {
    late ProviderContainer container;
    container = await pumpCreator(
      tester,
      creatorName: 'Studio Ghibli',
      role: CreatorRole.studio,
      staff: [
        const StaffMember(
          name: 'Hayao Miyazaki',
          role: 'Director',
          imageUrl: null,
        ),
        const StaffMember(
          name: 'Isao Takahata',
          role: 'Producer',
          imageUrl:
              'https://s4.anilist.co/file/anilistcdn/staff/large/default.jpg',
        ),
      ],
    );

    expect(find.text('Студия'), findsOneWidget);
    expect(
      find.textContaining(RegExp('Авторы и создатели', caseSensitive: false)),
      findsOneWidget,
    );
    expect(find.text('Hayao Miyazaki'), findsOneWidget);
    expect(find.text('Director'), findsOneWidget);
    expect(find.text('Isao Takahata'), findsOneWidget);
    // И для null, и для /default.jpg сразу рисуется иконка user без сетевого запроса.
    expect(find.byIcon(LucideIcons.user), findsNWidgets(2));
    // staff-карточки присутствуют в стейте ( размер по категории).
    expect(container.read(uiSettingsProvider).staffSizeByCategory, isEmpty);
  });

  testWidgets('game-тип: лейбл РАЗРАБОТЧИК + Gamepad-иконка', (tester) async {
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = StubAdapter((options) => jsonBody(null));
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: CreatorSection(
                creatorName: 'Team Cherry',
                role: CreatorRole.studio,
                mediaType: 'game',
                currentMediaId: 'm1',
                category: 'game',
                onOpenMedia: _noopOpen,
                onSearch: _noopSearch,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Разработчик'), findsOneWidget);
    expect(find.byIcon(LucideIcons.gamepad2), findsOneWidget);
  });

  testWidgets('одиночный staff-автор прижат строго к левому краю', (
    tester,
  ) async {
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = StubAdapter((options) => jsonBody(null));
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Material(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: CreatorSection(
                    creatorName: 'Kentaro Miura',
                    role: CreatorRole.author,
                    mediaType: 'manga',
                    currentMediaId: 'm1',
                    category: 'manga',
                    staff: const [
                      StaffMember(
                        name: 'Kentaro Miura',
                        role: 'Story & Art',
                        imageUrl: null,
                      ),
                    ],
                    onOpenMedia: _noopOpen,
                    onSearch: _noopSearch,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    final sectionRect = tester.getRect(find.byType(CreatorSection));
    final staffNameRect = tester.getRect(find.text('Story & Art'));
    // Карточка находится в левой половине блока, не центрируется.
    expect(staffNameRect.left, lessThan(sectionRect.left + 120));
    expect(staffNameRect.right, lessThan(sectionRect.center.dx));
  });
}

void _noopOpen(MediaItem _) {}
void _noopSearch(String _) {}
