import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/main.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';

class _StubAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(<dynamic>[]),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _NoopJobs extends JobsClientController {
  @override
  void connect() {}
}

Dio _themeStubDio() {
  final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
  dio.httpClientAdapter = _StubAdapter();
  return dio;
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('buildTsundokuTheme — сборка ThemeData', () {
    final data = buildTsundokuTheme();

    testWidgets('decorated input keeps its text baseline on focus', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: data,
          home: const Scaffold(
            body: TextField(decoration: InputDecoration(labelText: 'Key')),
          ),
        ),
      );
      final text = find.byType(EditableText);
      final bounds = tester.getRect(text);
      await tester.tap(text);
      await tester.pumpAndSettle();
      expect(tester.getRect(text), bounds);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(tester.getRect(text), bounds);
    });

    testWidgets('fontFamily Inter + фон canvas + расширение в дереве', (
      tester,
    ) async {
      await tester.pumpWidget(
        TsundokuApp(
          providerOverrides: <dynamic>[
            apiClientProvider.overrideWithValue(TsundokuApi(_themeStubDio())),
            jobsClientProvider.overrideWith(_NoopJobs.new),
          ],
        ),
      );
      // 20s > 15s safety-таймера networkActivity (dio-запросы HomeView).
      for (var i = 0; i < 400; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      // Каркас Фазы 3: AppShell вместо Scaffold-заглушки — берём контекст
      // под MaterialApp (Material внутри AppShell).
      final ctx = tester.element(find.byType(SizedBox).first);
      final theme = Theme.of(ctx);

      expect(theme.textTheme.bodyMedium?.fontFamily, 'Inter');
      // `:root { color: var(--color-ink); }` — onSurface = textPrimary.
      expect(
        theme.textTheme.bodyMedium?.color,
        TsundokuTheme.obsidian.textPrimary,
      );
      expect(theme.scaffoldBackgroundColor, TsundokuTheme.obsidian.bgCanvas);
      expect(Theme.of(ctx).extension<TsundokuTheme>(), TsundokuTheme.obsidian);
      expect(TsundokuTheme.of(ctx), TsundokuTheme.obsidian);
    });

    test('colorScheme из токенов', () {
      expect(data.colorScheme.primary, TsundokuTheme.obsidian.accent);
      expect(data.colorScheme.onPrimary, TsundokuTheme.obsidian.roles.onAccent);
      expect(data.colorScheme.surface, TsundokuTheme.obsidian.bgCanvas);
      expect(data.colorScheme.onSurface, TsundokuTheme.obsidian.textPrimary);
      expect(data.colorScheme.secondary, TsundokuTheme.obsidian.roles.link);
    });

    test('dialog/modal — opaque overlay над постерами', () {
      expect(
        data.dialogTheme.backgroundColor,
        TsundokuTheme.obsidian.bgOverlay,
      );
      expect(data.popupMenuTheme.color, TsundokuTheme.obsidian.bgOverlay);
    });

    test('semantic controls retain independent state colors', () {
      const hovered = {WidgetState.hovered};
      const pressed = {WidgetState.hovered, WidgetState.pressed};
      const focused = {WidgetState.focused};
      const selected = {WidgetState.selected};
      const disabled = {WidgetState.disabled, WidgetState.hovered};
      final r = TsundokuTheme.obsidian.roles;
      final fill = data.filledButtonTheme.style!;
      expect(fill.backgroundColor!.resolve(hovered), r.hover);
      expect(fill.backgroundColor!.resolve(pressed), r.pressed);
      final toolbar = data.iconButtonTheme.style!;
      expect(toolbar.foregroundColor!.resolve({}), r.icon);
      expect(toolbar.backgroundColor!.resolve(disabled), Colors.transparent);
      expect(toolbar.foregroundColor!.resolve(disabled), r.disabled);
      expect(toolbar.backgroundColor!.resolve(selected), r.selected);
      expect(toolbar.foregroundColor!.resolve(selected), r.link);
      expect(toolbar.backgroundColor!.resolve(hovered), r.subtle);
      expect(toolbar.backgroundColor!.resolve(pressed), r.selected);
      expect(toolbar.side!.resolve(focused)!.color, r.ring);
      expect(data.outlinedButtonTheme.style!.side!.resolve({})!.color, r.line);
      expect(fill.backgroundColor!.resolve(disabled), r.subdued);
      expect(fill.foregroundColor!.resolve(disabled), r.disabled);
      expect(fill.side!.resolve(focused)!.width, 2);
      expect(fill.side!.resolve(focused)!.color, r.onAccent);
      expect(data.textButtonTheme.style!.side!.resolve(focused)!.color, r.ring);
      expect(
        data.datePickerTheme.dayBackgroundColor!.resolve(hovered),
        r.subtle,
      );
      expect(
        data.datePickerTheme.yearBackgroundColor!.resolve(pressed),
        r.selected,
      );
      expect(
        data.datePickerTheme.dayForegroundColor!.resolve(selected),
        r.onAccent,
      );
      expect(data.checkboxTheme.fillColor!.resolve(selected), r.accent);
      expect(data.checkboxTheme.checkColor!.resolve(selected), r.onAccent);
      expect(data.switchTheme.thumbColor!.resolve(selected), r.onAccent);
      expect(data.radioTheme.fillColor!.resolve(selected), r.edge);
      expect(
        data.radioTheme.overlayColor!.resolve({WidgetState.hovered}),
        Colors.transparent,
      );
      expect(
        data.radioTheme.overlayColor!.resolve({WidgetState.focused}),
        r.focusOverlay,
      );
      expect(
        data.switchTheme.trackOutlineColor!.resolve({WidgetState.hovered}),
        Colors.transparent,
      );
      expect(
        data.switchTheme.trackOutlineColor!.resolve({WidgetState.focused}),
        r.ring,
      );
      expect(data.sliderTheme.activeTrackColor, r.progress);
      expect(data.textSelectionTheme.cursorColor, r.edge);
      expect(data.inputDecorationTheme.focusedBorder!.borderSide.color, r.ring);
      final chip = data.chipTheme;
      expect(chip.selectedColor, r.selected);
      expect(chip.checkmarkColor, r.text);
      for (final states in [<WidgetState>{}, hovered, selected, disabled]) {
        expect(
          WidgetStateProperty.resolveAs<BorderSide?>(chip.side, states),
          BorderSide.none,
        );
      }
      expect(
        WidgetStateProperty.resolveAs<BorderSide?>(chip.side, focused)?.color,
        r.ring,
      );
      final side = data.checkboxTheme.side as WidgetStateBorderSide;
      expect(
        WidgetStateProperty.resolveAs<BorderSide?>(side, focused)?.color,
        r.ring,
      );
    });

    test('reduced motion and density are independent from colors', () {
      final tokens = TsundokuTheme.resolve(
        const VisualPreferences(
          density: InterfaceDensity.comfortable,
          motion: MotionPreference.reduced,
        ),
        Brightness.dark,
      );
      final comfortable = buildTsundokuTheme(tokens: tokens);
      expect(
        comfortable.filledButtonTheme.style!.animationDuration,
        Duration.zero,
      );
      expect(comfortable.colorScheme, data.colorScheme);
      expect(comfortable.textTheme.bodyMedium!.fontSize, 16);
      expect(data.textTheme.bodyMedium!.fontSize, 14);
    });

    testWidgets(
      'Material controls resolve actual surfaces and foregrounds across brightness changes',
      (tester) async {
        for (final brightness in Brightness.values) {
          final tokens = TsundokuTheme.resolve(
            const VisualPreferences(palette: PaletteFamily.lightGreen),
            brightness,
          );
          final r = tokens.roles;
          await tester.pumpWidget(
            MaterialApp(
              theme: buildTsundokuTheme(tokens: tokens),
              themeMode: ThemeMode.light,
              themeAnimationDuration: Duration.zero,
              home: Scaffold(
                body: Column(
                  children: [
                    FilledButton(onPressed: () {}, child: const Text('Save')),
                    const FilledButton(
                      onPressed: null,
                      child: Text('Unavailable'),
                    ),
                    const TextField(),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          for (final enabled in [true, false]) {
            final label = find.text(enabled ? 'Save' : 'Unavailable');
            final material = tester.widget<Material>(
              find.ancestor(of: label, matching: find.byType(Material)).first,
            );
            final ink = DefaultTextStyle.of(tester.element(label)).style.color!;
            final fill = Color.alphaBlend(material.color!, r.bg);
            expect(material.color, enabled ? r.accent : r.subdued);
            expect(ink, enabled ? r.onAccent : r.disabled);
            expect(
              _contrast(Color.alphaBlend(ink, fill), fill),
              greaterThanOrEqualTo(enabled ? 4.5 : 3.0),
            );
            expect(
              tester
                  .getSize(
                    find.ancestor(
                      of: label,
                      matching: find.byType(FilledButton),
                    ),
                  )
                  .height,
              greaterThanOrEqualTo(48),
            );
          }
          final field = tester.widget<EditableText>(find.byType(EditableText));
          expect(field.cursorColor, r.edge);
          expect(field.style.color, r.text);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    test('checkbox border survives an animated app theme change', () {
      final transition = ThemeData.lerp(data, buildTsundokuTheme(), 0.5);

      expect(
        transition.checkboxTheme.side?.color,
        TsundokuTheme.obsidian.roles.input,
      );
    });

    test(
      'resolved switch and slider marks contrast with their actual tracks',
      () {
        for (final family in PaletteFamily.values) {
          for (final brightness in Brightness.values) {
            for (final flavor
                in family == PaletteFamily.catppuccin
                    ? CatFlavor.values
                    : [CatFlavor.mocha]) {
              for (final surface in SurfaceTreatment.values) {
                final prefs = VisualPreferences(
                  palette: family,
                  flavor: flavor,
                  surface: surface,
                );
                final theme = buildTsundokuTheme(
                  tokens: TsundokuTheme.resolve(prefs, brightness),
                );
                final toggle = theme.switchTheme;
                for (final states in [
                  <WidgetState>{},
                  {WidgetState.selected},
                ]) {
                  final track = toggle.trackColor!.resolve(states)!;
                  final thumb = toggle.thumbColor!.resolve(states)!;
                  expect(
                    _contrast(thumb, track),
                    greaterThanOrEqualTo(3),
                    reason: '$family $brightness $surface switch $states',
                  );
                }
                final slider = theme.sliderTheme;
                expect(
                  _contrast(slider.thumbColor!, slider.inactiveTrackColor!),
                  greaterThanOrEqualTo(3),
                  reason: '$family $brightness $surface slider',
                );
              }
            }
          }
        }
      },
    );

    test('scrollbar uses functional surface contrast', () {
      expect(
        data.scrollbarTheme.thumbColor?.resolve(const <WidgetState>{}),
        TsundokuTheme.obsidian.roles.input,
      );
      expect(
        data.scrollbarTheme.trackColor?.resolve(const <WidgetState>{}),
        TsundokuTheme.obsidian.roles.card,
      );
      expect(
        data.scrollbarTheme.thickness?.resolve(const <WidgetState>{}),
        TsundokuPalette.scrollbarWidth,
      );
      expect(data.scrollbarTheme.trackVisibility?.resolve({}), isFalse);
      expect(
        data.scrollbarTheme.trackVisibility?.resolve({WidgetState.hovered}),
        isTrue,
      );
      expect(
        data.scrollbarTheme.trackVisibility?.resolve({WidgetState.dragged}),
        isTrue,
      );
    });

    test('input-поля на --color-field (bg-surface)', () {
      expect(
        data.inputDecorationTheme.fillColor,
        TsundokuTheme.obsidian.roles.card,
      );
    });

    test('shared geometry and duration constants', () {
      expect(TsundokuPalette.radiusBox, 12.0);
      expect(TsundokuPalette.radiusField, 8.0);
      expect(TsundokuPalette.radiusSelector, 6.0);
      expect(TsundokuPalette.scrollbarWidth, 4.0);
      // ease-tap: cubic-bezier(0.2, 0, 0, 1).
      expect(TsundokuPalette.easeTap, const Cubic(0.2, 0, 0, 1));
      expect(TsundokuPalette.curveEnter, const Cubic(0.16, 1, 0.3, 1));
      expect(TsundokuPalette.durationViewFade, Workspace.settle);
      expect(TsundokuPalette.durationPopover, Workspace.quick);
    });

    test('buildTsundokuTheme с кастомными токенами подменяет палитру', () {
      final custom = buildTsundokuTheme(
        tokens: TsundokuTheme.obsidian.copyWith().lerp(
          TsundokuTheme.obsidian,
          0,
        ),
      );
      expect(custom.scaffoldBackgroundColor, TsundokuTheme.obsidian.bgCanvas);
    });
  });
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}
