import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/create-media/form_field.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';

void main() {
  testWidgets('FormField: лейбл + контрол (space-y-1.5)', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: const Material(
            child: TsundokuFormField(label: 'Название', child: Text('Контрол')),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Название'), findsOneWidget);
    expect(find.text('Контрол'), findsOneWidget);
  });
  testWidgets('wrapping fields keeps the same draft and selection', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 580);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTsundokuTheme(),
        home: Material(
          child: MediaFieldPair(
            CreateTextField(value: '', onChange: (_) {}),
            const Text('Other'),
          ),
        ),
      ),
    );
    final field = find.byType(TextField);
    await tester.enterText(field, 'Draft');
    final controller = tester.widget<TextField>(field).controller!;
    controller.selection = const TextSelection.collapsed(offset: 2);
    tester.view.physicalSize = const Size(320, 580);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller, same(controller));
    expect(controller.text, 'Draft');
    expect(controller.selection.baseOffset, 2);
    expect(
      tester.getTopLeft(find.text('Other')).dy,
      greaterThan(tester.getBottomLeft(field).dy),
    );
  });
}
