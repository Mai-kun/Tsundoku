import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart'
    show TsundokuTheme;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_types.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/manga_progress_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/movie_status_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/notes_section.dart';

/// Тесты `MovieStatusSection.svelte` + `MangaProgressSection.svelte` +
/// `NotesSection.svelte`.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  MediaDetail media(Map<String, Object?> extra) => MediaDetail.fromJson({
    'id': 'm1',
    'type': 'movie',
    'title': 'Movie',
    'status': 1,
    'createdAt': '2024-01-01T00:00:00Z',
    ...extra,
  });

  group('MovieStatusSection', () {
    Future<void> pumpMovie(
      WidgetTester tester, {
      required MediaDetail media,
      required String statusLabel,
      void Function(MediaStatus)? onChangeStatus,
    }) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Material(
              child: SingleChildScrollView(
                child: MovieStatusSection(
                  media: media,
                  statusLabel: statusLabel,
                  onEdit: () {},
                  onChangeStatus: onChangeStatus,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('хронометраж: 136 мин + «~2 ч. 16 мин.»', (tester) async {
      await pumpMovie(
        tester,
        media: media({'durationMinutes': 136}),
        statusLabel: 'Смотрю',
      );

      expect(find.text('Хронометраж и статус'), findsOneWidget);
      expect(find.text('136 мин.'), findsOneWidget);
      expect(find.text('(~2 ч. 16 мин.)'), findsOneWidget);
    });

    testWidgets('inProgress: текущий статус + тап planned/completed', (
      tester,
    ) async {
      final changed = <MediaStatus>[];
      await pumpMovie(
        tester,
        media: media({}),
        statusLabel: 'Смотрю',
        onChangeStatus: changed.add,
      );

      // Ни planned, ни completed → текущий статус.
      expect(find.text('Смотрю'), findsOneWidget);
      expect(find.text('В планах'), findsOneWidget);
      expect(find.text('Завершено'), findsOneWidget);

      await tester.tap(find.text('В планах'));
      await tester.pump();
      expect(changed, [MediaStatus.planned]);
      await tester.tap(find.text('Завершено'));
      await tester.pump();
      expect(changed, [MediaStatus.planned, MediaStatus.completed]);
    });

    testWidgets('completed: выбран текущий статус, watchedOn-строка', (
      tester,
    ) async {
      await pumpMovie(
        tester,
        media: media({'status': 2, 'watchedOn': 'Кинотеатр'}),
        statusLabel: '',
      );

      // дополнительной подписи нет (статус из быстрых кнопок).
      expect(find.text('Смотрю'), findsNothing);
      expect(find.textContaining('Где смотрено'), findsOneWidget);
      expect(find.text('Кинотеатр'), findsOneWidget);
    });
  });

  group('MangaProgressSection', () {
    testWidgets('главы: label, /total, pace-чипы [1,2,3,5]', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final manga = MediaDetail.fromJson({
        'id': 'm1',
        'type': 'manga',
        'title': 'Manga',
        'status': 1,
        'createdAt': '2024-01-01T00:00:00Z',
        'finishedAt': null,
      });
      final deltas = <int>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Material(
              child: SingleChildScrollView(
                child: MangaProgressSection(
                  media: manga,
                  totalChapters: 120,
                  currentChapter: 0,
                  progress: const ProgressInfo(
                    current: 0,
                    total: 120,
                    editable: true,
                    label: 'Главы',
                  ),
                  value: 4,
                  percent: 3.3,
                  error: null,
                  onStep: deltas.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Главы'), findsOneWidget);
      expect(find.textContaining('/ 120'), findsOneWidget);
      expect(find.text('5'), findsOneWidget); // pace чип 5
      expect(find.text('50'), findsNothing); // не книжные темпы
      await tester.tap(find.text('+1'));
      await tester.tap(find.text('3'));
      await tester.pumpAndSettle();
      expect(deltas, [1]);
      expect(find.textContaining('(39 дн.)'), findsOneWidget);
    });
  });

  group('NotesSection', () {
    Future<void> pumpNotes(
      WidgetTester tester, {
      required String? notes,
      List<String>? writes,
    }) async {
      var current = notes;
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Material(
              child: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (context, update) => NotesSection(
                    notes: current,
                    onSave: (value) async {
                      writes?.add(value);
                      update(() => current = value);
                      return true;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('с заметками: заголовок, текст, Edit-кнопка', (tester) async {
      await pumpNotes(tester, notes: 'Первая строка\nВторая строка');

      expect(find.text('Ваши заметки и мысли'), findsOneWidget);
      expect(find.byTooltip('Редактировать'), findsOneWidget);
      expect(find.text('Первая строка\nВторая строка'), findsOneWidget);
    });

    testWidgets('clicking the saved note opens the editor inside its panel', (
      tester,
    ) async {
      await pumpNotes(tester, notes: 'Existing note');

      await tester.tap(find.text('Existing note'));
      await tester.pumpAndSettle();

      final editor = find.descendant(
        of: find.byType(NotesSection),
        matching: find.byType(TextField),
      );
      expect(
        tester.widget<TextField>(editor).controller?.text,
        'Existing note',
      );
      expect(find.byType(Dialog), findsNothing);
      await tester.tap(find.byTooltip('Отмена'));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
    });

    testWidgets('clearing a saved note restores the empty panel', (
      tester,
    ) async {
      final writes = <String>[];
      await pumpNotes(tester, notes: 'Saved note', writes: writes);
      await tester.tap(find.text('Saved note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Сохранить'));
      await tester.pumpAndSettle();

      expect(writes, ['']);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Saved note'), findsNothing);
      expect(
        find.textContaining('У вас пока нет личных заметок'),
        findsOneWidget,
      );
    });

    testWidgets('пусто: плейсхолдер и кнопка добавления в заголовке', (
      tester,
    ) async {
      await pumpNotes(tester, notes: null);

      expect(find.text('Ваши заметки и мысли'), findsOneWidget);
      expect(
        find.textContaining('У вас пока нет личных заметок'),
        findsOneWidget,
      );
      expect(find.byIcon(LucideIcons.plus), findsOneWidget);
      expect(find.byTooltip('Добавить'), findsOneWidget);
    });

    testWidgets('наведение меняет фон приглашения без рамки', (tester) async {
      await pumpNotes(tester, notes: null);
      final panel = find.descendant(
        of: find.byType(NotesSection),
        matching: find.byType(AnimatedContainer),
      );
      BoxDecoration decoration() =>
          tester.widget<AnimatedContainer>(panel).decoration! as BoxDecoration;

      final before = decoration();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(800, 600));
      await mouse.moveTo(tester.getCenter(panel));
      await tester.pumpAndSettle();
      final hovered = decoration();
      await mouse.removePointer();

      expect(hovered.color, TsundokuTheme.of(tester.element(panel)).bgHover);
      expect(hovered.color, isNot(before.color));
      expect(hovered.border, isNull);
      await tester.pumpAndSettle();
      expect(decoration(), before);
    });
  });
}
