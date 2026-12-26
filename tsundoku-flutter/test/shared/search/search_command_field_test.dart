import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/search/search_command_field.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

void main() {
  testWidgets(
    'search clear, commands and filter removal have full touch targets',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = TextEditingController(text: 'Test');
      addTearDown(controller.dispose);
      var removed = false;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTsundokuTheme(),
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData.fromView(tester.view)
                    .copyWith(textScaler: TextScaler.linear(2)),
                child: SizedBox(
                  width: 264,
                  child: Column(
                    children: [
                      SearchCommandField(
                        controller: controller,
                        inlineCommands: true,
                        clearable: true,
                        placeholder: 'Title',
                        onChanged: (_) {},
                      ),
                      SearchFilterChips(
                        category: 'anime',
                        source: 'steam',
                        onRemoveCategory: () {
                          removed = true;
                        },
                        onRemoveSource: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final field = find.byType(TsundokuTextField);
      final theme = TsundokuTheme.of(tester.element(field));
      expect(
        tester.widget<TsundokuTextField>(field).borderColor,
        theme.borderSubtle,
      );
      await tester.pumpAndSettle();
      final actions = find.byType(IconButton);
      final category = find.byKey(const ValueKey('search-category-filter'));
      expect(actions, findsNWidgets(2));
      for (final action in [actions.first, actions.last, category]) {
        final size = tester.getSize(action);
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      await tester.tap(actions.first);
      await tester.pump();
      expect(controller.text, isEmpty);
      await tester.tap(actions.last);
      await tester.pump();
      expect(controller.text, '/');
      await tester.tap(category);
      expect(removed, isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
