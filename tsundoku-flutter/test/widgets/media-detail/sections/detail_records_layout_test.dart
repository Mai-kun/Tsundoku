import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/detail_records_layout.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/notes_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/quotes_section.dart';

void main() {
  final media = MediaDetail.fromJson({
    'id': 'book',
    'type': 'book',
    'title': 'A book',
    'status': 1,
    'createdAt': '2024-01-01T00:00:00Z',
    'quotesJson': '[{"id":"quote","text":"Something worth quoting","createdAt":"2024-01-01T00:00:00Z"}]',
  });
  final splitter = find.byKey(const ValueKey('quotes-notes-splitter'));
  final quotes = find.byType(DetailQuotePanel);
  final notes = find.byType(DetailNotesPanel);

  Future<ProviderContainer> pumpRecords(
    WidgetTester tester, {
    double width = 600,
  }) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: DetailRecordsLayout(
                    quotes: QuotesSection(media: media),
                    notes: NotesSection(
                      notes: 'Saved note',
                      onSave: (_) async => true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return container;
  }

  testWidgets('resizes both panes and restores either collapsed side', (
    tester,
  ) async {
    final container = await pumpRecords(tester);
    final settings = container.read(uiSettingsProvider.notifier);
    expect(tester.getTopLeft(quotes).dx, tester.getTopLeft(notes).dx);
    settings.setQuotesNotesSideBySide(true);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(quotes).dy, tester.getTopLeft(notes).dy);
    expect(tester.getSize(quotes).width, closeTo(292, 1));

    await tester.drag(splitter, const Offset(-85, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(quotes).width, lessThan(260));
    expect(container.read(uiSettingsProvider).quotesNotesRatio, lessThan(0.5));

    await tester.drag(splitter, const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Развернуть цитаты'), findsOneWidget);
    expect(container.read(uiSettingsProvider).quotesNotesRatio, 0);
    expect(quotes, findsNothing);
    expect(tester.getSize(notes).width, greaterThan(450));
    await tester.drag(splitter, const Offset(110, 0));
    await tester.pumpAndSettle();
    expect(quotes, findsOneWidget);

    await tester.tap(find.text('Saved note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Draft note');
    await tester.drag(splitter, const Offset(450, 0));
    await tester.pumpAndSettle();
    final collapsedNotes = find.byTooltip('Развернуть заметки');
    expect(collapsedNotes, findsOneWidget);
    expect(container.read(uiSettingsProvider).quotesNotesRatio, 1);
    expect(notes, findsNothing);
    await tester.tap(collapsedNotes);
    await tester.pumpAndSettle();
    expect(notes, findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'Draft note',
    );

    await tester.drag(splitter, const Offset(450, 0));
    await tester.pumpAndSettle();
    expect(collapsedNotes, findsOneWidget);
    await tester.drag(splitter, const Offset(-110, 0));
    await tester.pumpAndSettle();
    expect(notes, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps form controls within both minimum-width panes', (
    tester,
  ) async {
    final container = await pumpRecords(tester, width: 316);
    container.read(uiSettingsProvider.notifier).setQuotesNotesSideBySide(true);
    await tester.pumpAndSettle();
    expect(tester.getSize(quotes).width, closeTo(150, 1));
    expect(tester.getSize(notes).width, closeTo(150, 1));
    await tester.tap(find.byTooltip('Добавить цитату'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saved note'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
