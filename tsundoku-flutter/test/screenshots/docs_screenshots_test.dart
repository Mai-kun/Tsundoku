import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/app/app.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/views/settings_view.dart';
import 'package:tsundoku_flutter/widgets/layout/background_jobs_modal.dart';
import 'package:tsundoku_flutter/widgets/media-detail/cover_manager_modal.dart';
import 'package:tsundoku_flutter/widgets/media-detail/fill_missing_modal.dart';
import 'package:tsundoku_flutter/widgets/media-detail/tabs/episodes_tab.dart';

part 'review_screenshots.dart';

/// Live jobs client without infinite SSE/periodic timers so `flutter test`
/// teardown invariants never trip while still pulling real NeedsReview rows.
class _LiveTestJobsClient extends JobsClientController {
  @override
  void connect() {
    unawaited(refreshPendingMatches());
    unawaited(syncJobs());
  }
}

void main() {
  final baseUrl = Platform.environment['TSUNDOKU_SCREENSHOT_BASE_URL'] ?? '';
  final outDir = Platform.environment['TSUNDOKU_SCREENSHOT_OUT_DIR'] ?? '';

  if (baseUrl.isEmpty || outDir.isEmpty) {
    test(
      'renders documentation screenshots',
      () {},
      skip: 'Requires an isolated server URL and screenshot output directory',
    );
    return;
  }

  final review = Platform.environment['TSUNDOKU_REVIEW_IDS'];
  setUpAll(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues(<String, Object>{
      'tsundoku_lang': 'ru',
      if (review != null)
        'tsundoku_visual_preferences': jsonEncode({
          'version': 1,
          'palette':
              Platform.environment['TSUNDOKU_REVIEW_PALETTE'] ?? 'graphite',
          'brightness':
              Platform.environment['TSUNDOKU_REVIEW_BRIGHTNESS'] ?? 'dark',
        }),
    });
    Future<void> loadFontIfPresent(String family, List<String> paths) async {
      final loader = FontLoader(family);
      var added = false;
      for (final p in paths) {
        final f = File(p);
        if (f.existsSync()) {
          final bytes = f.readAsBytesSync();
          if (bytes.isNotEmpty) {
            loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
            added = true;
          }
        }
      }
      if (added) {
        try {
          await loader.load();
        } catch (_) {}
      }
    }

    await loadFontIfPresent('serif', <String>[
      r'C:\Windows\Fonts\georgia.ttf',
      'assets/fonts/Inter-Regular.ttf',
    ]);
    await loadFontIfPresent('monospace', <String>[
      r'C:\Windows\Fonts\consola.ttf',
      'assets/fonts/Inter-Regular.ttf',
    ]);
    await loadFontIfPresent('Segoe UI Emoji', <String>[
      r'C:\Windows\Fonts\seguiemj.ttf',
    ]);
    await loadFontIfPresent('Yu Gothic', <String>[
      r'C:\Windows\Fonts\YuGothR.ttc',
    ]);
  });

  Future<void> pumpReal(
    WidgetTester tester, {
    Duration wait = const Duration(milliseconds: 120),
    int steps = 4,
  }) async {
    for (var i = 0; i < steps; i++) {
      await tester.runAsync(() => Future<void>.delayed(wait));
      await tester.pump(wait);
    }
  }

  Future<void> precacheAllVisibleImages(WidgetTester tester) async {
    final images = find.byType(Image).evaluate().toList();
    if (images.isEmpty) return;
    await tester.runAsync(() async {
      await Future.wait([
        for (final el in images)
          precacheImage(
            (el.widget as Image).image,
            el,
          ).timeout(const Duration(seconds: 8)).catchError((Object _) {}),
      ]);
    });
    await tester.pump(const Duration(milliseconds: 32));
  }

  Future<void> waitForSettledAndImages(
    WidgetTester tester, {
    Duration timeout = const Duration(seconds: 12),
    bool allowRunningTicker = false,
  }) async {
    final sw = Stopwatch()..start();
    while (sw.elapsed < timeout) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await precacheAllVisibleImages(tester);
      final spinners = find.byType(CircularProgressIndicator).evaluate().length;
      if (spinners == 0 && sw.elapsedMilliseconds >= 450) {
        break;
      }
    }
    await precacheAllVisibleImages(tester);
    if (!allowRunningTicker) {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    } else {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }
  }

  double maxVerticalScrollExtent(WidgetTester tester) {
    var maxExtent = 0.0;
    for (final el in find.byType(Scrollable).evaluate()) {
      final state = (el as StatefulElement).state as ScrollableState;
      final dir = state.axisDirection;
      if (dir == AxisDirection.down || dir == AxisDirection.up) {
        final pos = state.position;
        if (pos.hasContentDimensions && pos.maxScrollExtent > maxExtent) {
          maxExtent = pos.maxScrollExtent;
        }
      }
    }
    return maxExtent;
  }

  Future<void> saveScreenshot(
    WidgetTester tester,
    String fileName, {
    bool expandVertical = false,
    bool allowRunningTicker = false,
    double initialHeight = 1080.0,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = Size(1920, initialHeight);
    await tester.pump(const Duration(milliseconds: 32));

    await waitForSettledAndImages(
      tester,
      allowRunningTicker: allowRunningTicker,
    );

    if (expandVertical) {
      var currentHeight = 1080.0;
      for (var pass = 0; pass < 3; pass++) {
        final extra = maxVerticalScrollExtent(tester);
        if (extra <= 1.0) break;
        currentHeight = math.max(
          1080.0,
          (currentHeight + extra + 16).ceilToDouble(),
        );
        tester.view.physicalSize = Size(1920, currentHeight);
        await tester.pump(const Duration(milliseconds: 32));
        await waitForSettledAndImages(
          tester,
          allowRunningTicker: allowRunningTicker,
        );
      }
    }

    final finder = find.byType(MaterialApp);
    final ui.Image image = await captureImage(finder.evaluate().single);
    final byteData = await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.png),
    );
    image.dispose();
    final bytes = byteData!.buffer.asUint8List();
    final outPath = '$outDir${Platform.pathSeparator}$fileName';
    Directory(outDir).createSync(recursive: true);
    File(outPath).writeAsBytesSync(bytes);
    // Reset to standard 1920x1080 before next navigation.
    tester.view.physicalSize = const Size(1920, 1080);
    await tester.pump(const Duration(milliseconds: 32));
    // ignore: avoid_print
    print('  ✓ Captured $fileName (${image.width}x${image.height})');
  }

  Future<void> tapText(
    WidgetTester tester,
    String label, {
    bool containing = false,
    bool warnIfMissed = true,
  }) async {
    final finder = containing ? find.textContaining(label) : find.text(label);
    expect(
      finder,
      findsWidgets,
      reason: 'Missing screenshot navigation target: $label',
    );
    await tester.ensureVisible(finder.first);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.tap(finder.first, warnIfMissed: warnIfMissed);
    await pumpReal(tester);
  }

  if (review != null) {
    testWidgets('capture review with synthetic library', (tester) async {
      expect(Uri.parse(baseUrl).host, '127.0.0.1');
      await _captureReview(
        tester,
        baseUrl,
        outDir,
        (jsonDecode(review) as Map).cast<String, String>(),
        (tester) => pumpReal(tester),
      );
    }, timeout: const Timeout(Duration(minutes: 25)));
    return;
  }
  testWidgets('capture all 31 docs screenshots', (tester) async {
    final t = translationsFor(Locale.ru);
    final prefs = await tester.runAsync(() => SharedPreferences.getInstance());

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiBaseUrlProvider.overrideWith(() => ApiBaseUrlController(baseUrl)),
          uiSettingsProvider.overrideWith(() => UiSettingsController(prefs!)),
          jobsClientProvider.overrideWith(_LiveTestJobsClient.new),
        ],
        child: const TsundokuApp(),
      ),
    );

    await pumpReal(tester, wait: const Duration(milliseconds: 200), steps: 5);

    // 1. 01_home.png
    await saveScreenshot(tester, '01_home.png', expandVertical: true);

    // 2. 02_category_series.png
    await tapText(tester, t.navigation.tvshow);
    await saveScreenshot(
      tester,
      '02_category_series.png',
      expandVertical: true,
    );

    // 3. 03_stats_summary.png
    await tapText(tester, t.navigation.stats);
    await saveScreenshot(tester, '03_stats_summary.png', expandVertical: true);

    // 4. 04_stats_taste_profile.png
    await tapText(tester, t.stats.tabTaste);
    await saveScreenshot(
      tester,
      '04_stats_taste_profile.png',
      expandVertical: true,
    );

    // 5. 05_lists.png
    await tapText(tester, t.navigation.lists);
    await saveScreenshot(tester, '05_lists.png', expandVertical: true);

    // 6. 06_lists_create_regular.png
    await tapText(tester, t.views.listCreate);
    await saveScreenshot(
      tester,
      '06_lists_create_regular.png',
      expandVertical: false,
    );

    // 7. 07_lists_create_smart.png
    await tapText(tester, t.views.listTypeSmart);
    // Expand viewport so SmartListBuilder inside 0.85*height modal fits completely
    final smartExtra = maxVerticalScrollExtent(tester);
    final smartHeight = smartExtra > 1.0
        ? (1080.0 + smartExtra / 0.80 + 48).ceilToDouble()
        : 1080.0;
    await saveScreenshot(
      tester,
      '07_lists_create_smart.png',
      expandVertical: false,
      initialHeight: smartHeight,
    );
    // Close CreateListModal via Cancel button
    await tapText(tester, t.views.listModal.cancel);

    // 8. 08_history_chronicle.png
    await tapText(tester, t.navigation.history);
    await saveScreenshot(
      tester,
      '08_history_chronicle.png',
      expandVertical: true,
    );

    // 9. 09_history_activity.png
    await tapText(tester, t.views.tabActivity);
    await saveScreenshot(
      tester,
      '09_history_activity.png',
      expandVertical: true,
    );

    // 10. 10_calendar_feed.png
    await tapText(tester, t.navigation.calendar);
    await saveScreenshot(tester, '10_calendar_feed.png', expandVertical: true);

    // 11. 11_calendar_grid.png
    await tapText(tester, t.views.calendarViewMonth);
    await saveScreenshot(tester, '11_calendar_grid.png', expandVertical: true);

    // 12. 12_goals.png
    await tapText(tester, t.navigation.goals);
    await saveScreenshot(tester, '12_goals.png', expandVertical: true);

    // 13–21. Route to the settings subpages and embedded sections.
    await tapText(tester, t.navigation.settings);
    final settings = tester.state<SettingsViewState>(find.byType(SettingsView));
    for (final (tab, image) in [
      (SettingsTab.sources, '13_settings_sources.png'),
      (SettingsTab.search, '14_settings_search.png'),
      (SettingsTab.backup, '15_settings_backup.png'),
      (SettingsTab.importTab, '16_settings_import.png'),
      (SettingsTab.reading, '17_settings_reading.png'),
      (SettingsTab.update, '18_settings_update.png'),
      (SettingsTab.storage, '19_settings_storage.png'),
      (SettingsTab.appearance, '20_settings_appearance.png'),
      (SettingsTab.desktop, '21_settings_desktop.png'),
    ]) {
      settings.setTab(tab, fromSearch: true);
      await pumpReal(tester);
      expect(settings.activeTab, tab);
      await saveScreenshot(tester, image, expandVertical: true);
    }

    // 22-29. Noragami Detail + Tabs + Modals
    await tapText(tester, t.navigation.home);
    await waitForSettledAndImages(tester);
    await tapText(tester, 'Бездомный бог');

    // 22. 22_detail_noragami_overview.png
    await saveScreenshot(
      tester,
      '22_detail_noragami_overview.png',
      expandVertical: true,
    );

    // 23. 23_detail_noragami_episodes.png
    await tapText(tester, t.detail.tabEpisodes, containing: true);
    await saveScreenshot(
      tester,
      '23_detail_noragami_episodes.png',
      expandVertical: true,
    );

    // 24. 24_detail_noragami_gallery.png
    await tapText(tester, t.detail.tabGallery, containing: true);
    await saveScreenshot(
      tester,
      '24_detail_noragami_gallery.png',
      expandVertical: true,
    );

    // 25. 25_detail_noragami_related.png
    await tapText(tester, t.detail.tabRelatedMedia, containing: true);
    await saveScreenshot(
      tester,
      '25_detail_noragami_related.png',
      expandVertical: true,
    );

    // 26. 26_detail_noragami_recommendations.png
    await tapText(tester, t.detail.tabRecommendations, containing: true);
    await saveScreenshot(
      tester,
      '26_detail_noragami_recommendations.png',
      expandVertical: true,
    );

    // Return to Overview tab for sidebar modals
    await tapText(tester, t.detail.tabOverview, containing: true);

    // 27. 27_detail_noragami_edit_workspace.png
    await tapText(tester, t.detailModal.edit);
    await saveScreenshot(
      tester,
      '27_detail_noragami_edit_workspace.png',
      expandVertical: false,
      allowRunningTicker: true,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pumpReal(tester);

    // 28. 28_detail_noragami_fill_missing.png
    final more = find.byKey(const ValueKey('detail-actions-more'));
    await tester.ensureVisible(more);
    await pumpReal(tester);
    await tester.tap(more);
    await pumpReal(tester);
    await tapText(tester, t.detail.fillMissing);
    final fillMissing = find.byType(FillMissingModal);
    expect(fillMissing, findsOneWidget);
    await saveScreenshot(
      tester,
      '28_detail_noragami_fill_missing.png',
      expandVertical: false,
    );
    await tester.tap(
      find.descendant(
        of: fillMissing,
        matching: find.text(t.detail.fillMissingCancel),
      ),
    );
    await pumpReal(tester);
    expect(fillMissing, findsNothing);

    // 29. 29_detail_noragami_covers.png
    await tester.tap(more);
    await pumpReal(tester);
    await tester.tap(find.text(t.coversModal.openCovers).hitTestable().last);
    await pumpReal(tester);
    final covers = find.byType(CoverManagerModal);
    expect(covers, findsOneWidget);
    await pumpReal(tester, wait: const Duration(milliseconds: 550), steps: 6);
    await saveScreenshot(
      tester,
      '29_detail_noragami_covers.png',
      expandVertical: false,
    );
    // Close CoverManagerModal
    await tester.tap(
      find.descendant(of: covers, matching: find.byIcon(LucideIcons.x)),
    );
    await pumpReal(tester);
    expect(covers, findsNothing);

    // 30. 30_search_modal_noragami.png
    await tapText(tester, t.header.searchButton);
    final searchModal = find.byKey(const ValueKey('omni-search-modal'));
    final searchField = find.descendant(
      of: searchModal,
      matching: find.byType(TextField),
    );
    await tester.enterText(searchField, 'Noragami');
    await pumpReal(tester);
    expect(
      find.descendant(of: searchModal, matching: find.text('Бездомный бог')),
      findsWidgets,
    );
    await saveScreenshot(
      tester,
      '30_search_modal_noragami.png',
      expandVertical: false,
    );
    // Close SearchModal
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pumpReal(tester);
    expect(searchModal, findsNothing);

    // 31. 31_jobs_review_modal.png
    final activityBtn = find.byTooltip(t.activity.open);
    await tester.tap(activityBtn.first);
    await pumpReal(tester);
    final pendingPrefix = t.backgroundJobs
        .pendingCount(count: 0)
        .split('0')
        .first
        .trim();
    final pendingBtn = find.textContaining(pendingPrefix);
    await tester.tap(pendingBtn.first);
    await pumpReal(tester);
    final reviewTab = find.text(t.backgroundJobs.tabReview);
    if (reviewTab.evaluate().isNotEmpty) {
      await tester.tap(reviewTab.last);
      await pumpReal(tester);
    }
    expect(find.byType(BackgroundJobsModal), findsOneWidget);
    await saveScreenshot(
      tester,
      '31_jobs_review_modal.png',
      expandVertical: false,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pumpReal(tester);

    // Unmount widget tree cleanly before teardown so all controllers/timers dispose,
    // and advance FakeAsync clock past dart:io HttpClient idle keep-alive timers.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });
}
