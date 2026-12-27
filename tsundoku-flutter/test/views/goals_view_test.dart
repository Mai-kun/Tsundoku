import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_dialog.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_modal.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/views/goals_view.dart';

GoalDto _makeGoal({
  required String id,
  required String title,
  int year = 2026,
  int targetCount = 10,
  int currentCount = 5,
  bool isCompleted = false,
  String? smartQueryJson,
}) {
  return GoalDto.fromJson(<String, dynamic>{
    'id': id,
    'title': title,
    'description': 'Тестовое описание',
    'icon': '🎯',
    'year': year,
    'targetCount': targetCount,
    'currentCount': currentCount,
    'isCompleted': isCompleted,
    'category': 'all',
    'smartQueryJson': smartQueryJson,
    'matchingItems': <dynamic>[],
    'createdAt': '2026-01-01T00:00:00Z',
    'updatedAt': '2026-01-01T00:00:00Z',
  });
}

List<GoalDto> _sampleGoals() {
  return [
    _makeGoal(
      id: 'g1',
      title: 'Прочитать 15 книг',
      targetCount: 15,
      currentCount: 15,
      isCompleted: true,
    ),
    _makeGoal(
      id: 'g2',
      title: 'Пройти 10 игр',
      targetCount: 10,
      currentCount: 3,
      isCompleted: false,
    ),
  ];
}

class _StubGoalsViewApi extends TsundokuApi {
  final Future<List<GoalDto>> Function(int year)? onGetGoals;
  final Future<void> Function(String id)? onDeleteGoal;
  final Future<GoalDto> Function(CreateGoalPayload payload)? onCreateGoal;

  _StubGoalsViewApi({this.onGetGoals, this.onDeleteGoal, this.onCreateGoal})
    : super(Dio());

  @override
  Future<List<GoalDto>> getGoals([int? year]) {
    if (onGetGoals != null) return onGetGoals!(year ?? 2026);
    return Future.value(_sampleGoals());
  }

  @override
  Future<void> deleteGoal(String id) {
    if (onDeleteGoal != null) return onDeleteGoal!(id);
    return Future.value();
  }

  @override
  Future<GoalDto> createGoal(CreateGoalPayload payload) {
    if (onCreateGoal != null) return onCreateGoal!(payload);
    return Future.value(_makeGoal(id: 'g_new', title: payload.title));
  }
}

