import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/settings/tabs/appearance_controls.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as app;
import 'package:tsundoku_flutter/shared/theme/appearance.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/shared/ui/segmented_control.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/views/settings_view.dart';

class _Recorder extends UiSettingsController {
  _Recorder(super.prefs);
  int attempts = 0;
  bool reject = false;
  Completer<void>? barrier;

  @override
  Future<void> saveVisualPreferences(
    VisualPreferences value, {
    bool replaceUnsupported = false,
    bool reset = false,
  }) async {
    attempts++;
    if (barrier case final gate?) await gate.future;
    if (reject) throw StateError('rejected');
    await super.saveVisualPreferences(
      value,
      replaceUnsupported: replaceUnsupported,
      reset: reset,
    );
  }
}

const _key = 'tsundoku_visual_preferences';

Future<_Recorder> _mount(
  WidgetTester tester, {
  String? stored,
  double scale = 1,
  ValueNotifier<bool?>? visible,
}) async {
  SharedPreferences.setMockInitialValues({_key: ?stored});
  final record = _Recorder(await SharedPreferences.getInstance());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uiSettingsProvider.overrideWith(() => record),
        systemAccentProvider.overrideWithValue(null),
      ],
      child: Consumer(
        builder: (context, ref, _) {
          final pair = ref.watch(appThemesProvider);
          return MaterialApp(
            theme: pair.light,
            darkTheme: pair.dark,
            themeMode: pair.mode,
            themeAnimationDuration: Duration.zero,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: visible == null
                        ? const AppearanceControls()
                        : ValueListenableBuilder<bool?>(
                            valueListenable: visible,
                            builder: (_, enabled, child) => enabled == null
                                ? const SizedBox.shrink()
                                : TickerMode(enabled: enabled, child: child!),
                            child: const AppearanceControls(),
                          ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return record;
}

ProviderContainer _container(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(AppearanceControls)),
  listen: false,
);

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey('appearance-$key'));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('appearance controls are discoverable in both locales', () {
    final index = SettingsSearchIndex()
      ..update(app.translationsFor(app.Locale.en));
    expect(index.match('theme accent'), contains(SettingsTab.appearance));
    index.update(app.translationsFor(app.Locale.ru));
    expect(index.match('палитра контраст'), contains(SettingsTab.appearance));
  });

  testWidgets(
    'preset and RGB sliders update independent channels before Apply',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final recorder = await _mount(tester);
      final scope = _container(tester);
      final labels = scope.read(app.tProvider).appearance;
      await _tap(tester, 'picker');
      final swatch = find.byTooltip(labels.swatch(value: '#3579DA'));
      await tester.ensureVisible(swatch);
      await tester.pumpAndSettle();
      await tester.tap(swatch);
      await tester.pumpAndSettle();
      VisualPreferences draft() => scope.read(visualPreviewProvider)!;
      expect(draft().accentSource, AccentSource.custom);
      expect(draft().customHex, '#3579DA');

      for (var channel = 0; channel < 3; channel++) {
        final slider = find.byType(Slider).at(channel);
        await tester.ensureVisible(slider);
        await tester.pumpAndSettle();
        final before = draft().customAccent.toARGB32();
        final rect = tester.getRect(slider);
        await tester.tapAt(rect.centerLeft + Offset(rect.width * .7, 0));
        await tester.pumpAndSettle();
        final after = draft().customAccent.toARGB32();
        final shift = 16 - 8 * channel;
        expect(after, isNot(before));
        expect((before ^ after) & ~(255 << shift), 0);
        expect((after >> shift) & 255, tester.widget<Slider>(slider).value);
      }
      final edited = draft().customHex;
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        edited,
      );
      expect(recorder.attempts, 0);
      await _tap(tester, 'apply');
      expect(recorder.attempts, 1);
      final stored = (await SharedPreferences.getInstance()).getString(_key);
      await tester.pumpWidget(const SizedBox.shrink());
      await _mount(tester, stored: stored);
      final saved = _container(tester)
          .read(uiSettingsProvider)
          .visualPreferences;
      expect(saved.accentSource, AccentSource.custom);
      expect(saved.customHex, edited);
    },
  );

  testWidgets('localized palette names preserve existing device IDs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1080, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final recorder = await _mount(
      tester,
      stored: '{"version":1,"palette":"logisticOne"}',
    );
    final scope = _container(tester);
    final english = app.translationsFor(app.Locale.en).appearance;
    expect(english.logisticOne, 'Steel Blue');
    expect(english.openprofile, 'Amber');
    expect(english.qrafthive, 'Copper');
    expect(english.tiesen, 'Cobalt');
    expect(
      scope.read(uiSettingsProvider).visualPreferences.palette,
      PaletteFamily.logisticOne,
    );
    for (final (id, name) in [
      ('logisticOne', 'Стальной синий'),
      ('openprofile', 'Янтарь'),
      ('qrafthive', 'Медь'),
      ('tiesen', 'Кобальт'),
    ]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('appearance-$id')),
          matching: find.text(name),
        ),
        findsOneWidget,
      );
    }
    expect(recorder.attempts, 0);
    await _tap(tester, 'qrafthive');
    await _tap(tester, 'apply');
    final prefs = await SharedPreferences.getInstance();
    expect(
      (jsonDecode(prefs.getString(_key)!) as Map<String, dynamic>)['palette'],
      'qrafthive',
    );
    expect(recorder.attempts, 1);
  });

  testWidgets(
    'selection preserves tile and label geometry across the palette grid',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(768, 1060));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _mount(tester);
      final tiles = [
        for (final family in PaletteFamily.values)
          find.byKey(ValueKey('appearance-${family.name}')),
      ];
      List<Rect> bounds() => [
        for (final tile in tiles) ...[
          tester.getRect(tile),
          tester.getRect(
            find.descendant(of: tile, matching: find.byType(Text)),
          ),
        ],
      ];
      final before = bounds();
      expect(tiles.map(tester.getSize).toSet(), hasLength(1));
      await tester.tap(find.byKey(const ValueKey('appearance-logisticOne')));
      await tester.pumpAndSettle();
      expect(bounds(), before);
    },
  );

  testWidgets('flavor options keep the palette grid anchored', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final recorder = await _mount(tester);
    final palette = find.byKey(const ValueKey('appearance-catppuccin'));
    final anchor = tester.getTopLeft(palette);
    await tester.tap(palette);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(palette), anchor);
    final flavor = _container(tester).read(app.tProvider).appearance.darkFlavor;
    expect(tester.getTopLeft(find.text(flavor)).dy, greaterThan(anchor.dy));
    expect(recorder.attempts, 0);
  });

  testWidgets(
    'accent disclosure separates the effective color from an inactive draft',
    (tester) async {
      const saved = '{"version":1,"customAccent":"#00FF00","palette":"fjord"}';
      final recorder = await _mount(tester, stored: saved);
      final scope = _container(tester);
      final a = scope.read(app.tProvider).appearance;
      final row = find.byKey(const ValueKey('appearance-picker'));
      final hex = find.byKey(const ValueKey('appearance-hex'));
      final source = find.byType(TsundokuSegmentedControl<AccentSource>);
      Future<void> choose(String label) async {
        final option = find.descendant(of: source, matching: find.text(label));
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
      }

      void expectEffective() {
        final th = TsundokuTheme.of(tester.element(row));
        final effective = VisualPreferences(customAccent: th.roles.accent);
        expect(effective.customHex, isNot('#00FF00'));
        expect(
          find.text(a.effectiveColor(value: effective.customHex)),
          findsOneWidget,
        );
      }

      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(row),
        isSemantics(
          label: a.picker,
          isButton: true,
          hasTapAction: true,
          hasExpandedState: true,
          isExpanded: false,
        ),
      );
      expect(hex, findsNothing);
      expectEffective();
      Focus.of(tester.element(find.text(a.picker))).requestFocus();
      await tester.pump();
      final region = find.byKey(const ValueKey('appearance-picker-region'));
      final collapsed = tester.getSize(region).height;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final intermediate = tester.getSize(region).height;
      await tester.pumpAndSettle();
      expect(intermediate, greaterThan(collapsed));
      expect(intermediate, lessThan(tester.getSize(region).height));
      expect(tester.getSemantics(row), isSemantics(isExpanded: true));
      expect(find.text(a.inactiveColor), findsOneWidget);
      expect(find.text('#00FF00'), findsOneWidget);
      expect(scope.read(visualPreviewProvider), isNull);
      await choose(a.custom);
      expect(find.text(a.inactiveColor), findsNothing);
      expectEffective();
      await choose(a.palette);
      expect(hex, findsNothing);
      expect(scope.read(visualPreviewProvider)?.palette, PaletteFamily.fjord);
      expect(scope.read(visualPreviewProvider)?.customHex, '#00FF00');
      await choose(a.custom);
      expect(find.text('#00FF00'), findsOneWidget);
      expect(recorder.attempts, 0);
      expect((await SharedPreferences.getInstance()).getString(_key), saved);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'unavailable system accent uses the palette and retains the custom value',
    (tester) async {
      final recorder = await _mount(
        tester,
        stored:
            '{"version":1,"accentSource":"system","customAccent":"#FF00FF"}',
      );
      final scope = _container(tester);
      final a = scope.read(app.tProvider).appearance;
      expect(find.text(a.unavailable), findsOneWidget);
      expect(find.text('#FF00FF'), findsNothing);
      await _tap(tester, 'picker');
      expect(find.text('#FF00FF'), findsOneWidget);
      expect(find.text(a.inactiveColor), findsOneWidget);
      expect(scope.read(visualPreviewProvider), isNull);
      expect(recorder.attempts, 0);
    },
  );

  testWidgets(
    'draft, invalid input and cancel never persist, valid apply writes once',
    (tester) async {
      final recorder = await _mount(tester);
      final scope = _container(tester);
      final hex = find.byKey(const ValueKey('appearance-hex'));
      await _tap(tester, 'catppuccin');
      expect(
        scope.read(visualPreviewProvider)?.palette,
        PaletteFamily.catppuccin,
      );
      await _tap(tester, 'picker');
      await tester.ensureVisible(hex);
      await tester.enterText(hex, '#473bb8');
      await tester.pumpAndSettle();
      expect(scope.read(visualPreviewProvider)?.customHex, '#473BB8');
      await tester.enterText(hex, '#12345678');
      await tester.pumpAndSettle();
      await _tap(tester, 'picker');
      expect(hex, findsNothing);
      await _tap(tester, 'apply');
      expect(hex.hitTestable(), findsOneWidget);
      expect(recorder.attempts, 0);
      expect(scope.read(visualPreviewProvider)?.customHex, '#473BB8');
      await _tap(tester, 'cancel');
      expect(scope.read(visualPreviewProvider), isNull);
      expect(
        scope.read(uiSettingsProvider).visualPreferences,
        const VisualPreferences(),
      );
      await _tap(tester, 'artwork');
      await _tap(tester, 'apply');
      expect(recorder.attempts, 1);
      expect(scope.read(uiSettingsProvider).visualPreferences.artwork, isTrue);
      expect(scope.read(visualPreviewProvider), isNull);
      await _tap(tester, 'reset');
      expect(scope.read(visualPreviewProvider)?.artwork, isFalse);
      await _tap(tester, 'cancel');
      expect(recorder.attempts, 1);
      expect(scope.read(uiSettingsProvider).visualPreferences.artwork, isTrue);
    },
  );

  testWidgets(
    'device preview groups persist together and honor reduced motion',
    (tester) async {
      final recorder = await _mount(tester);
      final scope = _container(tester);
      final labels = scope.read(app.tProvider).appearance;
      Future<void> choose<T>(String label) async {
        final option = find.descendant(
          of: find.byType(TsundokuSegmentedControl<T>),
          matching: find.text(label),
        );
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
      }

      await choose<SurfaceTreatment>(labels.black);
      await choose<ThemeMode>(labels.light);
      expect(find.text(labels.rememberBlack), findsOneWidget);
      expect(
        scope.read(visualPreviewProvider)?.surface,
        SurfaceTreatment.deepBlack,
      );
      await choose<ThemeMode>(labels.dark);
      await choose<InterfaceDensity>(labels.comfortable);
      await _tap(tester, 'artwork');
      await choose<MotionPreference>(labels.reduced);
      final region = find.byKey(const ValueKey('appearance-picker-region'));
      expect(tester.widget<AnimatedSize>(region).duration, Duration.zero);
      expect(recorder.attempts, 0);
      await _tap(tester, 'apply');
      expect(recorder.attempts, 1);
      final stored = (await SharedPreferences.getInstance()).getString(_key);
      expect(stored, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await _mount(tester, stored: stored);
      final saved = _container(tester)
          .read(uiSettingsProvider)
          .visualPreferences;
      expect(saved.artwork, isTrue);
      expect(saved.surface, SurfaceTreatment.deepBlack);
      expect(saved.motion, MotionPreference.reduced);
      expect(saved.density, InterfaceDensity.comfortable);
      expect(saved.brightness, ThemeMode.dark);
    },
  );

  testWidgets('failed Apply offers a retry without confirming failed edits', (
    tester,
  ) async {
    final recorder = await _mount(tester);
    final scope = _container(tester);
    recorder.reject = true;
    await _tap(tester, 'sand');
    await _tap(tester, 'apply');
    expect(
      scope.read(uiSettingsProvider).visualPreferences.palette,
      PaletteFamily.graphite,
    );
    expect(scope.read(visualPreviewProvider)?.palette, PaletteFamily.sand);
    expect(scope.read(visualPreviewProvider.notifier).discard, isNotNull);
    expect(
      find.text(scope.read(app.tProvider).appearance.failed),
      findsWidgets,
    );
    recorder.reject = false;
    await _tap(tester, 'apply');
    expect(recorder.attempts, 2);
    expect(
      scope.read(uiSettingsProvider).visualPreferences.palette,
      PaletteFamily.sand,
    );
  });

  testWidgets(
    'leaving during Apply releases the preview and reports delayed failure',
    (tester) async {
      final visible = ValueNotifier<bool?>(true);
      addTearDown(visible.dispose);
      final recorder = await _mount(tester, visible: visible);
      final scope = _container(tester);
      final pending = Completer<void>();
      recorder.barrier = pending;
      recorder.reject = true;
      await _tap(tester, 'sand');
      await _tap(tester, 'apply');
      expect(recorder.attempts, 1);
      expect(scope.read(visualPreviewProvider.notifier).discard, isNull);
      visible.value = false;
      await tester.pumpAndSettle();
      expect(scope.read(visualPreviewProvider), isNull);
      expect(scope.read(toastStoreProvider), isEmpty);
      const newer = VisualPreferences(palette: PaletteFamily.fjord);
      scope.read(visualPreviewProvider.notifier).preview(newer);
      pending.complete();
      await tester.pumpAndSettle();
      expect(scope.read(visualPreviewProvider), same(newer));
      expect(
        scope.read(uiSettingsProvider).visualPreferences,
        const VisualPreferences(),
      );
      final notice = scope.read(toastStoreProvider).single;
      expect(notice.type, ToastType.error);
      expect(notice.description, scope.read(app.tProvider).appearance.failed);
      expect(notice.actions, isEmpty);
    },
  );

  for (final switched in [false, true]) {
    testWidgets(
      'disposed Apply failure respects original session (switched: $switched)',
      (tester) async {
        final visible = ValueNotifier<bool?>(true);
        addTearDown(visible.dispose);
        final recorder = await _mount(tester, visible: visible);
        final scope = _container(tester);
        final pending = Completer<void>();
        recorder.barrier = pending;
        recorder.reject = true;
        await _tap(tester, 'sand');
        await _tap(tester, 'apply');
        visible.value = null;
        await tester.pumpAndSettle();
        expect(scope.read(visualPreviewProvider), isNull);
        if (switched) {
          scope.read(serverSessionProvider.notifier).activate((
            profileId: 'other',
            url: 'https://other.invalid',
            token: null,
          ));
        }
        pending.complete();
        await tester.pumpAndSettle();
        expect(scope.read(toastStoreProvider), hasLength(switched ? 0 : 1));
      },
    );
  }

  testWidgets(
    'future data survives reset and dismissal until replacement confirmed',
    (tester) async {
      const original = '{"version":45,"future":"kept"}';
      final recorder = await _mount(tester, stored: original);
      final t = _container(tester).read(app.tProvider);
      await _tap(tester, 'reset');
      await _tap(tester, 'apply');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(t.common.cancel),
        ),
      );
      await tester.pumpAndSettle();
      expect(recorder.attempts, 0);
      expect((await SharedPreferences.getInstance()).getString(_key), original);
      await _tap(tester, 'apply');
      await tester.tap(find.text(t.appearance.replace));
      await tester.pumpAndSettle();
      expect(recorder.attempts, 1);
      expect(
        _container(tester).read(uiSettingsProvider).visualReplacementRequired,
        isFalse,
      );
    },
  );

  testWidgets(
    'Russian previews reflow and expose selectable palette names at 200%',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final recorder = await _mount(tester, scale: 2);
      final scope = _container(tester);
      final name = scope.read(app.tProvider).appearance.graphite;
      await tester.ensureVisible(
        find.byKey(const ValueKey('appearance-graphite')),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(name), findsOneWidget);
      await _tap(tester, 'catppuccin');
      await _tap(tester, 'picker');
      final picker = find.byKey(const ValueKey('appearance-picker'));
      expect(tester.getSize(picker).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(picker).width, 320 - 2 * 16);
      for (final width in [320, 390, 768, 1023, 1024, 1440]) {
        await tester.binding.setSurfaceSize(Size(width.toDouble(), 840));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'width $width');
      }
      await tester.binding.setSurfaceSize(const Size(320, 800));
      await tester.pumpAndSettle();
      final reset = find.byKey(const ValueKey('appearance-reset'));
      await tester.ensureVisible(reset);
      await tester.pumpAndSettle();
      expect(reset.hitTestable(), findsOneWidget);
      expect(tester.getSize(reset).height, greaterThanOrEqualTo(48));
      await _tap(tester, 'reset');
      expect(
        scope.read(visualPreviewProvider)?.palette,
        PaletteFamily.graphite,
      );
      await _tap(tester, 'cancel');
      expect(scope.read(visualPreviewProvider), isNull);
      expect(recorder.attempts, 0);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
