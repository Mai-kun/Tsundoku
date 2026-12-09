import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/views/franchise_group_detail_view.dart';

class _GroupAdapter implements HttpClientAdapter {
  _GroupAdapter({this.includeStaff = true, this.hollowKnight = false});

  final bool includeStaff;
  final bool hollowKnight;
  final requests = <RequestOptions>[];
  final recommendations = ['book-3', 'book-4'];
  int progress = 30;
  String primary = 'book-1';

  String get _groupTitle =>
      hollowKnight ? 'Hollow Knight' : 'Collected stories';
  String get _firstTitle => hollowKnight ? 'Hollow Knight' : 'First book';
  String get _secondTitle =>
      hollowKnight ? 'Hollow Knight: Silksong' : 'Second book';
  String get _mediaType => hollowKnight ? 'game' : 'book';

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
      'title': _groupTitle,
      'mediaType': _mediaType,
      'memberCount': 2,
      'primaryCoverMediaId': primary,
      'completionStatus': 1,
      'releaseStatus': 'RELEASING',
      if (!hollowKnight) 'totalPages': 250,
      'sumCurrent': hollowKnight ? 123 : 100 + progress,
      'genres': [hollowKnight ? 'adventure' : 'fantasy'],
      'authors': ['An Author'],
    },
    'pooledCovers': [
      {
        'mediaId': 'book-1',
        'title': _firstTitle,
        'coverUrl': 'https://example.invalid/first.jpg',
      },
      {
        'mediaId': 'book-2',
        'title': _secondTitle,
        'coverUrl': 'https://example.invalid/second.jpg',
      },
    ],
    'synopses': [
      {
        'mediaId': 'book-1',
        'title': _firstTitle,
        'orderIndex': 1,
        'synopsis': 'First synopsis',
      },
      {
        'mediaId': 'book-2',
        'title': _secondTitle,
        'orderIndex': 2,
        'synopsis': 'Second synopsis',
      },
    ],
    'memberProgress': [
      {
        'mediaId': 'book-1',
        'title': _firstTitle,
        'orderIndex': 1,
        'completionStatus': 2,
        'currentProgress': hollowKnight ? 64 : 100,
        'totalProgress': hollowKnight ? 0 : 100,
      },
      {
        'mediaId': 'book-2',
        'title': _secondTitle,
        'orderIndex': 2,
        'completionStatus': 1,
        'currentProgress': hollowKnight ? 59 : progress,
        'totalProgress': hollowKnight ? 0 : 150,
      },
    ],
    'progress': {
      'completedMembers': 1,
      'totalMembers': 2,
      'sumCurrent': hollowKnight ? 123 : 100 + progress,
      'sumTotal': hollowKnight ? 0 : 250,
      'totalTimeMinutes': hollowKnight ? 7380 : 205,
    },
    'members': [
      {
        'id': 'book-1',
        'type': _mediaType,
        'title': _firstTitle,
        'status': 2,
        'createdAt': '2026-01-01T00:00:00Z',
        'franchiseId': 'group-1',
      },
      {
        'id': 'book-2',
        'type': _mediaType,
        'title': _secondTitle,
        'status': 1,
        'createdAt': '2026-01-01T00:00:00Z',
        'franchiseId': 'group-1',
      },
    ],
    if (includeStaff)
      'staff': [
        {'name': 'An Author', 'role': 'Writer'},
        {
          'name': 'An Artist',
          'role': 'Illustrator',
          'imageUrl': 'https://example.invalid/default.jpg',
        },
        {'name': 'An Editor', 'role': 'Editor'},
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
  Size size = const Size(1440, 1300),
}) async {
  tester.view.physicalSize = size;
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
        theme: buildTsundokuTheme(),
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
  testWidgets('uses the MediaDetail tabs and two compact desktop columns', (
    tester,
  ) async {
    await _pumpGroup(
      tester,
      _GroupAdapter(hollowKnight: true),
      size: const Size(1440, 850),
    );

    final sidebar = find.byKey(const ValueKey('franchise-detail-sidebar'));
    final content = find.byKey(const ValueKey('franchise-detail-content'));
    expect(tester.getSize(sidebar).width, 288);
    expect(
      tester.getTopLeft(content).dx,
      greaterThan(tester.getTopRight(sidebar).dx),
    );
    final main = find.byKey(const ValueKey('franchise-overview-main'));
    final aside = find.byKey(const ValueKey('franchise-overview-aside'));
    expect(tester.getTopLeft(main).dy, tester.getTopLeft(aside).dy);
    expect(
      tester.getTopLeft(aside).dx,
      greaterThan(tester.getTopRight(main).dx),
    );
    expect(tester.getSize(aside).width, 400);
    expect(find.text('2 parts'), findsOneWidget);
    expect(find.text('Hollow Knight: Silksong'), findsWidgets);
    expect(find.descendant(of: sidebar, matching: find.text('123 hours')), findsOneWidget);
    expect(find.descendant(of: content, matching: find.text('123 hours')), findsOneWidget);
    expect(find.text('123 hours · 7,380 min'), findsOneWidget);

    final tabs = find.byType(TabBar);
    expect(
      tester.widget<TabBar>(tabs).indicatorSize,
      TabBarIndicatorSize.label,
    );
    final tabLabels = [
      for (final label in ['Overview', 'Gallery', 'Related', 'Recommendations'])
        find.descendant(of: tabs, matching: find.text(label)),
    ];
    expect(tabLabels.map((tab) => tester.getCenter(tab).dy).toSet().length, 1);
    expect(
      tester.getCenter(tabLabels.last).dx,
      greaterThan(tester.getCenter(tabLabels.first).dx),
    );
    expect(
      tester.getTopLeft(tabs).dy,
      greaterThan(tester.getBottomLeft(find.text('Second synopsis')).dy),
    );
    expect(find.text('YOUR HISTORY'), findsOneWidget);
    expect(find.text('ACTIONS'), findsOneWidget);
    expect(find.text('CHARACTERISTICS'), findsOneWidget);

    final actions = find.byKey(const ValueKey('franchise-group-actions'));
    final buttons = find.descendant(
      of: actions,
      matching: find.byType(TsundokuButton),
    );
    expect(buttons, findsNWidgets(2));
    expect(
      tester.getSize(buttons.first).width,
      lessThan(tester.getSize(sidebar).width - 30),
    );

    final grid = find.byKey(const ValueKey('franchise-staff-grid'));
    final author = find.descendant(of: grid, matching: find.text('An Author'));
    final artist = find.descendant(of: grid, matching: find.text('An Artist'));
    final editor = find.descendant(of: grid, matching: find.text('An Editor'));
    expect(author, findsOneWidget);
    expect(tester.getTopLeft(author).dy, tester.getTopLeft(artist).dy);
    expect(
      tester.getTopLeft(artist).dx,
      greaterThan(tester.getTopLeft(author).dx),
    );
    expect(tester.getTopLeft(editor).dx, tester.getTopLeft(author).dx);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is TsundokuImage &&
            (widget.src?.contains('default.jpg') ?? false),
      ),
      findsNothing,
    );

    final sidebarTop = tester.getTopLeft(sidebar).dy;
    final contentTop = tester.getTopLeft(content);
    await tester.dragFrom(
      contentTop + const Offset(300, 450),
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(sidebar).dy, sidebarTop);
    expect(tester.getTopLeft(content).dy, lessThan(contentTop.dy));
  });

  testWidgets('stacks narrow detail and keeps a lone author left aligned', (
    tester,
  ) async {
    await _pumpGroup(
      tester,
      _GroupAdapter(includeStaff: false),
      size: const Size(700, 1300),
    );
    final sidebar = find.byKey(const ValueKey('franchise-detail-sidebar'));
    final content = find.byKey(const ValueKey('franchise-detail-content'));
    expect(tester.getTopLeft(content).dx, tester.getTopLeft(sidebar).dx);
    expect(
      tester.getTopLeft(content).dy,
      greaterThan(tester.getTopLeft(sidebar).dy),
    );
    final grid = find.byKey(const ValueKey('franchise-staff-grid'));
    final author = find.descendant(of: grid, matching: find.text('An Author'));
    expect(tester.getTopLeft(author).dx, tester.getTopLeft(grid).dx);
  });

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
      final relatedMembers = find.byKey(
        const ValueKey('franchise-related-members'),
      );
      await tester.tap(
        find.descendant(of: relatedMembers, matching: find.text('First book')),
      );
      expect(opened, 'book-1');

      await tester.tap(find.text('Recommendations'));
      await tester.pumpAndSettle();
      expect(find.text('Candidate book-3'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('franchise-recommendation-items')),
          matching: find.text('First book'),
        ),
        findsNothing,
      );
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
