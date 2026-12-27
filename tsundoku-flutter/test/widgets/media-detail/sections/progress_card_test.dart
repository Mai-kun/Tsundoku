import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/progress_card.dart';

/// Тесты полного цикла `ProgressCard.svelte`: заголовок/кольцо, кнопки
/// (Start/−/+1/+5), ручной ввод с клампом, drag-установка по бару,
/// сегменты vs непрерывный, completed-итог, pace-чипы, error.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> pumpCard(
    WidgetTester tester, {
    required int value,
    required int total,
    double percent = 50,
    bool narrow = false,
    bool disableAnimations = false,
    bool ticking = true,
    String label = 'Эпизоды',
    String unitShort = 'эп.',
    double? minsPerUnit,
    List<int> paceOptions = const [],
    String? finishedAt,
    Object? error,
    void Function(int delta)? onStep,
    void Function(int value)? onCounterChange,
  }) async {
    tester.view.physicalSize = narrow
        ? const Size(320, 800)
        : const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(narrow ? 2 : 1),
              disableAnimations: disableAnimations,
            ),
            child: TickerMode(enabled: ticking, child: child!),
          ),
          home: Material(
            child: SingleChildScrollView(
              child: ProgressCard(
                label: label,
                value: value,
                total: total,
                percent: percent,
                unitShort: unitShort,
                doneLabel: 'Просмотрено',
                remainLabel: 'Осталось смотреть',
                minsPerUnit: minsPerUnit,
                paceOptions: paceOptions,
                startHint: 'Отметьте первый шаг',
                finishedAt: finishedAt,
                error: error,
                onStep: onStep ?? (_) {},
                onCounterChange: onCounterChange,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  double ringValue(WidgetTester tester) => tester
      .widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator))
      .value!;

  Finder step(String label) => find.widgetWithText(TsundokuButton, label);

  testWidgets('steps stay put at digit, shortcut and completion boundaries', (
    tester,
  ) async {
    await pumpCard(tester, value: 9, total: 20, percent: 45);
    final target = tester.getRect(find.text('+1'));
    final buttons = [step('-1'), step('+1'), step('+5')];
    final geometry = buttons.map(tester.getRect).toList();
    final bar = tester.getRect(find.byKey(const ValueKey('progress-bar')));
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    expect(ring.width, 112);
    expect(bar.width, lessThanOrEqualTo(520));
    expect(ring.height, ring.width);
    expect(geometry.first.left, closeTo(bar.left, .01));
    expect(bar.left, greaterThan(ring.right));
    expect(bar.top, lessThan(ring.bottom));
    for (final rect in geometry) {
      expect(rect.center.dy, geometry.first.center.dy);
      expect(rect.bottom, lessThan(bar.top));
    }
    for (final n in [10, 15, 16, 20]) {
      await pumpCard(tester, value: n, total: 20, percent: n * 5.0);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('+1')), target);
      expect(buttons.map(tester.getRect).toList(), geometry);
      expect(
        tester.widget<TsundokuButton>(step('+5')).onPressed != null,
        n <= 15,
      );
      expect(
        tester.widget<TsundokuButton>(step('+1')).onPressed != null,
        n < 20,
      );
    }
  });

  testWidgets('planning follows the scrubber and keeps metric labels aligned', (
    tester,
  ) async {
    await pumpCard(
      tester,
      value: 5,
      total: 20,
      minsPerUnit: 24,
      paceOptions: [1, 2],
    );
    final bar = tester.getRect(find.byKey(const ValueKey('progress-bar')));
    final remain = tester.getRect(find.text('Осталось смотреть'));
    expect(remain.top, greaterThan(bar.bottom));
    expect(remain.left, closeTo(bar.left, .01));
    expect(tester.getRect(find.text('Просмотрено')).top, remain.top);
    expect(tester.getRect(find.text('Всего')).top, remain.top);
    expect(find.text('6 ч · 15 эп.'), findsOneWidget);
    expect(find.text('120 мин'), findsOneWidget);
    expect(find.text('8 ч'), findsOneWidget);
    final pace = tester.getRect(find.textContaining('Темп'));
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    expect(pace.center.dx, closeTo(ring.center.dx, 1));
    expect(pace.top, greaterThan(tester.getRect(find.text('/ 20 эп.')).bottom));
    final firstChip = tester.getRect(find.byType(ChoiceChip).first);
    expect(firstChip.left, closeTo(bar.left, 1));
    expect(
      tester.getRect(find.textContaining('закончите')).top,
      greaterThan(tester.getRect(find.text('6 ч · 15 эп.')).bottom),
    );
  });

  testWidgets('ring starts at rest, interpolates only changes, then idles', (
    tester,
  ) async {
    await pumpCard(tester, value: 1, total: 4, percent: 25);
    expect(ringValue(tester), .25);
    expect(find.text('25%'), findsOneWidget);
    final ring = find.byType(CircularProgressIndicator);
    expect(
      tester.widget<CircularProgressIndicator>(ring).strokeAlign,
      CircularProgressIndicator.strokeAlignInside,
    );
    final position = tester.getRect(ring);
    expect(position.contains(tester.getCenter(find.text('25%'))), isTrue);
    final total = tester.getRect(find.text('/ 4 эп.'));
    expect(total.top, greaterThan(position.bottom));
    expect(total.right, lessThan(tester.getTopLeft(step('-1')).dx));

    await pumpCard(tester, value: 3, total: 4, percent: 75);
    await tester.pump(const Duration(milliseconds: 60));
    expect(ringValue(tester), allOf(greaterThan(.25), lessThan(.75)));
    expect(tester.getRect(ring), position);
    expect(find.text('75%'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(ringValue(tester), .75);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('reduced motion and muted tickers show the new value directly', (
    tester,
  ) async {
    await pumpCard(tester, value: 0, total: 10, percent: 0);
    expect(ringValue(tester), 0);
    await pumpCard(
      tester,
      value: 5,
      total: 10,
      percent: 50,
      disableAnimations: true,
    );
    expect(ringValue(tester), .5);
    await pumpCard(tester, value: 10, total: 10, percent: 100, ticking: false);
    expect(ringValue(tester), 1);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('unknown totals have no ring, scrubber or invented estimates', (
    tester,
  ) async {
    await pumpCard(
      tester,
      value: 42,
      total: 0,
      minsPerUnit: 60,
      paceOptions: [1, 2],
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byKey(const ValueKey('progress-bar')), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);
    final target = tester.getRect(step('+1'));
    await pumpCard(tester, value: 1000, total: 0);
    await tester.pumpAndSettle();
    expect(tester.getRect(step('+1')), target);
  });

  testWidgets('narrow scaled progress keeps steps and pace available', (
    tester,
  ) async {
    final steps = <int>[];
    await pumpCard(
      tester,
      narrow: true,
      value: 6,
      total: 12,
      minsPerUnit: 24,
      paceOptions: [1, 2, 3],
      onStep: steps.add,
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    final plus = find.text('+1');
    await tester.ensureVisible(plus);
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    expect(ring.bottom, lessThan(tester.getTopLeft(step('-1')).dy));
    expect(ring.contains(tester.getCenter(find.text('50%'))), isTrue);
    for (final label in ['-1', '+1', '+5']) {
      final rect = tester.getRect(step(label));
      expect(rect.width, greaterThanOrEqualTo(48));
      expect(rect.height, greaterThanOrEqualTo(48));
      expect(
        rect.bottom,
        lessThan(
          tester.getRect(find.byKey(const ValueKey('progress-bar'))).top,
        ),
      );
    }
    await tester.tap(plus);
    expect(steps, [1]);
    final bar = find.byKey(const ValueKey('progress-bar'));
    expect(tester.getSize(bar).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(bar).width, greaterThan(ring.width));
  });

  testWidgets('resizing during manual input keeps the draft until submission', (
    tester,
  ) async {
    final changes = <int>[];
    await pumpCard(tester, value: 6, total: 12, onCounterChange: changes.add);
    await tester.tap(find.text('6'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '11');
    tester.view.physicalSize = const Size(390, 800);
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(TextField));
    expect(tester.getTopLeft(step('-1')).dy, greaterThan(field.bottom));
    expect(find.text('11'), findsOneWidget);
    expect(changes, isEmpty);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(changes, [11]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('шапка: label, счётчик, /total, проценты', (tester) async {
    await pumpCard(tester, value: 6, total: 12, percent: 50);

    expect(find.text('Эпизоды'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.textContaining('/ 12'), findsOneWidget); // unitShort
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets('счётчик меняет размер только при изменении прогресса', (
    tester,
  ) async {
    await pumpCard(tester, value: 6, total: 12);
    final initialHeight = tester.getRect(find.text('6')).height;
    await tester.pumpAndSettle();
    final restingHeight = tester.getRect(find.text('6')).height;
    expect(initialHeight, closeTo(restingHeight, 0.01));

    await pumpCard(tester, value: 7, total: 12);
    expect(tester.getRect(find.text('7')).height, greaterThan(restingHeight));

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpCard(tester, value: 7, total: 12);
    expect(tester.getRect(find.text('7')).height, closeTo(restingHeight, 0.01));
  });

  testWidgets('пустая карточка: кнопка «Начать» → onStep(1)', (tester) async {
    var stepped = 0;
    await pumpCard(tester, value: 0, total: 12, onStep: (d) => stepped = d);

    expect(find.text('Начать'), findsOneWidget);
    expect(find.text('+1'), findsNothing); // триада заменена Start

    await tester.tap(find.text('Начать'));
    await tester.pump();
    expect(stepped, 1);
  });

  testWidgets('бегущая карточка: +1/+5 → onStep', (tester) async {
    final steps = <int>[];
    await pumpCard(tester, value: 6, total: 12, onStep: steps.add);

    expect(find.text('+1'), findsOneWidget);
    expect(find.text('+5'), findsOneWidget); // 12-6>=5
    expect(find.text('Начать'), findsNothing);

    await tester.tap(find.text('+1'));
    await tester.pump();
    await tester.tap(find.text('+5'));
    await tester.pump();
    expect(steps, [1, 5]);
  });

  testWidgets('shortcuts never cross the total, correction stays available', (
    tester,
  ) async {
    final steps = <int>[];
    await pumpCard(tester, value: 9, total: 12, onStep: steps.add);
    await tester.tap(step('+5'), warnIfMissed: false);
    expect(steps, isEmpty);
    await tester.tap(step('+1'));
    expect(steps, [1]);
    await pumpCard(tester, value: 12, total: 12, onStep: steps.add);
    await tester.pumpAndSettle();
    await tester.tap(step('+5'), warnIfMissed: false);
    await tester.tap(step('+1'), warnIfMissed: false);
    expect(steps, [1]);
    await tester.tap(step('-1'));
    expect(steps, [1, -1]);
    await pumpCard(tester, value: 2, total: 5);
    expect(step('+5'), findsNothing);
  });

  testWidgets('ручной ввод: тап по счётчику → поле → value клампится к total', (
    tester,
  ) async {
    int? changed;
    await pumpCard(
      tester,
      value: 6,
      total: 12,
      onCounterChange: (v) => changed = v,
    );

    await tester.tap(find.text('6'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    tester.testTextInput.updateEditingValue(
      const TextEditingValue(text: '999'),
    );
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(changed, 12); // кламп к total
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets(
    'scroll and cancel leave progress untouched, horizontal drag scrubs',
    (tester) async {
      final changes = <int>[];
      await pumpCard(
        tester,
        value: 0,
        total: 10,
        percent: 0,
        onCounterChange: changes.add,
      );
      final bar = tester.getRect(find.byKey(const ValueKey('progress-bar')));
      await tester.dragFrom(bar.center, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      await tester.dragFrom(bar.center, const Offset(5, -120));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      final cancelled = await tester.startGesture(bar.center);
      await cancelled.cancel();
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      await tester.dragFrom(bar.center, Offset(bar.width * .3, 0));
      await tester.pumpAndSettle();
      expect(changes.last, 8);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('тап по бару: позиция → значение (onCounterChange)', (
    tester,
  ) async {
    int? changed;
    await pumpCard(
      tester,
      value: 0,
      total: 10,
      percent: 0,
      onCounterChange: (v) => changed = v,
    );

    final barRect = tester.getRect(find.byKey(const ValueKey('progress-bar')));
    // Тап в 70% ширины бара → round(0.7*10) = 7.
    final gesture = await tester.startGesture(
      Offset(barRect.left + barRect.width * 0.7, barRect.center.dy),
    );
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(changed, 7);
  });

  testWidgets('сегменты при total ≤ 36; непрерывный бар при больших', (
    tester,
  ) async {
    await pumpCard(tester, value: 3, total: 10, percent: 30);
    // 10 сегментов-контейнеров с rounded-[3px].
    final segments = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).borderRadius ==
              BorderRadius.circular(3),
    );
    expect(segments, findsNWidgets(10));

    await pumpCard(tester, value: 300, total: 500, percent: 60);
    // Непрерывный бар: один ClipRRect с rounded-full.
    final continuous = find.byWidgetPredicate(
      (w) => w is ClipRRect && w.borderRadius == BorderRadius.circular(999),
    );
    expect(continuous, findsOneWidget);
  });

  testWidgets('completed: бейдж «Выполнено», блок «Всего», finishedOn', (
    tester,
  ) async {
    await pumpCard(
      tester,
      value: 12,
      total: 12,
      percent: 100,
      minsPerUnit: 24,
      finishedAt: '2024-04-06T00:00:00Z',
    );

    expect(
      find.textContaining('Завершено'),
      findsOneWidget,
    ); // progress.completedBadge
    expect(find.text('Всего'), findsOneWidget); // totalTimeLabel
    expect(find.textContaining('4 ч 48 мин'), findsOneWidget); // 12*24=288мин
    expect(find.text('Дата окончания'), findsOneWidget);
    expect(tester.widget<TsundokuButton>(step('+1')).onPressed, isNull);
    expect(tester.widget<TsundokuButton>(step('-1')).onPressed, isNotNull);
  });

  testWidgets('error → errorMessage в цвете ошибки', (tester) async {
    await pumpCard(tester, value: 6, total: 12, error: StateError('boom'));
    expect(find.text('Произошла непредвиденная ошибка.'), findsOneWidget);
  });

  testWidgets('pace-чипы: выбор темпа меняет оценку завершения', (
    tester,
  ) async {
    await pumpCard(
      tester,
      value: 2, // isEmpty → startHint, pace-блок только при value > 0
      total: 10,
      percent: 20,
      minsPerUnit: 24,
      paceOptions: [1, 2, 3],
    );

    expect(find.textContaining('Темп'), findsOneWidget);
    expect(find.textContaining('/день'), findsOneWidget);
    // Чипы 1/2/3: «2» дублируется счётчиком (value=2), «1»/«3» уникальны.
    expect(find.text('3'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsNWidgets(2));

    expect(find.textContaining('закончите'), findsOneWidget);
    expect(find.textContaining('(8 дн.)'), findsOneWidget);
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();
    expect(find.textContaining('(3 дн.)'), findsOneWidget);
    expect(find.textContaining('(8 дн.)'), findsNothing);

    // Pace-чипы компактные (не растянуты на всю ширину) и лежат на одной горизонтальной оси.
    final chip1Rect = tester.getRect(find.text('1'));
    final chip3Rect = tester.getRect(find.text('3'));
    expect(chip1Rect.width, lessThan(60));
    expect(
      (chip1Rect.center.dy - chip3Rect.center.dy).abs(),
      lessThanOrEqualTo(1.0),
    );
  });

  testWidgets(
    'сегментированный бар (total <= 36) скрывает 4 точки вех, длинный бар показывает их',
    (tester) async {
      final milestoneDots = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.maxWidth == 6 &&
            w.constraints?.maxHeight == 6 &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle,
      );

      await pumpCard(tester, value: 3, total: 12, percent: 25);
      expect(milestoneDots, findsNothing);

      await pumpCard(tester, value: 50, total: 100, percent: 50);
      expect(milestoneDots, findsNWidgets(4));
    },
  );

  testWidgets('видимая подпись -1 на кнопке уменьшения и шаг -1', (
    tester,
  ) async {
    final steps = <int>[];
    await pumpCard(tester, value: 6, total: 12, onStep: steps.add);

    final minusFinder = find.text('-1');
    expect(minusFinder, findsOneWidget);

    await tester.tap(minusFinder);
    await tester.pump();
    expect(steps, [-1]);
  });
}
