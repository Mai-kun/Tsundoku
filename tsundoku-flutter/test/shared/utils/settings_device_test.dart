import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

class _Preferences implements SharedPreferences {
  final committed = <String, String>{};
  final cache = <String, String>{};
  final calls = <String>[];
  final first = Completer<void>();
  Completer<bool>? barrier;

  @override
  String? getString(String key) => cache[key];

  @override
  List<String>? getStringList(String key) => null;

  @override
  Future<void> reload() async {
    cache
      ..clear()
      ..addAll(committed);
  }

  @override
  Future<bool> setString(String key, String value) async {
    calls.add(value);
    cache[key] = value;
    if (!first.isCompleted) first.complete();
    final pending = barrier;
    barrier = null;
    if (pending != null && !await pending.future) return false;
    committed[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api extends TsundokuApi {
  _Api() : super(Dio(BaseOptions(baseUrl: 'https://test.invalid')));
  Map<String, dynamic>? snapshot;
  final patches = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>?> getUnifiedSettings() async => snapshot;

  @override
  Future<ReadingSettings> getReadingSettings() async =>
      throw StateError('offline');

  @override
  Future<ReadingSettings> saveReadingSettings(ReadingSettings settings) async =>
      settings;

  @override
  Future<Map<String, dynamic>?> patchUnifiedSettings(
    Map<String, dynamic> patch,
  ) async {
    patches.add(patch);
    return snapshot = {...?snapshot, ...patch};
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProviderContainer start(SharedPreferences prefs, _Api api) =>
      ProviderContainer.test(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          uiSettingsProvider.overrideWith(
            () => UiSettingsController(prefs, null, const Duration(days: 1)),
          ),
        ],
      );

  void activate(ProviderContainer container, String id) {
    container.read(serverSessionProvider.notifier).activate((
      profileId: id,
      url: 'https://test.invalid',
      token: null,
    ));
  }

  test(
    'device writes run in order and survive a new provider container',
    () async {
      final barrier = Completer<bool>();
      final prefs = _Preferences()..barrier = barrier;
      final api = _Api();
      final first = start(prefs, api);
      final ctrl = first.read(uiSettingsProvider.notifier);
      final earlier = ctrl.setLastView('history');
      await prefs.first.future;
      final later = ctrl.setLastView('stats');
      final other = ctrl.setStatusFilter('2');
      expect(prefs.calls, [jsonEncode('history')]);
      barrier.complete(false);
      await Future.wait([earlier, later, other]);
      expect(first.read(uiSettingsProvider).lastView, 'stats');
      expect(prefs.calls, ['"history"', '"stats"', '"2"']);
      await prefs.reload();
      final restarted = start(prefs, api);
      activate(restarted, 'two');
      await restarted.read(uiSettingsProvider.notifier).loadPersisted();
      expect(restarted.read(uiSettingsProvider).lastView, 'stats');
      expect(restarted.read(uiSettingsProvider).statusFilter, '2');
    },
  );

  test(
    'remote server snapshots cannot overwrite this device close action',
    () async {
      final prefs = _Preferences();
      final api = _Api()
        ..snapshot = {
          'window': {'closeBehavior': 'exit'},
        };
      final container = start(prefs, api);
      activate(container, 'remote');
      final ctrl = container.read(uiSettingsProvider.notifier);
      await ctrl.loadPersisted(localServer: false);
      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.ask,
      );
      expect(
        await ctrl.confirmCloseAction(
          OnCloseActionPref.tray,
          localServer: false,
        ),
        isTrue,
      );
      ctrl.setAutoExternalSearch(false);
      await ctrl.flushUnifiedSync();
      expect(api.patches.single.keys, ['sourcesAndSearch']);
      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.tray,
      );
      expect(prefs.committed['tsundoku_on_close_action'], 'tray');
    },
  );

  test('exit waits for device writes and locale failure never queues a rollback PATCH', () async {
    final barrier = Completer<bool>();
    final prefs = _Preferences()..barrier = barrier;
    final api = _Api();
    final container = ProviderContainer.test(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        uiSettingsProvider.overrideWith(() => UiSettingsController(prefs)),
        i18nProvider.overrideWith(() => I18nController(Locale.ru, prefs)),
      ],
    );
    final ctrl = container.read(uiSettingsProvider.notifier);
    await ctrl.loadUnified();
    final write = ctrl.setLastView('history');
    await prefs.first.future;
    var exited = false;
    final exiting = ctrl.flushPendingWrites().then((_) => exited = true);
    await Future<void>.value();
    expect(exited, isFalse);
    barrier.complete(true);
    await Future.wait([write, exiting]);
    expect(prefs.committed['tsundoku_last_view'], '"history"');
    prefs.barrier = Completer<bool>()..complete(false);
    await container.read(i18nProvider.notifier).setLocale(Locale.en);
    await ctrl.flushPendingWrites();
    expect(container.read(i18nProvider), Locale.ru);
    expect(container.read(toastStoreProvider).single.type, ToastType.error);
    expect(api.patches, isEmpty);
  });

