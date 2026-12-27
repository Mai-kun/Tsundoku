import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/edit-media/base_media_module.dart';
import 'package:tsundoku_flutter/features/edit-media/category_fields_module.dart';
import 'package:tsundoku_flutter/features/edit-media/edit_media_workspace.dart';
import 'package:tsundoku_flutter/features/edit-media/module_types.dart';
import 'package:tsundoku_flutter/features/edit-media/quotes_module.dart';
import 'package:tsundoku_flutter/features/prefetch-details/media_detail_prefetch.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/navigation_categories.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_dialog.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';

class _Recorder extends TsundokuApi {
  _Recorder(MediaType type, MediaStatus status, String? tags)
    : detail = MediaDetail.fromJson({
        'id': 'demo',
        'type': type.wire,
        'title': 'Demo',
        'tags': tags,
        'status': status.value,
        'score': 5,
        'createdAt': '2024-01-01T00:00:00Z',
        'startedAt': '2024-01-02T03:04:05Z',
        'finishedAt': DateTime(2024, 3, 5).toUtc().toIso8601String(),
        'totalVolumes': 10,
        'totalChapters': 33,
        'currentVolume': 7,
        'hoursPlayed': 9,
        'durationMinutes': 87,
        'isAnime': true,
      }),
      super(Dio());

  final MediaDetail detail;
  final writes = <Map<String, dynamic>>[];

  @override
  Future<MediaDetail> getMediaItem(String id) async => detail;

  @override
  Future<MediaDetail> createMedia(CreateMediaBase payload) async {
    writes.add(payload.toJson());
    return detail;
  }

  @override
  Future<MediaDetail> updateMedia(
    String id,
    UpdateMediaPayload payload, {
    String? cycleToken,
  }) async {
    writes.add(payload.toJson());
    return detail;
  }
}

