import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/filter-and-sort/filter_bar.dart';
import 'package:tsundoku_flutter/features/update-progress/progress_controller.dart';
import 'package:tsundoku_flutter/features/update-progress/status_promotion_toast.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/views/category_model.dart';

class _StubAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode({'ok': true}),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  test('sortMediaItems Schwartzian transform preserves multi-rule order and stability', () {
    final items = <MediaItem>[
      MediaItem.fromJson({
        'id': '1',
        'type': 'book',
        'title': 'beta',
        'status': 2,
        'score': 8,
        'createdAt': '2026-01-01T00:00:00Z',
        'finishedAt': '2026-02-01T00:00:00Z',
      }),
      MediaItem.fromJson({
        'id': '2',
        'type': 'book',
        'title': 'Alpha',
        'status': 2,
        'score': 8,
        'createdAt': '2026-01-02T00:00:00Z',
        'finishedAt': '2026-02-01T00:00:00Z',
      }),
      MediaItem.fromJson({
        'id': '3',
        'type': 'book',
        'title': 'Gamma',
        'status': 2,
        'score': 9,
        'createdAt': '2026-01-03T00:00:00Z',
      }),
    ];

    final sorted = sortMediaItems(items, [
      SortRule(
        criterion: SortCriterion.userRating,
        direction: SortOrder.desc,
        enabled: true,
      ),
      SortRule(
        criterion: SortCriterion.title,
        direction: SortOrder.asc,
        enabled: true,
      ),
    ]);

    expect(sorted.map((e) => e.id).toList(), ['3', '2', '1']);
  });

  test('CardProgressState promotion passes stepped progress and propagates rollback status', () {
    final dio = Dio()
      ..options.baseUrl = 'http://127.0.0.1:5150'
      ..httpClientAdapter = _StubAdapter();
    final api = TsundokuApi(dio);
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);

    var current = MediaItem.fromJson({
      'id': 'b1',
      'type': 'book',
      'title': 'Book 1',
      'status': 0,
      'createdAt': '2026-01-01T00:00:00Z',
      'currentPage': 0,
      'totalPages': 100,
    });

    final observedStatusEvents = <(int progress, MediaStatus status)>[];
    StatusPromotionToastSpec? capturedSpec;

    final ctrl = CardProgressState(
      CardProgressOptions(
        getItem: () => current,
        getOnProgress: () => (id, p) async {},
        getOnProgressCommitted: () => () {},
        getOnStatusChange: () => (item, status) {
          current = item;
          observedStatusEvents.add((item.currentPage ?? 0, status));
        },
        showPromotionToast: (spec) => capturedSpec = spec,
        ref: container,
        delayOverride: const Duration(milliseconds: 50),
      ),
    );

    ctrl.step(1);
    expect(observedStatusEvents, [(1, MediaStatus.inProgress)]);
    expect(ctrl.value, 1);

    // Undo should revert status back to Planned AND notify parent immediately.
    capturedSpec?.undo();
    expect(observedStatusEvents.last, (0, MediaStatus.planned));
    expect(ctrl.value, 0);
  });

  testWidgets(
    'TsundokuModal closes on Escape when closable and ignores Escape when not closable',
    (tester) async {
      var closed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TsundokuModal(
              isOpen: true,
              closable: true,
              onClose: () => closed++,
              child: const Text('modal-body'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(closed, 1);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TsundokuModal(
              isOpen: true,
              closable: false,
              onClose: () => closed++,
              child: const Text('modal-body'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(closed, 1);
    },
  );

  testWidgets(
    'FilterBar search clear button appears on input and immediately invokes onSearchChange empty',
    (tester) async {
      final searches = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 1200,
                child: FilterBar(
                  status: const StatusFilter.all(),
                  search: '',
                  onStatusChange: (_) {},
                  onSortPrioritiesChange: (_) {},
                  onSearchChange: searches.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byIcon(LucideIcons.x), findsNothing);
      await tester.enterText(find.byType(EditableText), 'chainsaw');
      await tester.pump();

      final clearFinder = find.byIcon(LucideIcons.x);
      expect(clearFinder, findsOneWidget);
      await tester.tap(clearFinder);
      await tester.pump();

      // Instant clear must fire without waiting for the 300ms debounce timer.
      expect(searches, ['']);
    },
  );
}