Future<void> pumpGoalsView(
  WidgetTester tester, {
  required TsundokuApi api,
  int refreshKey = 0,
  ValueChanged<String>? onOpenMedia,
  VoidCallback? onMediaChanged,
  double width = 1200,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        tProvider.overrideWithValue(translationsFor(Locale.ru)),
      ],
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        home: Material(
          child: Stack(
            children: [
              GoalsView(
                refreshKey: refreshKey,
                onOpenMedia: onOpenMedia ?? (_) {},
                onMediaChanged: onMediaChanged ?? () {},
              ),
              Consumer(
                builder: (_, ref, _) => TsundokuOverlayModal(
                  isOpen: ref.watch(confirmDialogProvider).current != null,
                  modal: const ConfirmModal(),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('loading state: скелетон / кольцо 0%', (tester) async {
    final completer = Completer<List<GoalDto>>();
    final api = _StubGoalsViewApi(onGetGoals: (_) => completer.future);

    await pumpGoalsView(tester, api: api);

    expect(find.text('0%'), findsOneWidget);
    expect(find.text('Новая цель'), findsOneWidget);

    completer.complete(_sampleGoals());
    await tester.pumpAndSettle();
  });

  testWidgets('ошибка загрузки: блок с ошибкой loadFailed', (tester) async {
    final api = _StubGoalsViewApi(
      onGetGoals: (_) => Future.error(Exception('Сбой сервера')),
    );

    await pumpGoalsView(tester, api: api);

    expect(find.text('Не удалось загрузить цели'), findsOneWidget);
  });

  testWidgets('пустой список целей: сообщение goals.empty', (tester) async {
    final api = _StubGoalsViewApi(onGetGoals: (_) => Future.value(const []));

    await pumpGoalsView(tester, api: api);

    expect(
      find.text('На этот год целей пока нет — создайте первую!'),
      findsOneWidget,
    );
  });

  testWidgets('успешный список целей: кольцо, процент, карточки целей', (
    tester,
  ) async {
    final api = _StubGoalsViewApi();

    await pumpGoalsView(tester, api: api);

    // 15/15 + 3/10 -> 18/25 = 72%
    expect(find.text('72%'), findsOneWidget);
    expect(find.text('Выполнено 1 из 2 целей'), findsOneWidget);
    expect(find.text('Всего шагов: 18 из 25 (72%)'), findsOneWidget);

    // Карточки
    expect(find.text('Прочитать 15 книг'), findsOneWidget);
    expect(find.text('Пройти 10 игр'), findsOneWidget);
  });

  testWidgets('переключение года запрашивает цели за выбранный год', (
    tester,
  ) async {
    int? requestedYear;
    final api = _StubGoalsViewApi(
      onGetGoals: (year) async {
        requestedYear = year;
        return _sampleGoals();
      },
    );

    await pumpGoalsView(tester, api: api);

    final currentYear = DateTime.now().year;
    final nextYear = currentYear + 1;

    await tester.tap(find.text(nextYear.toString()));
    await tester.pumpAndSettle();

    expect(requestedYear, nextYear);
    expect(
      tester
          .widget<ChoiceChip>(
            find.widgetWithText(ChoiceChip, nextYear.toString()),
          )
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<ChoiceChip>(
            find.widgetWithText(ChoiceChip, currentYear.toString()),
          )
          .selected,
      isFalse,
    );
  });

  testWidgets('saving shows the returned year and ignores stale loads', (
    tester,
  ) async {
    final year = DateTime.now().year;
    final old = Completer<List<GoalDto>>();
    final requests = <int>[];
    final api = _StubGoalsViewApi(
      onGetGoals: (y) async {
        requests.add(y);
        if (y == year) return old.future;
        return [_makeGoal(id: 'g', title: 'Result $y', year: y)];
      },
      onCreateGoal: (payload) async =>
          _makeGoal(id: 'g', title: payload.title, year: payload.year),
    );
    await pumpGoalsView(tester, api: api);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Новая цель'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Своя цель'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Books');
    await tester.enterText(find.byType(TextField).at(1), '${year + 2}');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Создать цель'));
    await tester.pumpAndSettle();
    expect(requests, [year, year + 2]);
    old.complete(_sampleGoals());
    await tester.pumpAndSettle();
    expect(find.text('Result ${year + 2}'), findsOneWidget);
    await tester.tap(find.text('${year + 1}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('${year + 2}'));
    await tester.pumpAndSettle();
    expect(requests.last, year + 2);
    final selectedYear = find.widgetWithText(ChoiceChip, '${year + 2}');
    expect(tester.widget<ChoiceChip>(selectedYear).selected, isTrue);
    await tester.tap(selectedYear);
    await tester.pumpAndSettle();
    expect(find.byType(YearPicker), findsOneWidget);
  });

  testWidgets(
    'switching a goal to repeats previews first and requires consent',
    (tester) async {
      final api = _StubGoalsViewApi(
        onGetGoals: (year) async => [
          _makeGoal(id: 'g1', title: 'Retro', year: year),
        ],
      );
      final requests = <RequestOptions>[];
      api.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: requests.length == 1 ? 404 : 200,
                data: {
                  ...(options.data as Map<String, dynamic>),
                  'id': 'g1',
                  'currentCount': 7,
                  'isCompleted': false,
                  'completedItems': [],
                },
              ),
            );
          },
        ),
      );
      await pumpGoalsView(tester, api: api, width: 720);
      final t = translationsFor(Locale.ru);
      await tester.tap(find.byTooltip(t.goalsFlow.edit));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.goalCycles.current));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.goalCycles.all));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.common.save));
      await tester.pumpAndSettle();
      expect(requests.single.path, '/api/goals/preview');
      expect(find.text(t.goalCycles.unsupported), findsOneWidget);
      await tester.tap(find.text(t.common.save));
      await tester.pumpAndSettle();
      expect(
        find.text(
          t.goalCycles.compare(
            previous: 5,
            count: 7,
            year: DateTime.now().year,
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(t.confirmDialog.cancel));
      await tester.pumpAndSettle();
      expect(requests.map((r) => r.path), [
        '/api/goals/preview',
        '/api/goals/preview',
      ]);
      await tester.tap(find.text(t.common.save));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmModal),
          matching: find.text(t.common.save),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests.last.method, 'PUT');
      expect(requests.last.path, '/api/goals/g1');
      expect(
        requests.last.data['smartQueryJson'],
        '{"goalCountMode":"allCompletions"}',
      );
    },
  );

  testWidgets('edit keeps the same id and filters on retry after a 405', (
    tester,
  ) async {
    const query = '{ "releaseYearTo":1999,"sortOrder":"desc","future":42 }';
    final year = DateTime.now().year;
    var target = 10;
    final api = _StubGoalsViewApi(
      onGetGoals: (_) async => [
        _makeGoal(
          id: 'g1',
          title: 'Retro',
          year: year,
          smartQueryJson: query,
          targetCount: target,
        ),
      ],
      onCreateGoal: (_) => throw StateError('Unexpected POST'),
    );
    final requests = <RequestOptions>[];
    api.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          final data = options.data as Map<String, dynamic>;
          if (requests.length > 1) target = data['targetCount'] as int;
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: requests.length == 1 ? 405 : 200,
              data: {
                ...data,
                'id': 'g1',
                'currentCount': 5,
                'isCompleted': false,
                'completedItems': [],
              },
            ),
          );
        },
      ),
    );
    await pumpGoalsView(tester, api: api, width: 720);
    final t = translationsFor(Locale.ru);
    await tester.tap(find.byTooltip(t.goalsFlow.edit));
    await tester.pumpAndSettle();
    expect(find.text(t.goals.modal.templatesTab), findsNothing);
    expect(find.text('1999'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(2), '20');
    await tester.enterText(fields.at(5), '2000');
    await tester.tap(find.text(t.common.save));
    await tester.pumpAndSettle();
    expect(find.text(t.goalsFlow.range), findsOneWidget);
    expect(requests, isEmpty);
    await tester.enterText(fields.at(5), '');
    await tester.tap(find.text(t.common.save));
    await tester.pumpAndSettle();
    expect(find.text(t.goalsFlow.unsupported), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    await tester.tap(find.text(t.common.save));
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.method, 'PUT');
      expect(request.path, '/api/goals/g1');
      expect(request.data['smartQueryJson'], query);
      expect(request.data['description'], 'Тестовое описание');
      expect(request.data['targetCount'], 20);
    }
    expect(find.text('5 / 20'), findsOneWidget);
  });

  testWidgets(
    'удаление цели вызывает подтверждение ConfirmModal и deleteGoal',
    (tester) async {
      String? deletedId;
      final api = _StubGoalsViewApi(
        onDeleteGoal: (id) async {
          deletedId = id;
        },
      );

      await pumpGoalsView(tester, api: api);

      // Тапаем по кнопке удаления карточки
      final deleteButtons = find.byTooltip('Удалить цель');
      expect(deleteButtons, findsWidgets);

      await tester.tap(deleteButtons.first);
      await tester.pumpAndSettle();

      // ConfirmModal открыт
      expect(find.textContaining('Удалить цель'), findsWidgets);
      expect(find.text('Удалить'), findsOneWidget);

      // Подтверждаем удаление
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();

      expect(deletedId, 'g1');
      expect(find.text('Прочитать 15 книг'), findsNothing);
    },
  );

  testWidgets('открытие CreateGoalModal и добавление новой цели', (
    tester,
  ) async {
    bool mediaChanged = false;
    CreateGoalPayload? createdPayload;
    final api = _StubGoalsViewApi(
      onCreateGoal: (payload) async {
        createdPayload = payload;
        return _makeGoal(id: 'g3', title: payload.title);
      },
    );

    await pumpGoalsView(
      tester,
      api: api,
      onMediaChanged: () => mediaChanged = true,
    );

    await tester.tap(find.widgetWithText(ElevatedButton, 'Новая цель'));
    await tester.pumpAndSettle();

    // CreateGoalModal открыт
    expect(find.text('Быстрые шаблоны'), findsOneWidget);

    // Тапаем по шаблону
    await tester.tap(find.text('Пройти 10 игр').last);
    await tester.pumpAndSettle();

    // Модалка закрылась и вызван onMediaChanged
    expect(find.text('Быстрые шаблоны'), findsNothing);
    expect(mediaChanged, isTrue);
    expect(createdPayload, isNotNull);
  });

  testWidgets(
    'кольцо сводки считает суммарный прогресс шагов: 2/4+2/5+2/4+10/12 = 64%',
    (tester) async {
      final goals = [
        _makeGoal(id: 'g1', title: 'Аниме', targetCount: 4, currentCount: 2),
        _makeGoal(id: 'g2', title: 'Книги', targetCount: 5, currentCount: 2),
        _makeGoal(id: 'g3', title: 'Игры', targetCount: 4, currentCount: 2),
        _makeGoal(id: 'g4', title: 'Фильмы', targetCount: 12, currentCount: 10),
      ];
      final api = _StubGoalsViewApi(onGetGoals: (_) => Future.value(goals));

      await pumpGoalsView(tester, api: api);

      expect(find.text('64%'), findsOneWidget);
      expect(find.text('Выполнено 0 из 4 целей'), findsOneWidget);
      expect(find.text('Всего шагов: 16 из 25 (64%)'), findsOneWidget);
      expect(
        find.text('Завершайте тайтлы — прогресс обновится сам'),
        findsNothing,
      );
    },
  );
}