Future<_Recorder> _open(
  WidgetTester tester,
  MediaType type, {
  bool editing = false,
  String? tags,
  Size viewport = const Size(1600, 900),
  double textScale = 1,
  MediaStatus status = MediaStatus.inProgress,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = _Recorder(type, status, tags);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Material(
          child: EditMediaWorkspace(
            isOpen: true,
            onClose: () {},
            onCreated: (_) {},
            editingItem: editing ? api.detail : null,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return api;
}

void main() {
  final tagField = find.byKey(const ValueKey('editor-tags'));

  for (final width in [320.0, 360.0]) {
    for (final editing in [false, true]) {
      final action = editing ? 'Сохранить' : 'Добавить';
      testWidgets('F15a $action at $width with double text scale', (
        tester,
      ) async {
        final api = await _open(
          tester,
          MediaType.game,
          editing: editing,
          viewport: Size(width, 700),
          textScale: 2,
        );
        final submit = find.byKey(const ValueKey('editor-submit'));
        final bounds = tester.getRect(submit);
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(width));
        expect(bounds.height, greaterThanOrEqualTo(48));
        expect(find.byTooltip('Отмена'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, action), findsOneWidget);
        final title = find
            .descendant(
              of: find.byType(BaseMediaModule),
              matching: find.byType(TextField),
            )
            .first;
        await tester.ensureVisible(title);
        await tester.pump();
        expect(
          tester.getTopLeft(title).dy,
          greaterThanOrEqualTo(bounds.bottom),
        );
        await tester.enterText(title, 'Edited');
        await tester.ensureVisible(tagField);
        await tester.pump();
        expect(tester.getRect(submit), bounds);
        await tester.tap(submit);
        await tester.pump();
        expect(api.writes.single['title'], 'Edited');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('F06c preserves, extends or explicitly clears stored tags', (
    tester,
  ) async {
    final api = await _open(
      tester,
      MediaType.book,
      editing: true,
      tags: 'Old, Personal',
    );
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(EditMediaWorkspace)),
      listen: false,
    );
    final cache = scope.read(mediaDetailCacheProvider);
    expect(cache.peek('demo'), isNotNull);
    expect(find.text('Old, Personal'), findsOneWidget);
    Future<void> save() async {
      await tester.tap(find.text('Сохранить'));
      await tester.pump();
    }

    await save();
    expect(api.writes.single['tags'], isNull);
    expect(cache.peek('demo'), isNull);
    await tester.enterText(tagField, 'Old, Personal\n  Книжный клуб , old, ');
    await save();
    final tags = api.writes.last['tags'];
    expect(tags, 'Old, Personal, Книжный клуб');
    final updated = MediaItem.fromJson({...api.detail.toJson(), 'tags': tags});
    expect(
      matchesSubcategory(
        updated,
        const PromotedSubcategory(
          id: 'club',
          label: 'Club',
          icon: 'book',
          parentType: 'Book',
          matchKind: 'tag',
          matchValue: 'книжный клуб',
        ),
      ),
      isTrue,
    );
    await tester.enterText(tagField, '');
    await save();
    expect(api.writes.last['tags'], '');
  });

  testWidgets('F06c preserves embedded commas in legacy tag arrays', (
    tester,
  ) async {
    final api = await _open(
      tester,
      MediaType.book,
      editing: true,
      tags: '["A, B"]',
    );
    await tester.enterText(tagField, 'A, B\nC');
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(jsonDecode(api.writes.single['tags'] as String), ['A, B', 'C']);
  });

  final category = find.byType(CategoryFieldsModule);
  final fields = find.descendant(
    of: category,
    matching: find.byType(TextField),
  );
  Future<void> enter(WidgetTester tester, Finder field, String value) async {
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.enterText(field, value);
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, value);
  }

  testWidgets('novel format replaces page input and sends chapter totals', (
    tester,
  ) async {
    final api = await _open(tester, MediaType.book, editing: true);
    final format = find.byWidgetPredicate(
      (w) => w is TsundokuSelect<String> && w.id == 'book-format-select',
    );
    await tester.ensureVisible(format);
    await tester.tap(format);
    await tester.pumpAndSettle();
    final labels = translationsFor(Locale.ru).createModal.fields.bookFormats;
    await tester.tap(find.text(labels.light_novel).hitTestable().last);
    await tester.pumpAndSettle();
    expect(fields, findsNWidgets(3));
    await enter(tester, fields.at(1), '90');
    await enter(tester, fields.at(2), '15');
    await tester.tap(find.byKey(const ValueKey('editor-submit')));
    await tester.pump();
    final body = api.writes.single;
    expect(body['format'], 'light_novel');
    expect(body['totalChapters'], 90);
    expect(body['totalVolumes'], 15);
    expect(body['totalPages'], isNull);
  });

  testWidgets('anime creation sends the season entered through the form', (
    tester,
  ) async {
    final api = await _open(
      tester,
      MediaType.tvshow,
      viewport: const Size(760, 1200),
    );
    final t = translationsFor(Locale.ru);
    final type = find.byWidgetPredicate(
      (w) => w is TsundokuSelect<String> && w.id == 'create-type',
    );
    await tester.tap(type);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.types.tvshow).hitTestable().last);
    await tester.pumpAndSettle();
    final title = find
        .descendant(
          of: find.byType(BaseMediaModule),
          matching: find.byType(TextField),
        )
        .first;
    await enter(tester, title, 'Synthetic anime');
    await enter(tester, fields.first, 'Studio A');
    await enter(tester, fields.at(1), 'Channel B');
    final anime = find.descendant(
      of: category,
      matching: find.byType(CheckboxListTile),
    );
    await tester.ensureVisible(anime);
    await tester.tap(anime);
    await tester.pumpAndSettle();
    final add = find.text(t.createModal.addSeason);
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await enter(tester, fields.at(2), '3');
    await enter(tester, fields.at(3), 'Spring');
    await enter(tester, fields.at(4), '13');
    await tester.tap(find.byKey(const ValueKey('editor-submit')));
    await tester.pump();
    final body = api.writes.single;
    expect(body['type'], 'tvshow');
    expect(body['title'], 'Synthetic anime');
    expect(body['isAnime'], isTrue);
    expect(body['studio'], 'Studio A');
    expect(body['network'], 'Channel B');
    final season = (body['seasons'] as List).single as Map;
    expect(season['seasonNumber'], 3);
    expect(season['title'], 'Spring');
    expect(season['totalEpisodes'], 13);
  });

  for (final type in MediaType.values) {
    testWidgets('F04b ${type.wire} submits common fields in one create', (
      tester,
    ) async {
      final api = await _open(tester, type);
      final form = tester.widget<BaseMediaModule>(find.byType(BaseMediaModule));
      form.onTypeChange!(type);
      form.onTitleChange!('Demo');
      await tester.enterText(tagField, ' Read later, Weekend ');
      form.onScoreChange!('8');
      form.onStatusChange!(MediaStatus.completed);
      form.onStartedAtChange!('2024-03-01T10:00');
      form.onFinishedAtChange!('2024-03-05T11:00');
      final section = tester.widget<CategoryFieldsModule>(
        find.byType(CategoryFieldsModule),
      );
      section.onCategoryChange!(
        section.category.copyWith(
          platform: 'PC',
          hoursPlayed: '0',
          durationMinutes: '93',
          isAnime: true,
          currentVolume: '0',
          studio: 'Demo studio',
          network: 'Demo network',
          author: 'Writer',
          seasons: const [
            SeasonDraft(
              seasonNumber: '1',
              title: 'Season',
              totalEpisodes: '20',
            ),
          ],
        ),
      );
      tester.widget<QuotesModule>(find.byType(QuotesModule)).onChange!(const [
        MediaQuote(
          id: 'quote',
          text: 'Example',
          pageOrContext: 'p. 10',
          createdAt: '2024-03-02T10:00:00Z',
        ),
      ]);
      await tester.pump();
      await tester.tap(find.text('Добавить'));
      await tester.pump();
      final body = api.writes.single;
      expect(body['type'], type.wire);
      expect(body['tags'], 'Read later, Weekend');
      expect(body['status'], MediaStatus.completed.value);
      expect(body['score'], 8);
      switch (type) {
        case MediaType.game:
          expect(body['platform'], 'PC');
          expect(body['hoursPlayed'], 0);
        case MediaType.book:
          expect(body['author'], 'Writer');
        case MediaType.manga:
          expect(body['currentVolume'], 0);
        case MediaType.movie:
          expect(body['durationMinutes'], 93);
        case MediaType.tvshow:
          expect(body['network'], 'Demo network');
          expect(body['seasons'], hasLength(1));
      }
      expect(
        body['startedAt'],
        DateTime(2024, 3, 1, 10).toUtc().toIso8601String(),
      );
      expect(
        body['finishedAt'],
        DateTime(2024, 3, 5, 11).toUtc().toIso8601String(),
      );
      expect(jsonDecode(body['quotesJson'] as String), [
        {
          'id': 'quote',
          'text': 'Example',
          'pageOrContext': 'p. 10',
          'createdAt': '2024-03-02T10:00:00Z',
        },
      ]);
    });

    testWidgets('F04c ${type.wire} retains edits and explicit zero', (
      tester,
    ) async {
      final api = await _open(tester, type, editing: true);
      final form = tester.widget<BaseMediaModule>(find.byType(BaseMediaModule));
      final score = find
          .descendant(
            of: find.byType(BaseMediaModule),
            matching: find.byType(TextField),
          )
          .last;
      await enter(tester, score, '');
      final values = switch (type) {
        MediaType.game => ['Console', '0'],
        MediaType.book => ['Writer', '350'],
        MediaType.manga => ['Writer', '45', '0', '11'],
        MediaType.movie => ['0', 'Edited'],
        MediaType.tvshow => ['Edited', 'New network'],
      };
      for (var i = 0; i < values.length; i++) {
        await enter(tester, fields.at(i), values[i]);
      }
      if (type == MediaType.movie || type == MediaType.tvshow) {
        final anime = find.descendant(
          of: category,
          matching: find.byType(CheckboxListTile),
        );
        await tester.ensureVisible(anime);
        await tester.tap(anime);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Сохранить'));
      await tester.pump();
      final body = api.writes.single;
      final expected = switch (type) {
        MediaType.game => {'platform': 'Console', 'hoursPlayed': 0},
        MediaType.book => {'author': 'Writer', 'totalPages': 350},
        MediaType.manga => {
          'currentVolume': 0,
          'author': 'Writer',
          'totalChapters': 45,
          'totalVolumes': 11,
        },
        MediaType.movie => {
          'isAnime': false,
          'studio': 'Edited',
          'durationMinutes': 0,
        },
        MediaType.tvshow => {
          'isAnime': false,
          'studio': 'Edited',
          'network': 'New network',
        },
      };
      for (final field in expected.entries) {
        expect(body[field.key], field.value, reason: field.key);
      }
      expect(body['clearScore'], isTrue);
      expect(
        body['startedAt'],
        isNull,
        reason: 'Unchanged timestamp keeps full precision',
      );
      expect(form.onTypeChange, isNull);
      final select = tester.widget<TsundokuSelect<String>>(
        find.byWidgetPredicate(
          (w) => w is TsundokuSelect<String> && w.id == 'create-type',
        ),
      );
      expect(select.disabled, isTrue);
    });
  }

  testWidgets('F04b invalid score prevents a silent unscored save', (
    tester,
  ) async {
    final api = await _open(tester, MediaType.movie);
    final form = tester.widget<BaseMediaModule>(find.byType(BaseMediaModule));
    form.onTypeChange!(MediaType.movie);
    form.onTitleChange!('Demo');
    form.onScoreChange!('11');
    await tester.pump();
    await tester.tap(find.text('Добавить'));
    await tester.pump();
    expect(api.writes, isEmpty);
  });

  testWidgets('F04c local calendar days and explicitly cleared fields', (
    tester,
  ) async {
    final api = await _open(tester, MediaType.manga, editing: true);
    final form = tester.widget<BaseMediaModule>(find.byType(BaseMediaModule));
    expect(form.finishedAt, '2024-03-05');
    form.onStartedAtChange!('');
    form.onFinishedAtChange!('2024-04-02');
    final fields = tester.widget<CategoryFieldsModule>(
      find.byType(CategoryFieldsModule),
    );
    fields.onCategoryChange!(
      fields.category.copyWith(totalChapters: '', totalPages: ''),
    );
    await tester.pump();
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    final body = api.writes.single;
    expect(body['clearStartedAt'], isTrue);
    expect(body['finishedAt'], DateTime(2024, 4, 2).toUtc().toIso8601String());
    expect(body['clearTotalVolumes'], isTrue);
    expect(body['clearTotalChapters'], isTrue);
    expect(body['currentVolume'], isNull);
  });

  testWidgets('F04c leaving Completed confirms before saving the editor', (
    tester,
  ) async {
    final api = await _open(
      tester,
      MediaType.game,
      editing: true,
      status: MediaStatus.completed,
    );
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(EditMediaWorkspace)),
      listen: false,
    );
    final form = tester.widget<BaseMediaModule>(find.byType(BaseMediaModule));
    form.onStatusChange!(MediaStatus.planned);
    await tester.pump();
    for (final accept in [false, true]) {
      await tester.tap(find.text('Сохранить'));
      await tester.pump();
      expect(api.writes, isEmpty);
      expect(scope.read(confirmDialogProvider).current, isNotNull);
      await scope
          .read(confirmDialogProvider.notifier)
          .settle(accept, ConfirmRemember.none);
      await tester.pump();
      if (!accept) expect(api.writes, isEmpty);
    }
    expect(api.writes.single['status'], MediaStatus.planned.value);
    expect(api.writes.single['hoursPlayed'], isNull);
  });
}
