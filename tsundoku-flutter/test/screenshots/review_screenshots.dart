part of 'docs_screenshots_test.dart';

// Use the documentation harness with a fixed viewport and overlapping scroll
// positions. Navigation setup is intentionally separate from interaction tests.
Future<void> _captureReview(
  WidgetTester tester,
  String url,
  String out,
  Map<String, String> ids,
  Future<void> Function(WidgetTester) settle,
) async {
  final mobile = Platform.environment['TSUNDOKU_REVIEW_SIZE'] == 'mobile';
  final selected = RegExp(
    Platform.environment['TSUNDOKU_REVIEW_FILTER'] ?? '.*',
  );
  final prefs = await tester.runAsync(() => SharedPreferences.getInstance());
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = mobile
      ? const Size(412, 892)
      : const Size(1440, 900);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiBaseUrlProvider.overrideWith(() => ApiBaseUrlController(url)),
        uiSettingsProvider.overrideWith(() => UiSettingsController(prefs!)),
        jobsClientProvider.overrideWith(_LiveTestJobsClient.new),
      ],
      child: const TsundokuApp(),
    ),
  );
  await settle(tester);
  await settle(tester);
  final finder = find.byType(MaterialApp);
  Future<void> snapshot(String name) async {
    await tester.pump(const Duration(milliseconds: 260));
    final image = await captureImage(finder.evaluate().single);
    try {
      final bytes = await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.png),
      );
      File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
    debugPrint('Captured $name');
  }

  Future<void> page(String name) async {
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 350));
    final scrolls =
        tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .map((s) => s.position)
            .where(
              (p) =>
                  p.hasContentDimensions &&
                  p.axis == Axis.vertical &&
                  p.viewportDimension > 250 &&
                  p.maxScrollExtent > 0,
            )
            .toList()
          ..sort((a, b) => b.viewportDimension.compareTo(a.viewportDimension));
    if (scrolls.isEmpty) {
      await snapshot(name);
      return;
    }
    // A detail sidebar and the main article scroll independently.
    for (final (index, p) in scrolls.indexed) {
      if (!(p.context.notificationContext?.mounted ?? false)) continue;
      final section = index == 0 ? name : '$name-pane-${index + 1}';
      p.jumpTo(p.minScrollExtent);
      await settle(tester);
      for (int i = 1; ; i++) {
        if (index == 0 || i > 1) {
          await snapshot('$section-${i.toString().padLeft(2, "0")}');
        }
        if (p.extentAfter < 1) break;
        expect(i, lessThan(80), reason: 'Unbounded scroll in $name');
        p.jumpTo(
          math.min(p.pixels + p.viewportDimension * .9, p.maxScrollExtent),
        );
        await settle(tester);
      }
      p.jumpTo(p.minScrollExtent);
      await tester.pump();
    }
  }

  final dynamic router = tester.state(
    find.byWidgetPredicate((w) => w.runtimeType.toString() == '_AppRouter'),
  );
  final categories = ids.keys.where((id) => id != 'franchise');
  for (final view in [
    'home',
    ...categories,
    'lists',
    'goals',
    'calendar',
    'history',
    'stats',
  ]) {
    if (!selected.hasMatch(view)) continue;
    router.navigate(view);
    await page(view);
  }
  for (final category in categories) {
    final name = 'detail-$category';
    final series = category == 'anime' || category == 'tvshow';
    final captureEpisodes =
        series &&
        (selected.hasMatch('seasons') || selected.hasMatch('$name-episodes'));
    if (!selected.hasMatch(name) && !captureEpisodes) continue;
    router.openDetailById(ids[category]);
    await settle(tester);
    if (selected.hasMatch(name)) await page(name);
    // Seasons require a selected series. Navigate through the visible tab
    // instead of opening the legacy view without a show ID.
    if (captureEpisodes) {
      final label = translationsFor(Locale.ru).detail.tabEpisodes;
      final tab = find.textContaining(label).first;
      await tester.ensureVisible(tab);
      await tester.pump();
      await tester.tap(tab);
      await settle(tester);
      final episodes = tester.widget<EpisodesTab>(find.byType(EpisodesTab));
      expect(episodes.seasons, isNotEmpty);
      expect(episodes.episodesBySeason.expand((s) => s.episodes), isNotEmpty);
      await page('$name-episodes');
    }
    if (category == 'anime' && selected.hasMatch(name)) {
      final t = translationsFor(Locale.ru);
      for (final entry in {
        'gallery': t.detail.tabGallery,
        'related': t.detail.tabRelatedMedia,
        'recommendations': t.detail.tabRecommendations,
      }.entries) {
        final tab = find.textContaining(entry.value);
        if (tab.evaluate().isEmpty) continue;
        await tester.ensureVisible(tab.first);
        await tester.pump();
        await tester.tap(tab.first);
        await page('$name-${entry.key}');
      }
    }
  }
  if (selected.hasMatch('franchise')) {
    router.openFranchise(ids['franchise']);
    await page('franchise');
  }
  for (final tab in SettingsTab.values) {
    final name = 'settings-${tab.wire}';
    if (!selected.hasMatch(name)) continue;
    router.navigate('settings');
    await settle(tester);
    final settings = tester.state<SettingsViewState>(find.byType(SettingsView));
    settings.setTab(tab, fromSearch: true);
    await settle(tester);
    expect(settings.activeTab, tab);
    await page(name);
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 30));
}
