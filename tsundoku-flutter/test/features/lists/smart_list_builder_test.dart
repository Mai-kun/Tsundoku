import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/lists/smart_list_builder.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';

Widget _buildSubject({
  SmartListQuery query = const SmartListQuery(),
  ValueChanged<SmartListQuery>? onQueryChange,
  ValueChanged<bool>? onValidityChanged,
}) {
  return ProviderScope(
    child: MaterialApp(
      theme: buildTsundokuTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: SmartListBuilder(
              query: query,
              onQueryChange: onQueryChange ?? (_) {},
              onValidityChanged: onValidityChanged,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('renders all 5 presets with Lucide icons and no emojis', (
    tester,
  ) async {
    await tester.pumpWidget(_buildSubject());
    await tester.pumpAndSettle();

    expect(find.textContaining('Шедевры'), findsOneWidget);
    expect(find.textContaining('на вечер'), findsOneWidget);
    expect(find.textContaining('Короткое аниме'), findsOneWidget);
    expect(find.textContaining('Высокий рейтинг'), findsOneWidget);
    expect(find.textContaining('Быстрые книги'), findsOneWidget);

    expect(find.byIcon(LucideIcons.trophy), findsOneWidget);
    expect(find.byIcon(LucideIcons.film), findsOneWidget);
    expect(find.byIcon(LucideIcons.zap), findsOneWidget);
    expect(find.byIcon(LucideIcons.gem), findsOneWidget);
    expect(find.byIcon(LucideIcons.bookOpen), findsOneWidget);

    for (final emoji in ['🏆', '🎬', '⚡', '💎', '📚']) {
      expect(find.text(emoji), findsNothing);
    }
  });

  testWidgets('clicking preset applies filter', (tester) async {
    SmartListQuery? applied;

    await tester.pumpWidget(_buildSubject(onQueryChange: (q) => applied = q));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Шедевры'));
    await tester.pumpAndSettle();

    expect(applied, isNotNull);
    expect(applied!.minScore, 9);
    expect(applied!.sortBy, 'score');
    expect(applied!.sortOrder, 'desc');
  });

  testWidgets('toggles category filter and reports query change', (
    tester,
  ) async {
    SmartListQuery? applied;

    await tester.pumpWidget(_buildSubject(onQueryChange: (q) => applied = q));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Игры'));
    await tester.pumpAndSettle();

    expect(applied?.categories, contains('game'));
  });

  testWidgets('invalid numeric input differs from removing a rule', (
    tester,
  ) async {
    bool? valid;
    SmartListQuery? applied;
    await tester.pumpWidget(
      _buildSubject(
        onValidityChanged: (value) => valid = value,
        onQueryChange: (q) => applied = q,
      ),
    );
    final score = find.byType(TextField).first;
    await tester.ensureVisible(score);
    await tester.enterText(score, 'invalid');
    expect(valid, isFalse);
    await tester.enterText(score, '');
    expect(valid, isTrue);
    expect(applied!.minScore, isNull);
    await tester.enterText(score, '9');
    expect(valid, isTrue);
    expect(applied!.minScore, 9);
  });
}
