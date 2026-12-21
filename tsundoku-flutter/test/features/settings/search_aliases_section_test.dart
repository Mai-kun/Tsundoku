import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/settings/tabs/search_aliases_section.dart';
import 'package:tsundoku_flutter/features/settings/settings_layout.dart';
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

    expect(find.text('Категории (6)'), findsOneWidget);
    expect(find.byType(SettingsCard), findsNothing);
    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.byType(SettingsListRow), findsNWidgets(6));
    expect(
      find.text(
        r'Добавьте команду с / или \ в любом месте запроса. Алиасы категории и источника можно соединить дефисом. Удвойте косую черту в начале слова, чтобы искать её как текст.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        r'\gm-steam Hollow    /an Frieren    \steam Hollow    Hollow /game',
      ),
      findsOneWidget,
    );

    await tap(find.text('Источники (${searchSourceLabels.length})'));
    final steam = find.byKey(const ValueKey('search-alias-row-steam'));
    final aniList = find.byKey(const ValueKey('search-alias-row-anilist'));
    expect(tester.getTopLeft(steam).dy, tester.getTopLeft(aniList).dy);
    expect(
      tester.getTopLeft(aniList).dx - tester.getTopRight(steam).dx,
      SettingsListRow.spacing,
    );
    final steamChip = find.byKey(const ValueKey('search-alias-steam'));
    final addSteam = find.byKey(const ValueKey('search-alias-add-steam'));
    final chip = tester.widget<InputChip>(steamChip);
    expect(
      chip.shape,
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
    expect(chip.side, BorderSide.none);
    expect(tester.widget<IconButton>(addSteam).style, isNull);
    expect(tester.widget<IconButton>(addSteam).tooltip, isNotEmpty);
    expect(
      tester.getTopLeft(addSteam).dx - tester.getTopRight(steamChip).dx,
      SettingsListRow.spacing,
    );
    await tap(find.byKey(const ValueKey('search-alias-steam')));
    final input = find.byType(TextField);
    Future<void> submit() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    await tester.enterText(input, 'MG');
    await submit();
    expect(find.text('Этот алиас уже используется.'), findsOneWidget);
    await tester.enterText(input, 'st');
    await submit();
    expect(container.read(searchAliasesProvider)['st'], 'steam');
    expect(container.read(searchAliasesProvider).containsKey('steam'), isFalse);

    await tap(find.byTooltip('Добавить алиас для Steam'));
    await tester.enterText(input, '/bad');
    await submit();
    expect(
      find.text('Введите алиас без пробелов, дефисов и косых черт.'),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(container.read(searchAliasesProvider).containsKey('/bad'), isFalse);

    await tap(find.byTooltip('Добавить алиас для Steam'));
    await tester.enterText(input, 'steam');
    await submit();
    expect(container.read(searchAliasesProvider)['steam'], 'steam');
    await tap(find.byTooltip('Удалить алиас st'));
    expect(container.read(searchAliasesProvider).containsKey('st'), isFalse);

    await tap(find.byTooltip('Удалить алиас steam'));
    expect(container.read(searchAliasesProvider).containsKey('steam'), isFalse);
    await tap(find.text('Сбросить'));
    expect(container.read(searchAliasesProvider), defaultSearchAliases);

    await tap(find.byKey(const ValueKey('auto-external-search')));
    expect(container.read(uiSettingsProvider).autoExternalSearch, isFalse);

    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(steam).dx, tester.getTopLeft(aniList).dx);
    expect(
      tester.getTopLeft(aniList).dy,
      greaterThan(tester.getTopLeft(steam).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
