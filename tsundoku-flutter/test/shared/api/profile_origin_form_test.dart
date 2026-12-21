import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/settings/tabs/desktop_tab.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/views/server_connect_view.dart';

const _first = 'https://first.invalid';
const _token = 'synthetic-prefill';

class _Storage implements ServerConnectionsStorage {
  ServerConnectionsData data = const ServerConnectionsData(
    activeProfileId: 'original',
    profiles: [
      ServerProfile(
        id: 'original',
        name: 'First',
        url: _first,
        apiToken: _token,
      ),
    ],
  );

  @override
  Future<List<String>> discoverLocalUrls() async => [];

  @override
  Future<ServerConnectionsData> load() async => data;

  @override
  Future<void> save(ServerConnectionsData data) async {
    this.data = data;
  }
}

Future<_Storage> _edit(
  WidgetTester tester, {
  required bool desktop,
  required ServerPinger pinger,
}) async {
  final storage = _Storage();
  final container = ProviderContainer.test(
    overrides: [
      serverConnectionsProvider.overrideWith(
        () => ServerConnectionsController(storage: storage, pinger: pinger),
      ),
    ],
  );
  await container.read(serverConnectionsProvider.notifier).resolveStartup();
  await tester.binding.setSurfaceSize(const Size(1440, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
        home: desktop
            ? const Scaffold(
                body: DesktopTab(section: DesktopTabSection.servers),
              )
            : const ServerConnectView(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip(t.serverConnect.edit));
  await tester.pumpAndSettle();
  return storage;
}

void main() {
  testWidgets('phone profile form exposes a labelled token visibility action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _edit(
      tester,
      desktop: false,
      pinger: (url, {apiToken}) async =>
          const ServerPingResult(ServerPingStatus.online),
    );
    final strings = ProviderScope.containerOf(
      tester.element(find.byType(ServerConnectView)),
    ).read(tProvider);
    final show = find.byTooltip(strings.appearance.showSecret);
    await tester.ensureVisible(show);
    await tester.pumpAndSettle();
    expect(tester.getSize(show).shortestSide, greaterThanOrEqualTo(48));
    await tester.tap(show);
    await tester.pumpAndSettle();
    expect(find.byTooltip(strings.appearance.hideSecret), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).obscureText,
      isFalse,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final desktop in [false, true]) {
    final form = desktop ? 'desktop' : 'startup';
    testWidgets('$form clears credentials before testing another origin', (
      tester,
    ) async {
      final requests = <bool>[];
      final storage = await _edit(
        tester,
        desktop: desktop,
        pinger: (url, {apiToken}) async {
          if (url == _first) {
            return const ServerPingResult(ServerPingStatus.online);
          }
          requests.add(apiToken == null);
          return const ServerPingResult(ServerPingStatus.unauthorized);
        },
      );
      final before = storage.data;
      final url = find.byType(TextField).at(1);
      String? token() => tester
          .widget<TextField>(find.byType(TextField).last)
          .controller
          ?.text;
      await tester.enterText(url, 'https://FIRST.invalid:443/');
      expect(token() == _token, isTrue);
      await tester.enterText(url, 'https://second.invalid');
      expect(token()?.isEmpty, isTrue);
      await tester.enterText(find.byType(TextField).last, 'synthetic-second');
      await tester.enterText(url, 'https://third.invalid');
      expect(token()?.isEmpty, isTrue);
      await tester.tap(find.text(t.serverConnect.connectAndSave));
      await tester.pumpAndSettle();
      expect(requests, [true]);
      expect(storage.data, same(before));

      // Explicitly re-entering a credential authorizes the displayed origin.
      await tester.enterText(find.byType(TextField).last, _token);
      await tester.tap(find.text(t.serverConnect.connectAndSave));
      await tester.pumpAndSettle();
      expect(requests, [true, false]);
      expect(storage.data, same(before));
    });
  }

  testWidgets('cancelling edit rejects late successful validation', (
    tester,
  ) async {
    final reply = Completer<ServerPingResult>();
    var validating = false;
    final storage = await _edit(
      tester,
      desktop: false,
      pinger: (url, {apiToken}) async {
        if (url == _first) {
          return const ServerPingResult(ServerPingStatus.online);
        }
        validating = true;
        return reply.future;
      },
    );
    final before = storage.data;
    await tester.enterText(find.byType(TextField).at(1), 'https://new.invalid');
    await tester.tap(find.text(t.serverConnect.connectAndSave));
    await tester.pump();
    expect(validating, isTrue);
    await tester.tap(find.text(t.serverConnect.cancel));
    await tester.pump();
    reply.complete(const ServerPingResult(ServerPingStatus.online));
    await tester.pumpAndSettle();
    expect(storage.data, same(before));
  });
}
