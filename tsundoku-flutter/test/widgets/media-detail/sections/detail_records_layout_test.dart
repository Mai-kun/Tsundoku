import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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
  final surface = find.byKey(const ValueKey('records-surface'));
  final splitter = find.byKey(const ValueKey('quotes-notes-splitter'));
  final quotes = find.byType(DetailQuotePanel);
  final notes = find.byType(DetailNotesPanel);

  Future<ProviderContainer> pumpRecords(
    WidgetTester tester, {
    double width = 600,
    ValueChanged<String>? onWrite,
    TargetPlatform platform = TargetPlatform.windows,
  }) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(platform: platform),
          home: Material(
            child: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: DetailRecordsLayout(
                    quotes: QuotesSection(
                      media: media,
                      onSaveQuotesJson: onWrite == null
                          ? null
                          : (value) async => onWrite(value),
                    ),
                    notes: NotesSection(
                      notes: 'Saved note',
                      onSave: (value) async {
                        onWrite?.call(value);
                        return true;
                      },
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
    expect(tester.getTopLeft(quotes).dy, tester.getTopLeft(notes).dy);
    final shared = tester.getRect(surface);
    expect(shared.left, tester.getRect(quotes).left);
    expect(shared.right, tester.getRect(notes).right);
    expect(shared.contains(tester.getCenter(splitter)), isTrue);
    final decoration = tester.widget<DecoratedBox>(surface).decoration;
    expect((decoration as BoxDecoration).color, isNotNull);
    settings.setQuotesNotesSideBySide(false);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(quotes).dx, tester.getTopLeft(notes).dx);
    expect(surface, findsNothing);
    expect(splitter, findsNothing);
    settings.setQuotesNotesSideBySide(true);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(quotes).dy, tester.getTopLeft(notes).dy);
    expect(tester.getSize(quotes).width, closeTo(292, 1));
    expect(tester.getRect(surface), shared);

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

    await tester.drag(splitter, const Offset(450, 0));
    await tester.pumpAndSettle();
    expect(collapsedNotes, findsOneWidget);
    await tester.tap(splitter);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(splitter);
    await tester.pumpAndSettle();
    expect(container.read(uiSettingsProvider).quotesNotesRatio, 0.5);
    expect(tester.getSize(quotes).width, tester.getSize(notes).width);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'Draft note',
    );
  });

  testWidgets('cancel discards only the targeted record draft', (tester) async {
    final writes = <String>[];
    await pumpRecords(tester, onWrite: writes.add);
    Finder fields(Finder panel) =>
        find.descendant(of: panel, matching: find.byType(TextField));
    Finder cancel(Finder panel) =>
        find.descendant(of: panel, matching: find.byTooltip('Отмена'));

    await tester.tap(find.text('Saved note'));
    await tester.pumpAndSettle();
    await tester.enterText(fields(notes), 'New note');
    await tester.tap(find.byTooltip('Добавить цитату'));
    await tester.pumpAndSettle();
    await tester.enterText(fields(quotes).first, 'New quote');
    await tester.tap(cancel(quotes));
    await tester.pumpAndSettle();
    expect(fields(quotes), findsNothing);
    expect(
      tester.widget<TextField>(fields(notes)).controller!.text,
      'New note',
    );
    await tester.tap(cancel(notes));
    await tester.pumpAndSettle();
    expect(find.text('Saved note'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byTooltip('Добавить цитату'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(fields(quotes).first).controller!.text, '');
    expect(writes, isEmpty);
  });

  testWidgets('splitter accessibility actions resize in both directions', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    addTearDown(semantics.dispose);
    final container = await pumpRecords(tester);
    final control = find.bySemanticsLabel('Изменить ширину цитат и заметок');
    Future<void> adjust(ui.SemanticsAction action) async {
      final node = tester.getSemantics(control);
      node.owner!.performAction(node.id, action);
      await tester.pumpAndSettle();
    }

    final initial = tester.getSize(quotes).width;
    await adjust(ui.SemanticsAction.increase);
    expect(tester.getSize(quotes).width, closeTo(initial + 24, .01));
    expect(
      container.read(uiSettingsProvider).quotesNotesRatio,
      greaterThan(.5),
    );
    await adjust(ui.SemanticsAction.decrease);
    expect(tester.getSize(quotes).width, closeTo(initial, .01));
    expect(
      container.read(uiSettingsProvider).quotesNotesRatio,
      closeTo(.5, .001),
    );
  });

  testWidgets('touch record actions retain a minimum target at narrow width', (
    tester,
  ) async {
    await pumpRecords(tester, width: 316, platform: TargetPlatform.android);
    await tester.pumpAndSettle();
    for (final label in ['Добавить цитату', 'Редактировать', 'Удалить']) {
      final target = tester.getSize(find.byTooltip(label));
      expect(target.width, greaterThanOrEqualTo(48));
      expect(target.height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('keeps form controls within both minimum-width panes', (
    tester,
  ) async {
    final container = await pumpRecords(tester, width: 316);
    container.read(uiSettingsProvider.notifier).setQuotesNotesSideBySide(true);
    await tester.pumpAndSettle();
    expect(tester.getSize(quotes).width, closeTo(150, 1));
    expect(tester.getSize(notes).width, closeTo(150, 1));
    expect(tester.getSize(quotes).height, tester.getSize(notes).height);
    final addQuote = find.byTooltip('Добавить цитату');
    final editNote = find.byTooltip('Редактировать');
    expect(
      find.descendant(of: addQuote, matching: find.byIcon(LucideIcons.plus)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: editNote, matching: find.byIcon(LucideIcons.pencil)),
      findsOneWidget,
    );
    for (final (panel, action) in [(quotes, addQuote), (notes, editNote)]) {
      final button = tester.widget<IconButton>(
        find.ancestor(of: action, matching: find.byType(IconButton)),
      );
      expect(
        button.style?.backgroundColor?.resolve({}) ?? Colors.transparent,
        Colors.transparent,
      );
      final title = tester.widget<Text>(
        find.descendant(of: panel, matching: find.byType(Text)).first,
      );
      expect(title.maxLines, 1);
      expect(title.overflow, TextOverflow.ellipsis);
      expect(
        tester.getTopLeft(action).dy - tester.getTopLeft(panel).dy,
        lessThan(24),
      );
      expect(
        tester.getTopRight(panel).dx - tester.getTopRight(action).dx,
        lessThan(24),
      );
    }
    await tester.tap(addQuote);
    await tester.pumpAndSettle();
    expect(tester.getSize(quotes).height, tester.getSize(notes).height);
    await tester.tap(editNote);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(3));
    expect(tester.getSize(quotes).height, tester.getSize(notes).height);

    for (final (panel, saveLabel) in [
      (quotes, 'Сохранить цитату'),
      (notes, 'Сохранить'),
    ]) {
      for (final (label, icon) in [
        (saveLabel, LucideIcons.check),
        ('Отмена', LucideIcons.x),
      ]) {
        final action = find.descendant(
          of: panel,
          matching: find.byTooltip(label),
        );
        expect(
          find.descendant(of: action, matching: find.byIcon(icon)),
          findsOneWidget,
        );
        expect(tester.getSize(action), const Size.square(36));
        expect(
          tester.getRect(panel).contains(tester.getCenter(action)),
          isTrue,
        );
        expect(
          find.descendant(of: action, matching: find.text(label)),
          findsNothing,
        );
      }
    }
    expect(tester.takeException(), isNull);
  });
}
