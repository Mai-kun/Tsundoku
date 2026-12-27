import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_dialog.dart';
import 'package:tsundoku_flutter/shared/ui/image_lightbox.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/views/franchise_group_detail_view.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_title_block.dart';
import 'package:tsundoku_flutter/widgets/media-card/media_card.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/media_files_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/notes_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/quotes_section.dart';

import '../widgets/media-detail/detail_file_fixture.dart';

class _GroupAdapter implements HttpClientAdapter {
  _GroupAdapter({
    this.includeStaff = true,
    this.hollowKnight = false,
    this.mixedUnits = false,
    this.volumesRead = 0,
    this.volumeSeries = false,
    this.genres,
    this.synopsisCount = 2,
    this.secondSynopsis = 'Second synopsis',
    this.customCover,
  });

  final bool includeStaff;
  final bool hollowKnight;
  final bool mixedUnits;
  final int volumesRead;
  final bool volumeSeries;
  final List<String>? genres;
  final int synopsisCount;
  final String secondSynopsis;
  final requests = <RequestOptions>[];
  final recommendations = ['book-3', 'book-4'];
  bool failDetails = false;
  bool includeGallery = false;
  int progress = 30;
  String primary = 'book-1';
  String? customCover;
  final memberNotes = {'book-2': 'A member note'};
  int bookMinutes = 205;
  final memberQuotes = <String, List<Map<String, dynamic>>>{
    'book-1': [
      {'id': 'quote-1', 'text': 'First quote'},
      {'id': 'quote-2', 'text': 'Second quote'},
    ],
  };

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
      if (values.containsKey('customCoverUrl')) {
        customCover = values['customCoverUrl'] as String?;
      }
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
    if (options.path == '/api/media/book-1' ||
        options.path == '/api/media/book-2') {
      final member = options.path.split('/').last;
      if (options.method == 'PUT') {
        final values = body is String ? jsonDecode(body) as Map : body as Map;
        if (values['notes'] case final String note) memberNotes[member] = note;
        if (values['quotesJson'] case final String raw) {
          memberQuotes[member] = (jsonDecode(raw) as List)
              .cast<Map<String, dynamic>>();
        }
      }
      return ResponseBody.fromString(
        jsonEncode({
          'id': member,
          'title': member == 'book-1' ? _firstTitle : _secondTitle,
          'type': _mediaType,
          'status': 1,
          'notes': memberNotes[member],
          'quotesJson': jsonEncode(memberQuotes[member] ?? []),
          'createdAt': '2026-01-01T00:00:00Z',
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (options.path == '/api/media/book-1/files/file-1/download' &&
        options.method == 'GET') {
      return ResponseBody.fromBytes([2, 4, 8], 200);
    }
    if (failDetails && options.path.endsWith('/details')) {
      return ResponseBody.fromString('', 400);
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
    'customCoverUrl': customCover,
    'summary': {
      'franchiseId': 'group-1',
      'title': _groupTitle,
      'mediaType': _mediaType,
      'memberCount': synopsisCount,
      'primaryCoverMediaId': primary,
      'completionStatus': 1,
      'releaseStatus': 'RELEASING',
      if (!hollowKnight && !volumeSeries) 'totalPages': 250,
      if (volumeSeries) 'totalChapters': 88,
      'sumCurrent': hollowKnight ? 123 : 100 + progress,
      'userRating': 10,
      'genres': genres ?? [hollowKnight ? 'adventure' : 'fantasy'],
      'authors': ['An Author'],
    },
    'userRatingOverride': 10,
    if (includeGallery)
      'gallery': [
        {
          'mediaId': 'book-2',
          'memberTitle': _secondTitle,
          'image': {
            'id': 'art',
            'thumbUrl': '/qa/thumbnail.jpg',
            'originalUrl': '/qa/original.jpg',
            'addedAt': '2026-01-01T00:00:00Z',
          },
        },
      ],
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
        'synopsis': secondSynopsis,
      },
      for (var index = 3; index <= synopsisCount; index++)
        {
          'mediaId': 'book-$index',
          'title': 'Book part $index',
          'orderIndex': index,
          'synopsis': 'Synopsis for book $index',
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
        'progressUnit': hollowKnight ? 'hours' : 'pages',
        'userRating': 9,
        'externalRatings': [
          {'source': 'RAWG', 'rating': 9.2, 'ratedMembers': 1},
        ],
      },
      {
        'mediaId': 'book-2',
        'title': _secondTitle,
        'orderIndex': 2,
        'completionStatus': 1,
        'currentProgress': hollowKnight
            ? 59
            : mixedUnits
            ? volumesRead
            : progress,
        'totalProgress': hollowKnight
            ? 0
            : mixedUnits
            ? 2
            : 150,
        'progressUnit': hollowKnight
            ? 'hours'
            : mixedUnits
            ? 'volumes'
            : 'pages',
        'userRating': 8,
        'externalRatings': [
          {'source': 'RAWG', 'rating': 8.8, 'ratedMembers': 1},
        ],
      },
    ],
    'progress': {
      'completedMembers': 1,
      'totalMembers': 2,
      'sumCurrent': hollowKnight
          ? 123
          : mixedUnits
          ? 100 + volumesRead
          : 100 + progress,
      'sumTotal': hollowKnight
          ? 0
          : mixedUnits
          ? 102
          : 250,
      'totalTimeMinutes': hollowKnight ? 7380 : bookMinutes,
    },
    'members': [
      {
        'id': 'book-1',
        'type': _mediaType,
        'title': _firstTitle,
        'status': 2,
        'createdAt': '2026-01-01T00:00:00Z',
        'franchiseId': 'group-1',
        if (volumeSeries) ...{'totalVolumes': 4, 'externalSource': 'MangaDex'},
      },
      {
        'id': 'book-2',
        'type': _mediaType,
        'title': _secondTitle,
        'status': 1,
        'createdAt': '2026-01-01T00:00:00Z',
        'franchiseId': 'group-1',
        if (volumeSeries) ...{'totalVolumes': 3, 'externalSource': 'mangadex'},
      },
    ],
    'externalRatings': [
      {'source': 'RAWG', 'rating': 9.0, 'ratedMembers': 2},
    ],
    'quotes': [
      for (final entry in memberQuotes.entries)
        for (final quote in entry.value)
          {
            'mediaId': entry.key,
            'memberTitle': entry.key == 'book-1' ? _firstTitle : _secondTitle,
            'quote': quote,
          },
    ],
    'notes': [
      for (final entry in memberNotes.entries)
        if (entry.value.isNotEmpty)
          {
            'mediaId': entry.key,
            'memberTitle': entry.key == 'book-1' ? _firstTitle : _secondTitle,
            'notes': entry.value,
          },
    ],
    'files': [
      {
        'mediaId': 'book-1',
        'memberTitle': _firstTitle,
        'file': {
          'id': 'file-1',
          'fileName': 'manual.pdf',
          'fileSizeBytes': 4100,
          'addedAt': '2026-01-01T00:00:00Z',
        },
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
  double textScale = 1,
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              FranchiseGroupDetailView(
                franchiseId: 'group-1',
                onBack: () {},
                onLibraryChanged: () {},
                onOpenMember: onOpenMember ?? (_) {},
              ),
              if (adapter.includeGallery) const ImageLightbox(),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('download member attachment targets its owner and exact file', (
    tester,
  ) async {
    final platform = DetailFileFixture();
    final adapter = _GroupAdapter();
    await _pumpGroup(tester, adapter);
    final download = find.descendant(
      of: find.byType(DetailFileRow),
      matching: find.byIcon(LucideIcons.download),
    );
    await tester.ensureVisible(download);
    await tester.pumpAndSettle();
    await tester.tap(download);
    await tester.pumpAndSettle();
    final route = adapter.requests
        .where((r) => r.path.contains('/files/'))
        .single;
    expect(route.method, 'GET');
    expect(route.path, '/api/media/book-1/files/file-1/download');
    expect(platform.savedName, 'manual.pdf');
    expect(platform.savedBytes, [2, 4, 8]);
  });

  testWidgets('retry franchise retrieval and open the original gallery image', (
    tester,
  ) async {
    final adapter = _GroupAdapter()
      ..failDetails = true
      ..includeGallery = true;
    final t = translationsFor(Locale.en);
    await _pumpGroup(tester, adapter);
    expect(find.text(t.franchise.loadingFailed), findsOneWidget);
    adapter.failDetails = false;
    await tester.tap(find.text(t.common.retry));
    await tester.pumpAndSettle();
    expect(find.text(t.franchise.loadingFailed), findsNothing);
    expect(
      adapter.requests.where((r) => r.path.endsWith('/details')),
      hasLength(2),
    );
    await tester.tap(find.text(t.detail.tabGallery));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is TsundokuImage && w.src == '/qa/thumbnail.jpg',
      ),
    );
    await tester.pumpAndSettle();
    final viewer = find.descendant(
      of: find.byType(ImageLightbox),
      matching: find.byType(TsundokuImage),
    );
    expect(tester.widget<TsundokuImage>(viewer).imageUrl, '/qa/original.jpg');
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(viewer, findsNothing);
    expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'member text and sources wrap above the next record at double scale',
    (tester) async {
      const body = 'Город за рекой.\n\nThe journey continues between chapters.';
      const context = 'На платформе, перед отправлением. Chapter twelve.';
      final adapter = _GroupAdapter();
      adapter.memberNotes['book-2'] = body;
      adapter.memberNotes['book-1'] = 'Short note.';
      adapter.memberQuotes['book-1']!.first
        ..['text'] = body
        ..['pageOrContext'] = context;
      await _pumpGroup(
        tester,
        adapter,
        size: const Size(390, 920),
        textScale: 2,
      );
      final notes = find.byType(DetailNotesPanel);
      final quotes = find.byType(DetailQuotePanel);
      for (final panel in [notes, quotes]) {
        final content = find.descendant(of: panel, matching: find.text(body));
        final text = tester.widget<Text>(content);
        expect(text.maxLines, isNull);
        expect(text.style?.height, greaterThanOrEqualTo(1.4));
        final divider = find.descendant(
          of: panel,
          matching: find.byType(Divider),
        );
        expect(divider, findsOneWidget);
        final bounds = tester.getRect(content);
        expect(bounds.bottom, lessThan(tester.getCenter(divider).dy));
        expect(bounds.width, greaterThan(tester.getSize(panel).width * .75));
        final delete = find
            .descendant(of: panel, matching: find.byTooltip('Delete'))
            .first;
        expect(tester.getSize(delete), const Size.square(48));
      }
      final reference = find.text('— $context');
      expect(tester.widget<Text>(reference).maxLines, isNull);
      expect(
        tester.getBottomLeft(reference).dy,
        lessThan(tester.getTopLeft(find.text('Second quote')).dy),
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('member deletion always requires a fresh confirmation', (
    tester,
  ) async {
    final adapter = _GroupAdapter();
    await _pumpGroup(tester, adapter);
    final notes = find.byType(DetailNotesPanel);
    final quotes = find.byType(DetailQuotePanel);
    final container = ProviderScope.containerOf(tester.element(notes));
    final dialogs = container.read(confirmDialogProvider.notifier);
    for (final (panel, record) in [(notes, 'note'), (quotes, 'quote')]) {
      final delete = find
          .descendant(of: panel, matching: find.byTooltip('Delete'))
          .first;
      for (final confirm in [false, true]) {
        await tester.ensureVisible(delete);
        await tester.tap(delete);
        await tester.pumpAndSettle();
        final request = container.read(confirmDialogProvider).current!.request;
        expect(request.key, 'delete-franchise-member-$record');
        expect(request.danger, isTrue);
        expect(request.allowRemember, isFalse);
        if (confirm) {
          await dialogs.settle(true, ConfirmRemember.none);
        } else {
          dialogs.cancel();
        }
        await tester.pumpAndSettle();
        expect(
          find.text(record == 'note' ? 'A member note' : 'First quote'),
          confirm ? findsNothing : findsOneWidget,
        );
        expect(find.text('Second quote'), findsOneWidget);
      }
    }
    expect(adapter.memberNotes['book-2'], isEmpty);
    expect(adapter.memberQuotes['book-1']!.single['id'], 'quote-2');
    expect(adapter.requests.where((r) => r.method == 'PUT'), hasLength(2));
  });

  testWidgets('edits and adds franchise member notes inline', (tester) async {
    final adapter = _GroupAdapter();
    await _pumpGroup(tester, adapter);
    final panel = find.byType(DetailNotesPanel);
    final quotes = find.byType(DetailQuotePanel);
    ProviderScope.containerOf(tester.element(panel))
        .read(uiSettingsProvider.notifier)
        .setQuotesNotesSideBySide(true);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(panel).dy, tester.getTopLeft(quotes).dy);
    expect(tester.getSize(panel).height, tester.getSize(quotes).height);
    final editor = find.descendant(of: panel, matching: find.byType(TextField));
    final note = find.text('A member note');
    await tester.ensureVisible(note);
    await tester.tap(note);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(editor).controller?.text, 'A member note');
    expect(tester.getSize(panel).height, tester.getSize(quotes).height);
    expect(find.byType(Dialog), findsNothing);
    const updatedNote = 'Updated member note\n\nСравнить с первой главой.';
    await tester.enterText(editor, updatedNote);
    await tester.pump();
    await tester.tap(
      find.descendant(of: panel, matching: find.byTooltip('Save')),
    );
    await tester.pumpAndSettle();
    expect(adapter.memberNotes['book-2'], updatedNote);
    expect(find.text(updatedNote), findsOneWidget);

    await tester.tap(
      find.descendant(of: panel, matching: find.byTooltip('Add')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: panel, matching: find.text('First book')),
      findsOneWidget,
    );
    await tester.enterText(editor, 'A note for the first book');
    await tester.pump();
    await tester.tap(
      find.descendant(of: panel, matching: find.byTooltip('Save')),
    );
    await tester.pumpAndSettle();
    expect(adapter.memberNotes['book-1'], 'A note for the first book');
    expect(find.text('A note for the first book'), findsOneWidget);
    expect(editor, findsNothing);
  });

  testWidgets('adds and edits franchise member quotes in the split card', (
    tester,
  ) async {
    final adapter = _GroupAdapter();
    await _pumpGroup(tester, adapter);
    final panel = find.byType(DetailQuotePanel);
    final notes = find.byType(DetailNotesPanel);
    ProviderScope.containerOf(tester.element(panel))
        .read(uiSettingsProvider.notifier)
        .setQuotesNotesSideBySide(true);
    await tester.pumpAndSettle();

    Finder inQuotes(Finder matching) =>
        find.descendant(of: panel, matching: matching);
    final add = inQuotes(find.byTooltip('Add quote'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(tester.getSize(panel).height, tester.getSize(notes).height);
    final choose = inQuotes(find.byType(TsundokuSelect<String>));
    await tester.ensureVisible(choose);
    await tester.tap(choose);
    await tester.pumpAndSettle();
    final secondMember = find.descendant(
      of: choose,
      matching: find.text('Second book'),
    );
    expect(secondMember, findsOneWidget);
    await tester.tap(secondMember);
    await tester.pumpAndSettle();
    expect(secondMember, findsOneWidget);

    final editors = inQuotes(find.byType(TextField));
    final save = inQuotes(find.byTooltip('Save quote'));
    final cancel = inQuotes(find.byTooltip('Cancel'));
    expect(
      find.descendant(of: save, matching: find.byIcon(LucideIcons.check)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cancel, matching: find.byIcon(LucideIcons.x)),
      findsOneWidget,
    );
    await tester.enterText(editors.first, 'New franchise quote');
    await tester.enterText(editors.last, 'p. 7');
    await tester.pump();
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final created = adapter.memberQuotes['book-2']!.single;
    expect(created['text'], 'New franchise quote');
    expect(created['pageOrContext'], 'p. 7');
    expect(adapter.memberQuotes['book-1'], hasLength(2));
    expect(editors, findsNothing);

    final newCard = find.byWidgetPredicate(
      (widget) =>
          widget is DetailQuoteCard &&
          widget.quote.text == 'New franchise quote',
    );
    final edit = find.descendant(of: newCard, matching: find.byTooltip('Edit'));
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(
      tester.widget<TextField>(editors.first).controller?.text,
      'New franchise quote',
    );
    await tester.enterText(editors.first, 'Updated franchise quote');
    await tester.pump();
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    final updated = adapter.memberQuotes['book-2']!.single;
    expect(updated['id'], created['id']);
    expect(updated['text'], 'Updated franchise quote');
    expect(updated['pageOrContext'], 'p. 7');
    expect(
      adapter.requests.where(
        (r) => r.method == 'PUT' && r.path == '/api/media/book-2',
      ),
      hasLength(2),
    );
  });

  testWidgets('shows all twelve franchise genres without a toggle', (
    tester,
  ) async {
    const genres = [
      'action',
      'adventure',
      'comedy',
      'crime',
      'drama',
      'historical',
      'horror',
      'mecha',
      'music',
      'romance',
      'school',
      'sports',
    ];
    await _pumpGroup(tester, _GroupAdapter(genres: genres));

    final panel = find.byKey(const ValueKey('franchise-hero-characteristics'));
    final t = translationsFor(Locale.en);
    for (final genre in genres) {
      expect(
        find.descendant(
          of: panel,
          matching: find.text(t.genres.genres[genre]!),
        ),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(of: panel, matching: find.byType(IconButton)),
      findsNothing,
    );
  });

  testWidgets(
    'pairs the franchise metadata and derives volumes and sources from members',
    (tester) async {
      await _pumpGroup(tester, _GroupAdapter(volumeSeries: true));

      final panel = find.byKey(
        const ValueKey('franchise-hero-characteristics'),
      );
      final t = translationsFor(Locale.en);
      Finder fact(String label) =>
          find.descendant(of: panel, matching: find.text(label));

      final first = tester.getTopLeft(fact(t.detail.formatLabel));
      var previousRow = double.negativeInfinity;
      for (final (leftLabel, rightLabel) in [
        (t.detail.formatLabel, t.franchise.releaseStatus),
        (t.franchise.startedAt, t.franchise.completedAt),
        (t.detail.volumesLabel, t.detail.chaptersLabel),
        (t.franchise.authors, t.detail.source),
      ]) {
        final left = tester.getTopLeft(fact(leftLabel));
        final right = tester.getTopLeft(fact(rightLabel));
        expect(right.dy, left.dy);
        expect(left.dx, first.dx);
        expect(right.dx, greaterThan(left.dx));
        expect(left.dy, greaterThan(previousRow));
        previousRow = left.dy;
      }
      expect(fact('7'), findsOneWidget);
      expect(fact('88'), findsOneWidget);
      expect(fact('MangaDex'), findsOneWidget);
    },
  );

  testWidgets(
    'top-aligns content-sized franchise panels and pins wide sidebar actions',
    (tester) async {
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
      expect(
        tester.getSize(main).width / tester.getSize(aside).width,
        closeTo(62 / 38, .01),
      );
      final hero = find.byKey(const ValueKey('franchise-hero-primary'));
      final characteristics = find.byKey(
        const ValueKey('franchise-hero-characteristics'),
      );
      expect(tester.getTopLeft(characteristics).dy, tester.getTopLeft(hero).dy);
      // The short synopsis must end without padding it to the facts column.
      expect(
        tester.getBottomLeft(hero).dy,
        lessThan(tester.getBottomLeft(characteristics).dy),
      );
      expect(
        tester.getTopLeft(characteristics).dx,
        greaterThan(tester.getTopRight(hero).dx),
      );
      expect(
        tester.getSize(hero).width / tester.getSize(characteristics).width,
        closeTo(3 / 2, .01),
      );
      final t = translationsFor(Locale.en);
      Finder fact(String label) =>
          find.descendant(of: characteristics, matching: find.text(label));
      final title = find.descendant(
        of: hero,
        matching: find.text('Hollow Knight'),
      );
      final titleOrigin = tester.getTopLeft(title) - tester.getTopLeft(hero);
      final factsOrigin =
          tester.getTopLeft(fact(t.detail.detailsTitle)) -
          tester.getTopLeft(characteristics);
      expect(titleOrigin, factsOrigin);
      final format = tester.getTopLeft(fact(t.detail.formatLabel));
      final status = tester.getTopLeft(fact(t.franchise.releaseStatus));
      final startDate = tester.getTopLeft(fact(t.franchise.startedAt));
      final endDate = tester.getTopLeft(fact(t.franchise.completedAt));
      expect(status.dy, format.dy);
      expect(status.dx, greaterThan(format.dx));
      expect(startDate.dy, greaterThan(format.dy));
      expect(startDate.dx, format.dx);
      expect(endDate.dy, startDate.dy);
      expect(endDate.dx, status.dx);
      expect(find.text('2 parts'), findsOneWidget);
      expect(
        find.descendant(of: hero, matching: find.text('Game')),
        findsOneWidget,
      );
      expect(find.text('Hollow Knight: Silksong'), findsWidgets);
      expect(
        find.descendant(of: characteristics, matching: find.text('123 hours')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: content, matching: find.text('123 hours')),
        findsNWidgets(2),
      );
      expect(find.byTooltip('Time spent · 7,380 min'), findsOneWidget);
      expect(find.textContaining('7,380 min'), findsNothing);
      expect(find.text('64 h'), findsOneWidget);
      expect(find.text('59 h'), findsOneWidget);

      final tabs = find.byType(TabBar);
      expect(
        tester.widget<TabBar>(tabs).indicatorSize,
        TabBarIndicatorSize.label,
      );
      final tabLabels = [
        for (final label in [
          'Overview',
          'Gallery',
          'Related',
          'Recommendations',
        ])
          find.descendant(of: tabs, matching: find.text(label)),
      ];
      expect(
        tabLabels.map((tab) => tester.getCenter(tab).dy).toSet().length,
        1,
      );
      expect(
        tester.getCenter(tabLabels.last).dx,
        greaterThan(tester.getCenter(tabLabels.first).dx),
      );
      expect(
        tester.getTopLeft(tabs).dy,
        greaterThan(tester.getBottomLeft(characteristics).dy),
      );
      expect(find.text('Your history'), findsOneWidget);
      expect(find.text('Actions'), findsOneWidget);
      expect(find.text('Details'), findsOneWidget);

      final actions = find.byKey(const ValueKey('franchise-group-actions'));
      final buttons = find.descendant(
        of: actions,
        matching: find.byType(TsundokuButton),
      );
      expect(buttons, findsNWidgets(2));
      expect(
        tester.getSize(buttons.first).width,
        tester.getSize(actions).width,
      );
      expect(tester.getSize(buttons.last).width, tester.getSize(actions).width);

      final grid = find.byKey(const ValueKey('franchise-staff-grid'));
      final author = find.descendant(
        of: grid,
        matching: find.text('An Author'),
      );
      final artist = find.descendant(
        of: grid,
        matching: find.text('An Artist'),
      );
      final editor = find.descendant(
        of: grid,
        matching: find.text('An Editor'),
      );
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
      expect(tester.getTopLeft(content).dy, lessThan(contentTop.dy));
      expect(tester.getTopLeft(sidebar).dy, sidebarTop);
    },
  );

  testWidgets('franchise actions are reachable by wheel in a short view', (
    tester,
  ) async {
    await _pumpGroup(tester, _GroupAdapter(), size: const Size(1440, 500));
    final sidebar = find.byKey(const ValueKey('franchise-detail-sidebar'));
    final content = find.byKey(const ValueKey('franchise-detail-content'));
    final contentTop = tester.getTopLeft(content);
    final actions = find.text(translationsFor(Locale.en).franchise.ungroup);
    expect(actions.hitTestable(), findsNothing);
    expect(
      find.ancestor(of: sidebar, matching: find.byType(Scrollbar)),
      findsNothing,
    );
    expect(
      find.ancestor(of: content, matching: find.byType(Scrollbar)),
      findsOneWidget,
    );

    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(
      pointer.hover(tester.getTopLeft(sidebar) + const Offset(80, 220)),
    );
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 650)));
    await tester.pump();
    expect(actions.hitTestable(), findsNothing);
    await tester.pumpAndSettle();

    expect(actions.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(content), contentTop);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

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

    final sidebarTop = tester.getTopLeft(sidebar).dy;
    final contentTop = tester.getTopLeft(content).dy;
    await tester.dragFrom(const Offset(100, 440), const Offset(0, -260));
    await tester.pumpAndSettle();
    final sidebarTravel = sidebarTop - tester.getTopLeft(sidebar).dy;
    expect(sidebarTravel, greaterThan(0));
    expect(
      contentTop - tester.getTopLeft(content).dy,
      closeTo(sidebarTravel, 1),
    );
  });

  testWidgets('a custom cover can be replaced by the formerly primary member', (
    tester,
  ) async {
    const custom = 'https://example.invalid/custom.jpg';
    const first = 'https://example.invalid/first.jpg';
    final adapter = _GroupAdapter(customCover: custom);
    await _pumpGroup(tester, adapter);
    final poster = find.byKey(const ValueKey('franchise-cover-poster'));
    final art = find.descendant(
      of: poster,
      matching: find.byType(TsundokuImage),
    );
    final makePrimary = find.descendant(
      of: poster,
      matching: find.text('Use as group cover'),
    );
    expect(tester.widget<TsundokuImage>(art).src, custom);
    expect(makePrimary, findsNothing);

    await tester.tap(find.byTooltip('First book'));
    await tester.pumpAndSettle();
    expect(tester.widget<TsundokuImage>(art).src, first);
    expect(makePrimary, findsOneWidget);

    await tester.tap(find.byTooltip('Primary'));
    await tester.pumpAndSettle();
    expect(tester.widget<TsundokuImage>(art).src, custom);
    await tester.tap(find.byTooltip('First book'));
    await tester.pumpAndSettle();
    await tester.tap(makePrimary);
    await tester.pumpAndSettle();

    final request = adapter.requests.lastWhere(
      (request) => request.method == 'PUT',
    );
    final body = request.data;
    expect(body is String ? jsonDecode(body) : body, {
      'primaryCoverMediaId': 'book-1',
      'customCoverUrl': null,
    });
    expect(adapter.customCover, isNull);
    expect(tester.widget<TsundokuImage>(art).src, first);
    expect(makePrimary, findsNothing);
  });

  testWidgets(
    'scrolls and switches synopsis tabs in a thirteen-part franchise',
    (tester) async {
      await _pumpGroup(
        tester,
        _GroupAdapter(synopsisCount: 13),
        size: const Size(1440, 900),
      );

      final firstPart = find.byKey(const ValueKey('franchise-synopsis-book-1'));
      final lastPart = find.byKey(const ValueKey('franchise-synopsis-book-13'));
      final tabs = find.byKey(const ValueKey('franchise-synopsis-parts'));
      expect(tester.getTopLeft(lastPart).dy, tester.getTopLeft(firstPart).dy);
      expect(lastPart.hitTestable(), findsNothing);
      await tester.drag(tabs, const Offset(-1600, 0));
      await tester.pumpAndSettle();
      expect(lastPart.hitTestable(), findsOneWidget);
      await tester.tap(lastPart);
      await tester.pumpAndSettle();
      expect(find.text('Synopsis for book 13'), findsOneWidget);
      expect(find.text('First synopsis'), findsNothing);

      final groupTabs = find.text('Overview');
      final before = tester.getTopLeft(groupTabs);
      await tester.tap(find.byKey(const ValueKey('franchise-synopsis-all')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('detail-synopsis-overflow')),
        findsNothing,
      );
      final body = find.byKey(const ValueKey('detail-synopsis-body'));
      expect(tester.getSize(body).height, 300);
      expect(
        tester.getTopLeft(body).dy,
        greaterThan(tester.getBottomLeft(tabs).dy),
      );
      final after = tester.getTopLeft(groupTabs);
      expect(after.dy - before.dy, inInclusiveRange(0, 300));
      final innerScroll = find.descendant(
        of: body,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(innerScroll).position;
      expect(position.maxScrollExtent, greaterThan(0));
      await tester.drag(innerScroll, const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
      expect(tester.getTopLeft(groupTabs), after);

      final title = find.text('Synopsis');
      final collapse = find.text('Collapse');
      expect(
        tester.getCenter(collapse).dy,
        closeTo(tester.getCenter(title).dy, 1),
      );
      expect(
        tester.getTopLeft(collapse).dx,
        greaterThan(tester.getTopRight(title).dx),
      );
      final firstSynopsis = find.descendant(
        of: body,
        matching: find.text('First synopsis'),
      );
      final expandedTextWidth = tester.getSize(firstSynopsis).width;
      await tester.tap(collapse);
      await tester.pumpAndSettle();
      expect(tester.getSize(firstSynopsis).width, expandedTextWidth);
      expect(
        find.descendant(of: body, matching: find.text('2. Second book')),
        findsNothing,
      );
      final expand = find.text('Expand');
      expect(
        tester.getCenter(expand).dy,
        closeTo(tester.getCenter(title).dy, 1),
      );
      await tester.tap(expand);
      await tester.pumpAndSettle();
      expect(tester.getSize(body).height, 300);
      expect(tester.getSize(firstSynopsis).width, expandedTextWidth);

      await tester.drag(tabs, const Offset(1600, 0));
      await tester.pumpAndSettle();
      await tester.tap(firstPart);
      await tester.pumpAndSettle();
      expect(tester.getSize(body).height, lessThan(300));
      expect(find.text('First synopsis'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('hides the synopsis toggle when all parts fit in the card', (
    tester,
  ) async {
    final secondSynopsis = List.filled(
      7,
      'Explore a forgotten kingdom and uncover its mysteries.',
    ).join(' ');
    await _pumpGroup(
      tester,
      _GroupAdapter(secondSynopsis: secondSynopsis),
      size: const Size(1440, 900),
    );
    await tester.tap(find.byKey(const ValueKey('franchise-synopsis-all')));
    await tester.pumpAndSettle();
    final body = find.byKey(const ValueKey('detail-synopsis-body'));
    expect(tester.getSize(body).height, inExclusiveRange(105, 300));
    expect(
      tester.getRect(body).bottom,
      greaterThanOrEqualTo(tester.getRect(find.text(secondSynopsis)).bottom),
    );
    expect(find.text('Expand'), findsNothing);
    expect(find.text('Read more'), findsNothing);
    expect(find.text('Collapse'), findsNothing);
  });

  testWidgets(
    'scrolling reveals the full group summary and aligned member controls',
    (tester) async {
      final adapter = _GroupAdapter()
        ..bookMinutes = 0
        ..progress = 9;
      String? opened;
      await _pumpGroup(
        tester,
        adapter,
        size: const Size(1280, 720),
        onOpenMember: (id) => opened = id,
      );
      final main = find.byKey(const ValueKey('franchise-overview-main'));
      final ring = find.descendant(
        of: main,
        matching: find.byType(CircularProgressIndicator),
      );
      final title = find.text('Group progress');
      expect(find.byTooltip('Time spent'), findsNothing);
      final track = find.byKey(
        const ValueKey('franchise-progress-segment-book-1'),
      );
      final end = find.byKey(
        const ValueKey('franchise-progress-segment-book-2'),
      );
      final content = find.byKey(const ValueKey('franchise-detail-content'));
      final start = tester.getTopLeft(content).dy;
      await Scrollable.ensureVisible(tester.element(main));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(content).dy, lessThan(start));
      final viewport = tester.getRect(
        find.ancestor(of: main, matching: find.byType(Scrollable)).first,
      );
      final count = find.text('Pages · 109 / 250');
      for (final item in [ring, title, count]) {
        final bounds = tester.getRect(item);
        expect(bounds.top, greaterThan(viewport.top));
        expect(bounds.bottom, lessThan(viewport.bottom));
        expect(bounds.right, lessThan(tester.getTopLeft(track).dx));
      }
      final arc = tester.getRect(ring);
      expect(arc.width, inInclusiveRange(88, 112));
      expect(arc.height, arc.width);
      expect(arc.contains(tester.getCenter(find.text('44%'))), isTrue);
      expect(tester.getTopLeft(count).dy, greaterThan(arc.bottom));
      expect(tester.getTopLeft(track).dy, lessThan(arc.bottom));
      expect(
        tester.getSize(track).width / tester.getSize(end).width,
        closeTo(100 / 150, .01),
      );

      final plus = find.byTooltip('Increase progress for Second book');
      final minus = find.byTooltip('Decrease progress for Second book');
      final plusRect = tester.getRect(plus);
      final minusRect = tester.getRect(minus);
      expect(plusRect.right, closeTo(tester.getTopRight(end).dx, 1));
      expect(
        tester.getCenter(find.byTooltip('Increase progress for First book')).dx,
        plusRect.center.dx,
      );
      expect(
        tester.getCenter(find.byTooltip('Decrease progress for First book')).dx,
        minusRect.center.dx,
      );
      expect(
        tester.getTopRight(find.text('9 / 150 pp.')).dx,
        lessThan(minusRect.left),
      );
      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect(adapter.progress, 10);
      expect(tester.getRect(plus), plusRect);
      expect(tester.getRect(minus), minusRect);
      await tester.tap(
        find.descendant(of: main, matching: find.text('Second book')).first,
      );
      expect(opened, 'book-2');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'scaled touch layout keeps the group count and step pair together',
    (tester) async {
      await _pumpGroup(
        tester,
        _GroupAdapter(mixedUnits: true),
        size: const Size(320, 760),
        textScale: 1.3,
      );
      final count = find.text('0 / 2 volumes');
      final first = find.byKey(
        const ValueKey('franchise-progress-segment-book-1'),
      );
      final second = find.byKey(
        const ValueKey('franchise-progress-segment-book-2'),
      );
      expect(
        tester.getTopLeft(first).dy,
        greaterThan(tester.getBottomLeft(find.text('50%')).dy),
      );
      expect(tester.getSize(first).width, tester.getSize(second).width);
      expect(find.text('1 of 2 titles completed'), findsOneWidget);
      final plus = find.byTooltip('Increase progress for Second book');
      final minus = find.byTooltip('Decrease progress for Second book');
      await tester.ensureVisible(plus);
      await tester.pumpAndSettle();
      expect(tester.getSize(plus).shortestSide, greaterThanOrEqualTo(48));
      expect(tester.getCenter(plus).dy, tester.getCenter(minus).dy);
      expect(
        tester.getTopRight(count).dx,
        lessThan(tester.getTopLeft(minus).dx),
      );
      expect(tester.getCenter(count).dy, closeTo(tester.getCenter(plus).dy, 1));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('switches cover and synopsis, and writes the member unit', (
    tester,
  ) async {
    final adapter = _GroupAdapter();
    await _pumpGroup(tester, adapter);
    expect(find.text('Collected stories'), findsOneWidget);
    expect(find.text('1 / 2'), findsNothing);
    expect(find.byTooltip('Next cover'), findsNothing);
    final strip = find.byKey(const ValueKey('franchise-cover-strip'));
    final touch =
        Theme.of(tester.element(strip)).platform == TargetPlatform.android;
    expect(tester.getSize(strip).height, touch ? 48 : 44);
    if (touch) {
      final thumbnail = find.byTooltip('Second book');
      expect(tester.getSize(thumbnail).shortestSide, greaterThanOrEqualTo(48));
    }
    final selectedCover = find.descendant(
      of: strip,
      matching: find.byIcon(LucideIcons.check),
    );
    expect(selectedCover, findsOneWidget);
    final firstMark = tester.getCenter(selectedCover);
    final poster = find.byKey(const ValueKey('franchise-cover-poster'));
    final makePrimary = find.descendant(
      of: poster,
      matching: find.text('Use as group cover'),
    );
    expect(makePrimary, findsNothing);
    await tester.tap(find.byTooltip('Second book'));
    await tester.pumpAndSettle();
    expect(selectedCover, findsOneWidget);
    expect(tester.getCenter(selectedCover), isNot(firstMark));
    expect(makePrimary, findsOneWidget);
    final action = find.ancestor(
      of: makePrimary,
      matching: find.bySubtype<OutlinedButton>(),
    );
    expect(tester.widget<OutlinedButton>(action).style, isNull);
    expect(makePrimary.hitTestable(), findsOneWidget);
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: tester.getCenter(makePrimary));
    await tester.pumpAndSettle();
    expect(makePrimary.hitTestable(), findsOneWidget);
    await pointer.removePointer();
    await tester.tap(makePrimary);
    await tester.pumpAndSettle();
    expect(adapter.primary, 'book-2');
    expect(makePrimary, findsNothing);

    expect(find.text('Second synopsis'), findsOneWidget);
    expect(find.text('First synopsis'), findsNothing);
    final firstPart = find.byKey(const ValueKey('franchise-synopsis-book-1'));
    final partTabs = find.byKey(const ValueKey('franchise-synopsis-parts'));
    final partScroller = find.descendant(
      of: partTabs,
      matching: find.byType(SingleChildScrollView),
    );
    expect(
      tester.widget<SingleChildScrollView>(partScroller).scrollDirection,
      Axis.horizontal,
    );
    final firstPartButton = find.descendant(
      of: firstPart,
      matching: find.byType(TextButton),
    );
    expect(firstPartButton, findsOneWidget);
    final secondPart = find.byKey(const ValueKey('franchise-synopsis-book-2'));
    final secondTabStart = tester.getTopLeft(secondPart).dx;
    final firstTabWidth = tester.getSize(firstPart).width;
    final firstTabStyle = tester.widget<TextButton>(firstPartButton).style!;
    await tester.tap(firstPart);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(secondPart).dx, secondTabStart);
    expect(tester.getSize(firstPart).width, firstTabWidth);
    final activeFirstTabStyle = tester
        .widget<TextButton>(firstPartButton)
        .style!;
    expect(
      activeFirstTabStyle.textStyle!.resolve({})?.fontWeight,
      firstTabStyle.textStyle!.resolve({})?.fontWeight,
    );
    expect(find.text('First synopsis'), findsOneWidget);
    expect(find.text('Second synopsis'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('franchise-synopsis-all')));
    await tester.pumpAndSettle();
    expect(find.text('Second synopsis'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('First synopsis')).dy,
      lessThan(tester.getTopLeft(find.text('Second synopsis')).dy),
    );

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
    final request = adapter.requests.lastWhere(
      (request) => request.path.endsWith('/progress'),
    );
    expect(
      (request.data is String
          ? jsonDecode(request.data as String)
          : request.data as Map)['bookUnit'],
      'pages',
    );
    expect(find.text('31 / 150 pp.'), findsOneWidget);
    final decrease = find.byTooltip('Decrease progress for Second book');
    await tester.ensureVisible(decrease);
    await tester.tap(decrease);
    await tester.pumpAndSettle();
    expect(adapter.progress, 30);
    expect(find.text('30 / 150 pp.'), findsOneWidget);
    final requests = adapter.requests.where(
      (r) => r.path.endsWith('/progress'),
    );
    expect(requests, hasLength(2));
    expect(requests.last.path, request.path);
  });

  testWidgets(
    'mixed progress counts partial members separately from finishes',
    (tester) async {
      await _pumpGroup(tester, _GroupAdapter(mixedUnits: true, volumesRead: 1));
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('1 of 2 titles completed'), findsOneWidget);
      expect(find.text('1 / 2 volumes'), findsOneWidget);
      expect(find.textContaining('101 / 102'), findsNothing);
    },
  );

  testWidgets('rates by member and shares the personal record styles', (
    tester,
  ) async {
    await _pumpGroup(tester, _GroupAdapter(mixedUnits: true));
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('100 / 100 pp.'), findsOneWidget);
    expect(find.text('0 / 2 volumes'), findsOneWidget);
    expect(find.textContaining('100 / 102'), findsNothing);
    expect(find.text('Group averages'), findsOneWidget);
    expect(find.text('8.5'), findsOneWidget);
    expect(find.text('10.0'), findsWidgets);
    expect(find.text('9.0'), findsWidgets);
    final member = find.byKey(
      const ValueKey('franchise-member-ratings-book-2'),
    );
    expect(
      find.descendant(
        of: member,
        matching: find.text('RAWG 8.8 · Your score 8'),
      ),
      findsOneWidget,
    );
    expect(find.byType(DetailQuoteCard), findsNWidgets(2));
    expect(find.byType(DetailNotesPanel), findsOneWidget);
    expect(find.byType(DetailFileRow), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DetailFileRow),
        matching: find.textContaining('First book ·'),
      ),
      findsOneWidget,
    );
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
      final cards = find.descendant(
        of: relatedMembers,
        matching: find.byType(MediaCard),
      );
      expect(cards, findsNWidgets(2));
      expect(tester.getSize(cards.first).width, greaterThan(200));
      final size = tester.getSize(cards.first);
      final caption = cardCaptionHeight(
        tester.element(cards.first),
        progress: false,
      );
      expect(size.height, closeTo(size.width * 1.5 + caption, 0.01));
      await tester.ensureVisible(cards.first);
      await tester.tap(cards.first);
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
