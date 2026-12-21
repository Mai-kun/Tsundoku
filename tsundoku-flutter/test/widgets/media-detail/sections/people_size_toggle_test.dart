import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/people_size_toggle.dart';

/// Тесты `PeopleSizeToggle.svelte`: переключение компакт/крупный вид для
/// cast/staff-блоков (сохранение в uiSettings по категории).
void main() {
  bool? selected(WidgetTester tester, IconData icon) => tester
      .widget<IconButton>(
        find.ancestor(of: find.byIcon(icon), matching: find.byType(IconButton)),
      )
      .isSelected;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> pumpToggle(
    WidgetTester tester, {
    required String category,
    required PeopleBlock block,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: const MaterialApp(
          home: Material(
            child: PeopleSizeToggle(category: 'anime', block: PeopleBlock.cast),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('дефолт large: LayoutGrid активен, List неактивен', (
    tester,
  ) async {
    await pumpToggle(tester, category: 'anime', block: PeopleBlock.cast);

    // Обе иконки присутствуют; крупная (layoutGrid) — активная.
    expect(find.byIcon(LucideIcons.list), findsOneWidget);
    expect(find.byIcon(LucideIcons.layoutGrid), findsOneWidget);
    expect(selected(tester, LucideIcons.list), isFalse);
    expect(selected(tester, LucideIcons.layoutGrid), isTrue);
  });

  testWidgets('тап на компактный вид → переключение в uiSettings (cast)', (
    tester,
  ) async {
    late ProviderContainer container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container = ProviderContainer(),
        child: const MaterialApp(
          home: Material(
            child: PeopleSizeToggle(category: 'anime', block: PeopleBlock.cast),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(LucideIcons.list));
    await tester.pumpAndSettle();

    expect(
      container.read(uiSettingsProvider).castSizeByCategory['anime'],
      PeopleCardSize.compact,
    );
    // List теперь активен.
    expect(selected(tester, LucideIcons.list), isTrue);
    expect(selected(tester, LucideIcons.layoutGrid), isFalse);
  });

  testWidgets('staff-блок хранит размер отдельно от cast', (tester) async {
    late ProviderContainer container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container = ProviderContainer(),
        child: const MaterialApp(
          home: Material(
            child: PeopleSizeToggle(
              category: 'anime',
              block: PeopleBlock.staff,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(LucideIcons.list));
    await tester.pumpAndSettle();

    expect(
      container.read(uiSettingsProvider).staffSizeByCategory['anime'],
      PeopleCardSize.compact,
    );
    expect(
      container.read(uiSettingsProvider).castSizeByCategory['anime'] ??
          PeopleCardSize.large,
      PeopleCardSize.large,
    );
  });
}
