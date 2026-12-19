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
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

class _Recorder extends TsundokuApi {
  _Recorder(MediaType type)
    : detail = MediaDetail.fromJson({
        'id': 'demo',
        'type': type.wire,
        'title': 'Demo',
        'status': 1,
        'score': 5,
        'createdAt': '2024-01-01T00:00:00Z',
        'startedAt': '2024-01-02T03:04:05Z',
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
  Future<MediaDetail> updateMedia(String id, UpdateMediaPayload payload) async {
    writes.add(payload.toJson());
    return detail;
  }
}

Future<_Recorder> _open(
  WidgetTester tester,
  MediaType type, {
  bool editing = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = _Recorder(type);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: buildTsundokuTheme(),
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
  for (final type in MediaType.values) {
    testWidgets('F04b ${type.wire} submits common fields in one create', (
      tester,
    ) async {
      final api = await _open(tester, type);
      final form = tester.widget<BaseMediaModule>(find.byType(BaseMediaModule));
      form.onTypeChange!(type);
      form.onTitleChange!('Demo');
      form.onScoreChange!('8');
      form.onStatusChange!(MediaStatus.completed);
      form.onStartedAtChange!('2024-03-01T10:00');
      form.onFinishedAtChange!('2024-03-05T11:00');
      final section = tester.widget<CategoryFieldsModule>(
        find.byType(CategoryFieldsModule),
      );
      section.onCategoryChange!(section.category.copyWith(
        platform: 'PC',
        hoursPlayed: '0',
        durationMinutes: '93',
        isAnime: true,
        currentVolume: '0',
        studio: 'Demo studio',
        network: 'Demo network',
        author: 'Writer',
        seasons: const [
          SeasonDraft(seasonNumber: '1', title: 'Season', totalEpisodes: '20'),
        ],
      ));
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
      expect(body['startedAt'], DateTime(2024, 3, 1, 10).toUtc().toIso8601String());
      expect(body['finishedAt'], DateTime(2024, 3, 5, 11).toUtc().toIso8601String());
      expect(jsonDecode(body['quotesJson'] as String), [
        {
          'id': 'quote',
          'text': 'Example',
          'pageOrContext': 'p. 10',
          'createdAt': '2024-03-02T10:00:00Z',
        },
      ]);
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
}