  test('pending locale survives a patch response but never targets the next profile', () async {
    final prefs = _Preferences();
    final api = _Api();
    final container = ProviderContainer.test(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        uiSettingsProvider.overrideWith(() => UiSettingsController(prefs)),
        i18nProvider.overrideWith(() => I18nController(Locale.ru, prefs)),
      ],
    );
    final ctrl = container.read(uiSettingsProvider.notifier);
    await ctrl.loadUnified();
    final locale = container.read(i18nProvider.notifier);
    final first = Completer<bool>();
    prefs.barrier = first;
    final selection = locale.setLocale(Locale.en);
    ctrl.setAutoExternalSearch(false);
    await ctrl.flushUnifiedSync();
    first.complete(true);
    await selection;
    await ctrl.flushPendingWrites();
    expect(api.patches.last, {
      'appearance': {'language': 'en'},
    });
    final second = Completer<bool>();
    prefs.barrier = second;
    final later = locale.setLocale(Locale.ru);
    ctrl.resetUnified();
    activate(container, 'other');
    second.complete(true);
    await later;
    await ctrl.flushPendingWrites();
    expect(api.patches, hasLength(2));
  });

  test(
    'a rejected device write restores cache and state before retry',
    () async {
      final prefs = _Preferences();
      final container = start(prefs, _Api());
      final ctrl = container.read(uiSettingsProvider.notifier);
      await ctrl.setStatsScope('all');
      prefs.barrier = Completer<bool>()..complete(false);
      await ctrl.setStatsScope('completed');
      expect(container.read(uiSettingsProvider).statsScope, 'all');
      expect(container.read(toastStoreProvider).single.type, ToastType.error);
      expect(prefs.getString('stats_scope'), 'all');
      await ctrl.setStatsScope('completed');
      expect(prefs.committed['stats_scope'], 'completed');
    },
  );

  test(
    'profile data never seeds another profile or the startup locale',
    () async {
      SharedPreferences.setMockInitialValues({
        'tsundoku_import_presets': '{"old":{"lastUsername":"legacy"}}',
        'tsundoku_reading_book_page_minutes': '9',
      });
      final prefs = await SharedPreferences.getInstance();
      final api = _Api()
        ..snapshot = {
          'appearance': {'language': 'en'},
          'importPresets': {
            'old': {'lastUsername': 'one'},
          },
          'mediaDetail': {
            'voiceFavorites': {
              'watch': ['first'],
            },
          },
        };
      final container = start(prefs, api);
      activate(container, 'one');
      final ctrl = container.read(uiSettingsProvider.notifier);
      await ctrl.loadPersisted();
      expect(container.read(i18nProvider), Locale.en);
      expect(prefs.getString(storageKey), isNull);
      expect(ctrl.getVoiceOptions(VoiceOptionScope.watch).favorites, ['first']);
      await ctrl.setLastView('history');
      await ctrl.setReadingSpeed(4, 8);
      await ctrl.setImportPreset(
        'old',
        const ImportPreset(lastUsername: 'changed'),
      );
      await ctrl.setImportPreset(
        'next',
        const ImportPreset(lastUsername: 'also'),
      );
      await ctrl.flushUnifiedSync();
      expect(api.patches.single.keys, ['importPresets']);
      expect(api.patches.single['importPresets'].keys, ['old', 'next']);
      expect(prefs.getString('tsundoku_reading_book_page_minutes'), '9');
      expect(prefs.getString('tsundoku_import_presets'), contains('legacy'));
      ctrl.resetUnified();
      activate(container, 'two');
      api.snapshot = null;
      await ctrl.loadPersisted();
      expect(container.read(i18nProvider), Locale.ru);
      expect(container.read(uiSettingsProvider).lastView, 'history');
      expect(container.read(uiSettingsProvider).importPresets, isEmpty);
      expect(
        container.read(uiSettingsProvider).bookPageMinutes,
        defaultBookPageMinutes,
      );
      expect(ctrl.getVoiceOptions(VoiceOptionScope.watch).favorites, isEmpty);
      await container.read(i18nProvider.notifier).setLocale(Locale.en);
      await ctrl.flushUnifiedSync();
      expect(api.patches.last, {
        'appearance': {'language': 'en'},
      });
    },
  );
}
