import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/network_activity.dart';
import 'package:tsundoku_flutter/shared/api/offline_mode.dart';

import 'dart:convert';

import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/widgets/layout/header.dart';

class _NoopJobs extends JobsClientController {
  @override
  void connect() {}

  @override
  Future<void> refreshPendingMatches() async {}
}

/// Widget-тесты `Header.svelte`: заголовок, центральный поиск (шторка sm),
/// офлайн-бейдж, селектор языка, Power, спиннер обновления.
void main() {
  late ProviderContainer container;
  var searched = 0;
  var exited = 0;

  Future<void> pumpHeader(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    String title = 'Аниме',
    double textScale = 1,
    VoidCallback? onBack,
    VoidCallback? onForward,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    searched = 0;
    exited = 0;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: SizedBox(
              height: 64,
              child: Header(
                title: title,
                onBack: onBack,
                onForward: onForward,
                onSearch: () => searched += 1,
                onExitClick: () => exited += 1,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  setUp(() {
    container = ProviderContainer(
      overrides: [jobsClientProvider.overrideWith(_NoopJobs.new)],
    );
    addTearDown(container.dispose);
  });

  testWidgets('history, search and power use a common desktop action size', (
    tester,
  ) async {
    await pumpHeader(tester, onBack: () {});
    final back = find.widgetWithIcon(IconButton, LucideIcons.arrowLeft);
    final power = find.widgetWithIcon(TsundokuButton, LucideIcons.power);
    final search = find.widgetWithIcon(TsundokuButton, LucideIcons.search);
    final target = tester.getSize(back);
    expect(target.height, inInclusiveRange(36, 40));
    expect(target.width, target.height);
    expect(tester.getSize(power), target);
    expect(tester.getSize(search).height, target.height);
    expect(tester.getCenter(power).dy, tester.getCenter(back).dy);
    for (final icon in [
      LucideIcons.power,
      LucideIcons.languages,
      LucideIcons.search,
    ]) {
      expect(
        tester.widget<Icon>(find.byIcon(icon)).size,
        inInclusiveRange(18, 20),
      );
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('search stays compact and aligned with activity on resize', (
    tester,
  ) async {
    final search = find.widgetWithIcon(TsundokuButton, LucideIcons.search);
    final activity = find.widgetWithIcon(TsundokuButton, LucideIcons.activity);
    for (final width in [1440.0, 1024.0, 1023.0, 768.0]) {
      await pumpHeader(tester, size: Size(width, 900), onBack: () {});
      final button = tester.getRect(search);
      final adjacent = tester.getRect(activity);
      if (width == 768) {
        expect(button.width, inInclusiveRange(224, 319));
      } else {
        expect(button.width, inInclusiveRange(320, 360));
      }
      expect(button.center.dy, adjacent.center.dy);
      expect(adjacent.left - button.right, Workspace.related);
      expect(find.text('Ctrl K'), findsOneWidget);
      await tester.tap(search);
      expect(searched, 1);
      expect(tester.takeException(), isNull);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('рендерит заголовок, поиск с Ctrl K, язык RU, Power', (
    tester,
  ) async {
    await pumpHeader(tester);
    expect(find.text('Аниме'), findsOneWidget);
    expect(find.text('Поиск тайтлов'), findsOneWidget);
    expect(find.text('Ctrl K'), findsOneWidget);
    expect(find.text('RU'), findsOneWidget);
    expect(find.byIcon(LucideIcons.power), findsOneWidget);
    expect(find.byIcon(LucideIcons.languages), findsOneWidget);
  });

  testWidgets('wide header exposes only available history actions', (
    tester,
  ) async {
    final back = find.widgetWithIcon(IconButton, LucideIcons.arrowLeft);
    final forward = find.widgetWithIcon(IconButton, LucideIcons.arrowRight);
    var steps = 0;
    await pumpHeader(tester);
    expect(back, findsNothing);
    expect(forward, findsNothing);

    await pumpHeader(tester, onBack: () => steps--);
    expect(tester.widget<IconButton>(back).tooltip, 'Назад — Alt+←');
    expect(tester.widget<IconButton>(forward).tooltip, 'Вперёд — Alt+→');
    expect(tester.widget<IconButton>(forward).onPressed, isNull);
    await tester.tap(back);
    expect(steps, -1);

    await pumpHeader(tester, onForward: () => steps++);
    expect(tester.widget<IconButton>(back).onPressed, isNull);
    await tester.tap(forward);
    expect(steps, 0);

    await pumpHeader(
      tester,
      size: const Size(500, 900),
      onBack: () => steps--,
      onForward: () => steps++,
    );
    expect(back, findsNothing);
    expect(forward, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('тап по поиску → onSearch', (tester) async {
    await pumpHeader(tester);
    await tester.tap(find.text('Поиск тайтлов'));
    expect(searched, 1);
  });

  testWidgets('тап по Power → onExitClick', (tester) async {
    await pumpHeader(tester);
    await tester.tap(find.byIcon(LucideIcons.power));
    expect(exited, 1);
  });

  testWidgets('офлайн-режим → amber-бейдж «Офлайн»', (tester) async {
    container
        .read(offlineModeProvider.notifier)
        .refresh(
          OfflineModeResponse.fromJson({
            'offlineMode': true,
            'hasDatabases': false,
          }),
        );
    await pumpHeader(tester);
    expect(find.text('Офлайн'), findsOneWidget);
    expect(find.byIcon(LucideIcons.cloudOff), findsOneWidget);
  });

  testWidgets('a narrow offline header reserves room for status and controls', (
    tester,
  ) async {
    const title = 'A very long library section name';
    container
        .read(offlineModeProvider.notifier)
        .refresh(
          OfflineModeResponse.fromJson({
            'offlineMode': true,
            'hasDatabases': false,
          }),
        );
    final activity = container.read(networkActivityProvider.notifier);
    activity.begin();
    await pumpHeader(
      tester,
      size: const Size(320, 800),
      title: title,
      textScale: 1.8,
    );
    final heading = tester.getRect(find.text(title));
    final status = tester.getRect(find.byIcon(LucideIcons.cloudOff));
    expect(heading.width, greaterThan(0));
    expect(heading.right, lessThan(status.left));
    expect(tester.widget<Text>(find.text(title)).semanticsLabel, title);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(LucideIcons.search));
    await tester.tap(find.byIcon(LucideIcons.power));
    expect((searched, exited), (1, 1));
    activity.end();
    await tester.pumpAndSettle();
  });

  testWidgets('phone header reflows long titles above stable touch actions', (
    tester,
  ) async {
    searched = 0;
    exited = 0;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final activity = container.read(networkActivityProvider.notifier);
    for (final (width, title) in [
      (320.0, 'Карточка медиа'),
      (390.0, 'Consumption history'),
    ]) {
      tester.view.physicalSize = Size(width, 800);
      for (final scale in [1.0, 2.0]) {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: ThemeData(platform: TargetPlatform.android),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Header(
                      title: title,
                      onSearch: () => searched++,
                      onExitClick: () => exited++,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final heading = tester.getRect(find.text(title));
        expect(heading.left, Workspace.inset);
        final buttons = find.byType(TsundokuButton);
        expect(buttons, findsNWidgets(3));
        for (final button in tester.widgetList<TsundokuButton>(buttons)) {
          expect(button.variant, ButtonVariant.ghost);
          expect(tester.getSize(find.byWidget(button)), const Size(48, 48));
        }
        final search = find.byIcon(LucideIcons.search);
        final power = find.byIcon(LucideIcons.power);
        final position = tester.getCenter(search);
        if (scale == 2) expect(position.dy, greaterThan(heading.bottom));
        expect(tester.getCenter(power).dx, lessThan(width - 24));
        activity.begin();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.getCenter(search), position);
        activity.end();
        await tester.pumpAndSettle();
        await tester.tap(search);
        await tester.tap(power);
        expect(tester.takeException(), isNull);
      }
    }
    expect((searched, exited), (4, 4));
  });

  testWidgets('активные задачи → спиннер обновления', (tester) async {
    container
        .read(jobsClientProvider.notifier)
        .applyJson(
          jsonEncode({
            'jobId': 'j1',
            'title': 'T',
            'progressPercent': 10,
            'currentStep': 'step',
            'status': 'Running',
            'startedAt': '2024-01-01T00:00:00Z',
          }),
        );
    await pumpHeader(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // Таймеры задач гасим до teardown.
    container.read(jobsClientProvider.notifier).disconnect();
    await tester.pump(const Duration(seconds: 70));
  });

  for (final terminal in ['Completed', 'Failed', 'Cancelled']) {
    testWidgets('header handles progress and settles after $terminal', (
      tester,
    ) async {
      final jobs = container.read(jobsClientProvider.notifier);
      void publish(String status, int progress) {
        jobs.applyJson(
          jsonEncode({
            'jobId': 'activity',
            'title': 'T',
            'progressPercent': progress,
            'currentStep': 'step',
            'status': status,
            'startedAt': '2024-01-01T00:00:00Z',
          }),
        );
      }

      if (terminal == 'Completed') publish('Running', 10);
      await pumpHeader(tester);
      if (terminal != 'Completed') {
        publish('Running', 10);
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 1));
      var title = tester.widget(find.text('Аниме'));
      var icon = tester.widget(find.byIcon(LucideIcons.activity));
      final spin = tester.widget<RotationTransition>(
        find.ancestor(
          of: find.byIcon(LucideIcons.activity),
          matching: find.byType(RotationTransition),
        ),
      );
      final turns = spin.turns.value;
      var titleUpdates = 0;
      var iconUpdates = 0;
      for (final progress in [20, 40, 60]) {
        publish('Running', progress);
        await tester.pump(const Duration(milliseconds: 100));
        final nextTitle = tester.widget(find.text('Аниме'));
        final nextIcon = tester.widget(find.byIcon(LucideIcons.activity));
        if (nextTitle != title) titleUpdates++;
        if (nextIcon != icon) iconUpdates++;
        title = nextTitle;
        icon = nextIcon;
      }
      expect(spin.turns.value, isNot(turns));
      publish(terminal, 100);
      await tester.pump();
      // Start the outgoing switcher ticker, then advance beyond its fade.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      jobs.disconnect();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        (titleUpdates, iconUpdates, tester.binding.transientCallbackCount),
        (0, 0, 0),
      );
    });
  }

  testWidgets('rapid network activity changes finish with the indicator idle', (
    tester,
  ) async {
    await pumpHeader(tester);
    final activity = container.read(networkActivityProvider.notifier);
    for (var i = 0; i < 3; i++) {
      activity.begin();
      await tester.pump(const Duration(milliseconds: 16));
      activity.end();
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('селектор языка: выбор EN → локаль меняется', (tester) async {
    SharedPreferences.setMockInitialValues({storageKey: 'ru'});
    await pumpHeader(tester);
    // Триггер языка — текст RU.
    await tester.tap(find.text('RU'));
    await tester.pump(const Duration(milliseconds: 300));
    // Поповер: опции RU/EN.
    expect(find.text('EN'), findsWidgets);
    // Выбор EN (опция в поповере — вторая находка).
    final enFinder = find.widgetWithText(GestureDetector, 'EN');
    await tester.tap(enFinder.last, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(i18nProvider).wire, 'en');
    expect((await SharedPreferences.getInstance()).getString(storageKey), 'en');
  });

  testWidgets('компактный (<640px) → icon-only поиск', (tester) async {
    await pumpHeader(tester, size: const Size(500, 900));
    // Полная кнопка скрыта, иконка остаётся.
    expect(find.text('Поиск тайтлов'), findsNothing);
    expect(find.byIcon(LucideIcons.search), findsOneWidget);
    // Тап по иконке → onSearch (hover не нужен: icon-only кнопка).
    final center = tester.getCenter(find.byIcon(LucideIcons.search));
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      pointer: 7,
    );
    await gesture.addPointer(location: center);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(center);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byIcon(LucideIcons.search));
    expect(searched, 1);
  });

  testWidgets(
    'поиск в Header использует общий размер кнопки без нижнего падинга в Tooltip',
    (tester) async {
      await pumpHeader(tester);
      final searchButtonFinder = find.ancestor(
        of: find.text('Поиск тайтлов'),
        matching: find.byType(TsundokuButton),
      );
      final searchTooltipFinder = find.ancestor(
        of: searchButtonFinder,
        matching: find.byType(Tooltip),
      );
      final buttonRect = tester.getRect(searchButtonFinder);
      final tooltipRect = tester.getRect(searchTooltipFinder);
      final context = tester.element(searchButtonFinder);
      expect(buttonRect.height, TsundokuTheme.of(context).target(context));
      expect(tooltipRect.height, buttonRect.height);
      expect(tooltipRect.bottom, buttonRect.bottom);
    },
  );
}
