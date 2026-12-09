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
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

Map<String, dynamic> _media(
  String id,
  String title, {
  String type = 'book',
  String? franchise,
  int? order,
}) => {
  'id': id,
  'title': title,
  'type': type,
  'status': 0,
  'createdAt': '2026-01-01T00:00:00Z',
  'franchiseId': franchise,
  'franchiseName': franchise == null ? null : 'Existing cycle',
  'franchiseOrder': order,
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
  final requests = <RequestOptions>[];

  _LibraryAdapter(this.library);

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
    expect(adapter.requests.length, 2);
    await tester.tap(find.text('Volume 2'));
    await tester.tap(find.text('Volume 3'));
    await tester.enterText(
      find.widgetWithText(TsundokuTextField, 'Group title'),
      'New cycle',
    );
    await tester.tap(find.text('Create group'));
    await tester.pumpAndSettle();

    expect(result, 'new-group');
    expect(adapter.requests.last.method, 'POST');
    expect(adapter.requests.last.data, {
      'mediaItemIds': ['first', 'second', 'third'],
      'title': 'New cycle',
    });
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
