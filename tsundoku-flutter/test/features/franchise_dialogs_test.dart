import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/franchises/franchise_dialogs.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/franchises.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

Map<String, dynamic> _media(
  String id,
  String title, {
  String type = 'book',
  String? franchise,
  int? order,
  String? externalId,
  String? externalSource,
  int? releaseYear,
}) => {
  'id': id,
  'title': title,
  'type': type,
  'status': 0,
  'createdAt': '2026-01-01T00:00:00Z',
  'franchiseId': franchise,
  'franchiseName': franchise == null ? null : 'Existing cycle',
  'franchiseOrder': order,
  'externalId': externalId,
  'externalSource': externalSource,
  'releaseYear': releaseYear,
};

FranchiseDetails _details(int memberCount) => FranchiseDetails.fromJson({
  'summary': {
    'franchiseId': 'group',
    'title': 'Existing cycle',
    'mediaType': 'book',
    'memberCount': memberCount,
  },
  'progress': <String, dynamic>{},
  'members': [
    for (var i = 1; i <= memberCount; i++)
      _media('$i', 'Volume $i', franchise: 'group', order: i),
  ],
});

class _LibraryAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> library;
  final Map<String, dynamic>? detail;
  final requests = <RequestOptions>[];

  _LibraryAdapter(this.library, {this.detail});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.path == '/api/media') {
      final offset = options.queryParameters['offset'] as int? ?? 0;
      final limit = options.queryParameters['limit'] as int? ?? 500;
      return ResponseBody.fromString(
        jsonEncode(library.skip(offset).take(limit).toList()),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
          'x-total-count': [library.length.toString()],
        },
      );
    }
    if (options.method == 'GET' && options.path.startsWith('/api/media/')) {
      return ResponseBody.fromString(
        jsonEncode(detail ?? {'error': 'Missing detail'}),
        detail == null ? 404 : 200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    return ResponseBody.fromString(
      options.method == 'POST' ? '{"id":"new-group"}' : '',
      options.method == 'POST' ? 201 : 204,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _open(
  WidgetTester tester,
  _LibraryAdapter adapter,
  Future<void> Function(BuildContext) open,
) async {
  final dio = Dio()
    ..httpClientAdapter = adapter
    ..transformer = FusedTransformer.sync();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(TsundokuApi(dio)),
        tProvider.overrideWithValue(translationsFor(Locale.en)),
      ],
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => open(context),
                child: const Text('Open picker'),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open picker'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'group picker restores per-title drafts after backdrop and close',
    (tester) async {
      final article = _media('first', 'Volume 1');
      final other = _media('other', 'Another book');
      final adapter = _LibraryAdapter([
        article,
        other,
        _media('second', 'Volume 2'),
        _media('grouped', 'Grouped volume', franchise: 'existing'),
      ]);
      var anchor = article;
      String? result;
      await _open(tester, adapter, (context) async {
        result = await showManualFranchiseDialog(
          context,
          MediaItem.fromJson(anchor),
        );
      });

      final title = find.text('Group library items');
      final close = find.byTooltip('Close');
      expect(ModalRoute.of(tester.element(title))!.barrierDismissible, isTrue);
      expect(find.text('Cancel'), findsNothing);
      expect(
        find.descendant(of: close, matching: find.byIcon(LucideIcons.x)),
        findsOneWidget,
      );
      expect(tester.getRect(close).right, lessThan(tester.getRect(title).left));
      expect(
        tester.getCenter(close).dy,
        closeTo(tester.getCenter(title).dy, 3),
      );

      final segmented = find.byType(SegmentedButton<bool>);
      final theme = TsundokuTheme.of(tester.element(segmented));
      expect(tester.widget<SegmentedButton<bool>>(segmented).style, isNull);
      final style = Theme.of(tester.element(segmented))
          .segmentedButtonTheme
          .style!;
      expect(
        style.foregroundColor!.resolve({WidgetState.selected}),
        theme.textPrimary,
      );
      expect(style.foregroundColor!.resolve({}), theme.textMuted);
      expect(
        style.backgroundColor!.resolve({WidgetState.selected}),
        isNot(style.backgroundColor!.resolve({})),
      );
      Color? tabColor(String label) =>
          DefaultTextStyle.of(tester.element(find.text(label))).style.color;
      expect(tabColor('New group'), theme.textPrimary);
      expect(tabColor('Existing group'), theme.textMuted);

      Finder input(String label) =>
          find.widgetWithText(TsundokuTextField, label);
      String value(String label) =>
          tester.widget<TsundokuTextField>(input(label)).controller!.text;
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Volume 2'));
      await tester.enterText(input('Group title'), 'My collection');
      await tester.enterText(input('Search library titles'), 'Volume');
      await tap(find.text('Existing group'));
      expect(tabColor('New group'), theme.textMuted);
      expect(tabColor('Existing group'), theme.textPrimary);
      await tester.enterText(input('Search groups'), 'Existing');
      await tap(find.text('Existing cycle'));

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(title, findsNothing);
      expect(result, isNull);
      expect(
        adapter.requests.every((request) => request.method == 'GET'),
        isTrue,
      );

      await tap(find.text('Open picker'));
      expect(tester.widget<SegmentedButton<bool>>(segmented).selected, {true});
      expect(value('Search groups'), 'Existing');
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Existing cycle'))
            .selected,
        isTrue,
      );
      await tap(find.text('New group'));
      expect(value('Group title'), 'My collection');
      expect(value('Search library titles'), 'Volume');
      expect(find.widgetWithText(InputChip, 'Volume 2'), findsOneWidget);
      await tap(close);
      expect(title, findsNothing);

      anchor = other;
      await tap(find.text('Open picker'));
      expect(value('Group title'), isEmpty);
      expect(value('Search library titles'), isEmpty);
      expect(find.widgetWithText(InputChip, 'Volume 2'), findsNothing);
      await tap(close);

      anchor = article;
      await tap(find.text('Open picker'));
      expect(tester.widget<SegmentedButton<bool>>(segmented).selected, {false});
      expect(value('Group title'), 'My collection');
      await tap(find.text('Existing group'));
      expect(value('Search groups'), 'Existing');
      await tap(find.text('Add to group'));
      expect(result, 'existing');
      await tap(find.text('Open picker'));
      expect(tester.widget<SegmentedButton<bool>>(segmented).selected, {false});
      expect(value('Group title'), isEmpty);
      expect(value('Search library titles'), isEmpty);
      expect(find.widgetWithText(InputChip, 'Volume 2'), findsNothing);
    },
  );

  testWidgets('creates a group with ungrouped peers from later pages', (
    tester,
  ) async {
    final article = _media('first', 'Volume 1');
    final adapter = _LibraryAdapter([
      article,
      _media('grouped', 'Grouped volume', franchise: 'existing'),
      for (var i = 0; i < 498; i++)
        _media('movie-$i', 'Movie $i', type: 'movie'),
      _media('second', 'Volume 2'),
      _media('third', 'Volume 3'),
    ]);
    String? result;
    await _open(tester, adapter, (context) async {
      result = await showManualFranchiseDialog(
        context,
        MediaItem.fromJson(article),
      );
    });

    expect(find.text('Volume 2'), findsOneWidget);
    expect(find.text('Grouped volume'), findsNothing);
    expect(find.text('Movie 0'), findsNothing);
    expect(adapter.requests.where((r) => r.path == '/api/media').length, 2);
    await tester.tap(find.text('Volume 2'));
    await tester.pump();
    await tester.tap(find.text('Volume 3'));
    await tester.enterText(
      find.widgetWithText(TsundokuTextField, 'Group title'),
      'New cycle',
    );
    await tester.tap(find.text('Create group (3)'));
    await tester.pumpAndSettle();

    expect(result, 'new-group');
    expect(adapter.requests.last.method, 'POST');
    expect(adapter.requests.last.data, {
      'mediaItemIds': ['first', 'second', 'third'],
      'title': 'New cycle',
    });
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    expect(find.text('Create group (1)'), findsOneWidget);
    expect(find.text('New cycle'), findsNothing);
  });

  testWidgets('ranks cached and whole-word matches above other titles', (
    tester,
  ) async {
    final article = _media('first', 'Hollow Knight', type: 'game');
    final adapter = _LibraryAdapter(
      [
        article,
        _media('outside', 'Other game', type: 'game'),
        _media('false-prefix', 'Hollow Knights', type: 'game'),
        _media(
          'sequel',
          'Hollow Knight: Silksong',
          type: 'game',
          releaseYear: 2025,
        ),
        _media(
          'cached',
          'Cached related title',
          type: 'game',
          externalSource: 'rawg',
          externalId: '23',
        ),
        _media('legacy', 'Legacy cached title', type: 'game'),
      ],
      detail: {
        ...article,
        'relatedMediaJson': jsonEncode([
          {
            'relationType': 'GAME_SERIES',
            'media': {'externalSource': 'rawg', 'externalId': '23'},
          },
          {'RelationType': 'SEQUEL', 'Title': 'Legacy cached title'},
        ]),
      },
    );
    await _open(tester, adapter, (context) async {
      await showManualFranchiseDialog(context, MediaItem.fromJson(article));
    });

    double position(String text) => tester.getTopLeft(find.text(text)).dy;

    expect(
      position('Recommended matches'),
      lessThan(position('Cached related title')),
    );
    expect(
      position('Cached related title'),
      lessThan(position('Hollow Knight: Silksong')),
    );
    expect(
      position('Legacy cached title'),
      lessThan(position('Hollow Knight: Silksong')),
    );
    expect(
      position('Hollow Knight: Silksong'),
      lessThan(position('All titles')),
    );
    expect(find.textContaining('2025'), findsOneWidget);

    final search = find.widgetWithText(
      TsundokuTextField,
      'Search library titles',
    );
    await tester.enterText(search, 'Hollow Knights');
    await tester.pumpAndSettle();
    expect(find.text('Recommended matches'), findsNothing);
    expect(find.text('Hollow Knights'), findsWidgets);
  });

  testWidgets('auto-fills the whole-word base until title is edited', (
    tester,
  ) async {
    final article = _media('first', 'Hollow Knight: Original', type: 'game');
    final adapter = _LibraryAdapter([
      article,
      _media('sequel', 'Hollow Knight: Silksong', type: 'game'),
      _media('third', 'Hollow Knight: Epilogue', type: 'game'),
    ]);
    await _open(tester, adapter, (context) async {
      await showManualFranchiseDialog(context, MediaItem.fromJson(article));
    });

    final titleField = find.byType(TsundokuTextField).first;
    String title() =>
        tester.widget<TsundokuTextField>(titleField).controller!.text;

    await tester.tap(find.text('Hollow Knight: Silksong'));
    await tester.pumpAndSettle();
    expect(title(), 'Hollow Knight');
    expect(find.text('Create group (2)'), findsOneWidget);
    await tester.enterText(titleField, 'My collection');
    await tester.tap(find.text('Hollow Knight: Epilogue'));
    await tester.pumpAndSettle();
    expect(find.text('Create group (3)'), findsOneWidget);
    expect(title(), 'My collection');

    final chip = find.widgetWithText(InputChip, 'Hollow Knight: Silksong');
    await tester.tap(
      find.descendant(of: chip, matching: find.byTooltip('Remove from group')),
    );
    await tester.pumpAndSettle();
    expect(chip, findsNothing);
    expect(find.text('Create group (2)'), findsOneWidget);
    expect(title(), 'My collection');
  });

  testWidgets('adds to an existing same-category group', (tester) async {
    final article = _media('item', 'Volume 3');
    final adapter = _LibraryAdapter([
      article,
      _media('member', 'Volume 1', franchise: 'group'),
      _media('member-2', 'Volume 2', franchise: 'group'),
      _media('other', 'Film', type: 'movie', franchise: 'other-group'),
    ]);
    String? result;
    await _open(tester, adapter, (context) async {
      result = await showManualFranchiseDialog(
        context,
        MediaItem.fromJson(article),
      );
    });

    await tester.tap(find.text('Existing group'));
    await tester.pumpAndSettle();
    expect(find.text('Existing cycle'), findsOneWidget);
    await tester.tap(find.text('Existing cycle'));
    await tester.pump();
    await tester.tap(find.text('Add to group'));
    await tester.pumpAndSettle();

    expect(result, 'group');
    expect(adapter.requests.last.method, 'PUT');
    expect(adapter.requests.last.path, '/api/franchises/group');
    expect(adapter.requests.last.data, {
      'addMemberIds': ['item'],
    });
  });

  testWidgets('saves renamed, reordered and edited membership together', (
    tester,
  ) async {
    final adapter = _LibraryAdapter([
      _media('four', 'Volume 4'),
      _media('film', 'Film', type: 'movie'),
    ]);
    var changed = false;
    await _open(tester, adapter, (context) async {
      changed = await showEditFranchiseDialog(context, _details(3));
    });

    final handle = find.byIcon(LucideIcons.gripVertical).last;
    final start = tester.getCenter(handle);
    final firstRow = find.widgetWithText(ListTile, 'Volume 1');
    final lastRow = find.widgetWithText(ListTile, 'Volume 3');
    final top = tester.getTopLeft(firstRow).dy;
    final handleOffset = start.dy - tester.getTopLeft(lastRow).dy;
    final drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(0, -30));
    await tester.pump();
    await drag.moveTo(Offset(start.dx, top + handleOffset + 8));
    await tester.pump(const Duration(milliseconds: 350));
    await drag.up();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove from group').last);
    await tester.tap(find.text('Add members'));
    await tester.pumpAndSettle();
    expect(find.text('Film'), findsNothing);
    await tester.tap(find.text('Volume 4'));
    await tester.pump();
    final pickerRoute = ModalRoute.of(tester.element(find.text('Volume 4')));
    expect(pickerRoute!.barrierDismissible, isTrue);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Volume 4'), findsNothing);
    await tester.tap(find.text('Add members'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volume 4'));
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TsundokuTextField), 'Renamed');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(changed, isTrue);
    expect(adapter.requests.last.data, {
      'customTitle': 'Renamed',
      'memberIds': ['3', '1', 'four'],
      'removeMemberIds': ['2'],
      'addMemberIds': ['four'],
    });
  });

  testWidgets('restores a removed slot without losing other draft edits', (
    tester,
  ) async {
    final adapter = _LibraryAdapter([]);
    await _open(tester, adapter, (context) async {
      await showEditFranchiseDialog(context, _details(3));
    });
    await tester.enterText(find.byType(TsundokuTextField), 'Renamed');
    await tester.tap(find.byTooltip('Remove from group').at(1));
    await tester.pumpAndSettle();
    expect(find.text('Removed from group'), findsOneWidget);
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorderItem!(2, 0);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove from group').last);
    await tester.pumpAndSettle();
    expect(find.text('Ungroup'), findsOneWidget);
    await tester.tap(find.text('Restore').first);
    await tester.pumpAndSettle();
    expect(find.text('Ungroup'), findsNothing);
    expect(adapter.requests, isEmpty);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(adapter.requests.single.data, {
      'customTitle': 'Renamed',
      'memberIds': ['3', '2'],
      'removeMemberIds': ['1'],
    });
  });

  testWidgets('offers explicit ungroup after removing down to one member', (
    tester,
  ) async {
    final adapter = _LibraryAdapter([]);
    var ungrouped = false;
    var changed = true;
    await _open(tester, adapter, (context) async {
      changed = await showEditFranchiseDialog(
        context,
        _details(2),
        onUngrouped: () => ungrouped = true,
      );
    });

    await tester.tap(find.byTooltip('Remove from group').last);
    await tester.pumpAndSettle();
    expect(find.text('Ungroup'), findsOneWidget);
    expect(adapter.requests, isEmpty);
    await tester.tap(find.text('Ungroup'));
    await tester.pumpAndSettle();

    expect(changed, isFalse);
    expect(ungrouped, isTrue);
    expect(adapter.requests.single.method, 'DELETE');
  });
}
