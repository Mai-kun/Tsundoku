import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/settings/tabs/search_aliases_section.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/search/search_commands.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

void main() {
  testWidgets('edits, adds, removes, and restores search aliases', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [tProvider.overrideWithValue(translationsFor(Locale.ru))],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Material(
            child: SingleChildScrollView(child: SearchAliasesSection()),
          ),
        ),
      ),
    );

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Источники'));
    await tap(find.byKey(const ValueKey('search-alias-steam')));
    final input = find.byType(TextField);
    final save = find.byTooltip('Сохранить');
    await tester.enterText(input, 'MG');
    await tap(save);
    expect(find.text('Этот алиас уже используется.'), findsOneWidget);
    await tester.enterText(input, 'st');
    await tap(save);
    expect(container.read(searchAliasesProvider)['st'], 'steam');
    expect(container.read(searchAliasesProvider).containsKey('steam'), isFalse);

    await tap(find.byTooltip('Добавить алиас для Steam'));
    await tester.enterText(input, 'steam');
    await tap(save);
    expect(container.read(searchAliasesProvider)['steam'], 'steam');
    await tap(find.byTooltip('Удалить алиас st'));
    expect(container.read(searchAliasesProvider).containsKey('st'), isFalse);

    await tap(find.byTooltip('Удалить алиас steam'));
    expect(container.read(searchAliasesProvider).containsKey('steam'), isFalse);
    await tap(find.text('Сбросить по умолчанию'));
    expect(container.read(searchAliasesProvider), defaultSearchAliases);
  });
}
