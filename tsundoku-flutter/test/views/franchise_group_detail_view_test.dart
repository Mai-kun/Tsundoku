import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/views/franchise_group_detail_view.dart';

class _GroupAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final recommendations = ['book-3', 'book-4'];
  int progress = 30;
  String primary = 'book-1';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = options.data;
    if (options.path == '/api/franchises/group-1' && options.method == 'PUT') {
      final values = body is String ? jsonDecode(body) as Map : body as Map;
      primary = values['primaryCoverMediaId'] as String? ?? primary;
      recommendations.removeWhere(
        (id) => (values['addMemberIds'] as List?)?.contains(id) ?? false,
      );
    }
    if (options.path.endsWith('/blacklist')) {
      recommendations.remove(options.path.split('/')[5]);
    }
    if (options.path == '/api/media/book-2/progress') {
      final values = body is String ? jsonDecode(body) as Map : body as Map;
      progress = values['currentProgress'] as int;
    }
    final response = options.path.endsWith('/details') ? details : null;
    return ResponseBody.fromString(
      jsonEncode(response),
      response == null ? 204 : 200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  Map<String, Object?> get details => {
    'summary': {
      'franchiseId': 'group-1',
      'title': 'Collected stories',
      'mediaType': 'book',
      'memberCount': 2,
      'primaryCoverMediaId': primary,
      'completionStatus': 1,
      'releaseStatus': 'RELEASING',
      'totalPages': 250,
      'genres': ['fantasy'],
      'authors': ['An Author'],
    },
    'pooledCovers': [
      {
        'mediaId': 'book-1',
        'title': 'First book',
        'coverUrl': 'https://example.invalid/first.jpg',
      },
      {
        'mediaId': 'book-2',
        'title': 'Second book',
        'coverUrl': 'https://example.invalid/second.jpg',
      },
    ],
    'synopses': [
      {
        'mediaId': 'book-1',
        'title': 'First book',
        'orderIndex': 1,
        'synopsis': 'First synopsis',
      },
      {
        'mediaId': 'book-2',
        'title': 'Second book',
        'orderIndex': 2,
        'synopsis': 'Second synopsis',
      },
    ],
    'memberProgress': [
      {
        'mediaId': 'book-1',
        'title': 'First book',
        'orderIndex': 1,
        'completionStatus': 2,
        'currentProgress': 100,
        'totalProgress': 100,
      },
      {
        'mediaId': 'book-2',
        'title': 'Second book',
        'orderIndex': 2,
        'completionStatus': 1,
        'currentProgress': progress,
        'totalProgress': 150,
      },
    ],
    'progress': {
      'completedMembers': 1,
      'totalMembers': 2,
      'sumCurrent': 100 + progress,
      'sumTotal': 250,
      'totalTimeMinutes': 205,
    },
    'members': [
      {
        'id': 'book-1',
        'type': 'book',
        'title': 'First book',
        'status': 2,
        'createdAt': '2026-01-01T00:00:00Z',
        'franchiseId': 'group-1',
      },
      {
        'id': 'book-2',
        'type': 'book',
        'title': 'Second book',
        'status': 1,
        'createdAt': '2026-01-01T00:00:00Z',
        'franchiseId': 'group-1',
      },
    ],
    'recommendations': [
      for (final id in recommendations)
        {
          'mediaId': id,
          'title': 'Candidate $id',
          'matchConfidence': 95,
          'evidenceSummary': 'Series match',
        },
    ],
  };

  @override
  void close({bool force = false}) {}
}

Future<void> _pumpGroup(
  WidgetTester tester,
  _GroupAdapter adapter, {
  ValueChanged<String>? onOpenMember,
}) async {
  tester.view.physicalSize = const Size(1440, 1300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5000'))
    ..httpClientAdapter = adapter;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(TsundokuApi(dio)),
        tProvider.overrideWithValue(translationsFor(Locale.en)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: FranchiseGroupDetailView(
            franchiseId: 'group-1',
            onBack: () {},
            onLibraryChanged: () {},
            onOpenMember: onOpenMember ?? (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('cover, synopsis accordion, and per-member progress', (
    tester,
  ) async {
    final adapter = _GroupAdapter();
    await _pumpGroup(tester, adapter);
    expect(find.text('Collected stories'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Next cover'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.tap(find.text('Use as group cover'));
    await tester.pumpAndSettle();
    expect(adapter.primary, 'book-2');

    expect(find.text('Second synopsis'), findsOneWidget);
    expect(find.text('First synopsis'), findsNothing);
    final expand = find.text('Expand all');
    await tester.ensureVisible(expand);
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(find.text('First synopsis'), findsOneWidget);
    await tester.tap(find.text('Collapse all'));
    await tester.pumpAndSettle();
    expect(find.text('Second synopsis'), findsNothing);

    expect(
      find.byKey(const ValueKey('franchise-progress-segment-book-1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('franchise-progress-segment-book-2')),
      findsOneWidget,
    );
    expect(find.text('External sources'), findsNothing);
    final increase = find.byTooltip('Increase progress for Second book');
    await tester.ensureVisible(increase);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(adapter.progress, 31);
    expect(find.text('31 / 150'), findsOneWidget);
  });

  testWidgets(
    'Related navigates to members and Recommendations have separate actions',
    (tester) async {
      final adapter = _GroupAdapter();
      String? opened;
      await _pumpGroup(tester, adapter, onOpenMember: (id) => opened = id);
      await tester.tap(find.text('Related'));
      await tester.pumpAndSettle();
      expect(find.text('Candidate book-3'), findsNothing);
      await tester.tap(find.text('First book'));
      expect(opened, 'book-1');

      await tester.tap(find.text('Recommendations'));
      await tester.pumpAndSettle();
      expect(find.text('Candidate book-3'), findsOneWidget);
      expect(find.text('First book'), findsNothing);
      await tester.tap(find.text('Add to franchise').first);
      await tester.pumpAndSettle();
      expect(find.text('Candidate book-3'), findsNothing);
      expect(find.text('Candidate book-4'), findsOneWidget);
      await tester.tap(find.text('Stop suggesting this title'));
      await tester.pumpAndSettle();
      expect(find.text('Candidate book-4'), findsNothing);
    },
  );
}
