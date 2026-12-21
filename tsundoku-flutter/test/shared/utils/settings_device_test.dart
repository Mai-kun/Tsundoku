import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color, ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/shared/utils/settings_jsonc_file_types.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

class _Preferences implements SharedPreferences {
  final committed = <String, String>{};
  final cache = <String, String>{};
  final calls = <String>[];
  final first = Completer<void>();
  Completer<bool>? barrier;
  bool rejectReload = false;

  @override
  String? getString(String key) => cache[key];

  @override
  List<String>? getStringList(String key) => null;

  @override
  Future<void> reload() async {
    if (rejectReload) throw StateError('offline');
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

class _Mirror implements SettingsJsoncFileStore {
  final writes = <String>[];

  @override
  String get path => 'synthetic';

  @override
  Future<String?> read() async => null;

  @override
  Future<bool> write(String content) async {
    writes.add(content);
    return true;
  }
}

class _Api extends TsundokuApi {
  _Api() : super(Dio(BaseOptions(baseUrl: 'https://test.invalid')));
  Map<String, dynamic>? snapshot;
  final patches = <Map<String, dynamic>>[];
  Completer<Map<String, dynamic>>? response;

  @override
  Future<Map<String, dynamic>?> getUnifiedSettings() async {
    final pending = response;
    if (pending != null) return pending.future;
    return snapshot;
  }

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

  ProviderContainer start(
    SharedPreferences prefs,
    _Api api, [
    _Mirror? mirror,
  ]) => ProviderContainer.test(
    overrides: [
      apiClientProvider.overrideWithValue(api),
      uiSettingsProvider.overrideWith(
        () => UiSettingsController(
          prefs,
          mirror ?? _Mirror(),
          const Duration(days: 1),
        ),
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

  const key = 'tsundoku_visual_preferences';
  const defaults = VisualPreferences();
  const custom = VisualPreferences(
    brightness: ThemeMode.system,
    palette: PaletteFamily.catppuccin,
    flavor: CatFlavor.frappe,
    accentSource: AccentSource.custom,
    customAccent: Color(0xFF473BB8),
    surface: SurfaceTreatment.deepBlack,
    density: InterfaceDensity.comfortable,
    motion: MotionPreference.reduced,
    artwork: true,
  );

  test(
    'legacy theme is untouched, explicit device choices survive restart',
    () async {
      final prefs = _Preferences();
      prefs.committed['tsundoku_theme'] = '"obsidian"';
      prefs.committed['tsundoku_last_view'] = '"history"';
      await prefs.reload();
      final api = _Api();
      final container = start(prefs, api);
      expect(container.read(uiSettingsProvider).visualPreferences, defaults);
      expect(prefs.calls, isEmpty);
      final ctrl = container.read(uiSettingsProvider.notifier);
      await ctrl.saveVisualPreferences(custom);
      expect(prefs.calls, hasLength(1));
      expect(jsonDecode(prefs.committed[key]!), {
        'version': 1,
        'brightness': 'system',
        'palette': 'catppuccin',
        'flavor': 'frappe',
        'accentSource': 'custom',
        'customAccent': '#473BB8',
        'surface': 'deepBlack',
        'density': 'comfortable',
        'motion': 'reduced',
        'artwork': true,
      });
      final system = custom.copyWith(accentSource: AccentSource.system);
      await ctrl.saveVisualPreferences(system);
      await prefs.reload();
      final restarted = start(prefs, api);
      activate(restarted, 'remote');
      final state = restarted.read(uiSettingsProvider);
      expect(state.visualPreferences, system);
      expect(state.visualPreferences.hashCode, system.hashCode);
      expect(state.visualPreferences.customHex, '#473BB8');
      await restarted
          .read(uiSettingsProvider.notifier)
          .saveVisualPreferences(defaults, reset: true);
      expect(restarted.read(uiSettingsProvider).visualPreferences, defaults);
      expect(restarted.read(uiSettingsProvider).lastView, 'history');
      expect(prefs.committed['tsundoku_theme'], '"obsidian"');
      expect(prefs.committed['tsundoku_last_view'], '"history"');
      expect(api.patches, isEmpty);
    },
  );

  test('v1 fallback is per field and retains forward-compatible IDs', () async {
    final prefs = _Preferences();
    prefs.cache[key] = jsonEncode({
      'version': 1,
      'accentSource': 'custom',
      'customAccent': '#ffgg00',
      'palette': 'unknown',
      'brightness': 'light',
      'surface': 1,
      'density': 'standard',
      'extra': {'variant': 5},
    });
    final container = start(prefs, _Api());
    final state = container.read(uiSettingsProvider);
    final expected = defaults.copyWith(
      brightness: ThemeMode.light,
      density: InterfaceDensity.standard,
    );
    expect(state.visualPreferences, expected);
    expect(state.visualReplacementRequired, isFalse);
    expect(prefs.calls, isEmpty);
    final ctrl = container.read(uiSettingsProvider.notifier);
    await ctrl.saveVisualPreferences(expected.copyWith(artwork: true));
    final saved = jsonDecode(prefs.committed[key]!);
    expect(saved['palette'], 'unknown');
    expect(saved['extra'], {'variant': 5});
    expect(saved['accentSource'], 'palette');
    await ctrl.saveVisualPreferences(defaults, reset: true);
    expect(jsonDecode(prefs.committed[key]!)['palette'], 'graphite');
  });

  test(
    'only explicit confirmation replaces unsupported device records',
    () async {
      for (final raw in ['{"version":2}', '{', '[]', '{}', 7]) {
        SharedPreferences.setMockInitialValues({key: raw});
        final prefs = await SharedPreferences.getInstance();
        final container = start(prefs, _Api());
        final ctrl = container.read(uiSettingsProvider.notifier);
        expect(
          container.read(uiSettingsProvider).visualReplacementRequired,
          isTrue,
        );
        expect(container.read(uiSettingsProvider).visualPreferences, defaults);
        await expectLater(ctrl.saveVisualPreferences(custom), throwsStateError);
        expect(prefs.get(key), raw);
        await ctrl.saveVisualPreferences(custom, replaceUnsupported: true);
        expect(
          container.read(uiSettingsProvider).visualReplacementRequired,
          isFalse,
        );
        expect(container.read(uiSettingsProvider).visualPreferences, custom);
      }
    },
  );

  test('only opaque RGB hex is valid for an explicit custom choice', () async {
    for (final raw in [
      null,
      3,
      'fff',
      '#fff',
      '#aabbccdd',
      ' 000000',
      '#0022XX',
    ]) {
      expect(VisualPreferences.parseHex(raw), isNull);
    }
    expect(VisualPreferences.parseHex('#473bb8'), custom.customAccent);
    expect(VisualPreferences.parseHex('#000000'), const Color(0xFF000000));
    final prefs = _Preferences();
    final ctrl = start(prefs, _Api()).read(uiSettingsProvider.notifier);
    final invalid = custom.copyWith(customAccent: const Color(0x77000000));
    await expectLater(ctrl.saveVisualPreferences(invalid), throwsStateError);
    expect(prefs.calls, isEmpty);
  });

  test(
    'rejected Apply leaves later writes and the pending drain intact',
    () async {
      final barrier = Completer<bool>();
      final prefs = _Preferences()..barrier = barrier;
      final api = _Api();
      final container = start(prefs, api);
      final ctrl = container.read(uiSettingsProvider.notifier);
      final earlier = expectLater(
        ctrl.saveVisualPreferences(custom),
        throwsStateError,
      );
      await prefs.first.future;
      final later = ctrl.saveVisualPreferences(
        defaults.copyWith(artwork: true),
      );
      final filter = ctrl.setStatusFilter('2');
      var exited = false;
      final exit = ctrl.flushPendingWrites().then((_) => exited = true);
      await Future<void>.value();
      expect(exited, isFalse);
      expect(prefs.calls, hasLength(1));
      expect(container.read(uiSettingsProvider).visualPreferences, defaults);
      barrier.complete(false);
      await Future.wait([earlier, later, filter, exit]);
      expect(exited, isTrue);
      expect(prefs.calls, hasLength(3));
      expect(
        container.read(uiSettingsProvider).visualPreferences,
        defaults.copyWith(artwork: true),
      );
      expect(prefs.committed['tsundoku_status_filter'], '"2"');
      expect(api.patches, isEmpty);
    },
  );

  test(
    'failed reload cannot promote optimistic appearance across profiles',
    () async {
      final prefs = _Preferences();
      final container = start(prefs, _Api());
      final ctrl = container.read(uiSettingsProvider.notifier);
      await ctrl.saveVisualPreferences(custom);
      prefs.rejectReload = true;
      prefs.barrier = Completer<bool>()..complete(false);
      await expectLater(ctrl.saveVisualPreferences(defaults), throwsStateError);
      expect(prefs.cache[key], isNot(prefs.committed[key]));
      ctrl.resetUnified();
      activate(container, 'other');
      await ctrl.loadPersisted(localServer: false);
      expect(container.read(uiSettingsProvider).visualPreferences, custom);
    },
  );

  test('delayed server snapshots cannot affect device appearance or copy it to a mirror', () async {
    final prefs = _Preferences();
    final api = _Api();
    final mirror = _Mirror();
    final container = start(prefs, api, mirror);
    activate(container, 'a');
    final ctrl = container.read(uiSettingsProvider.notifier);
    final delayed = Completer<Map<String, dynamic>>();
    api.response = delayed;
    final stale = ctrl.loadUnified();
    ctrl.resetUnified();
    activate(container, 'b');
    api.response = null;
    api.snapshot = {
      'appearance': {'theme': 'obsidian'},
    };
    await ctrl.loadPersisted(localServer: false);
    final before = mirror.writes.length;
    await ctrl.saveVisualPreferences(custom);
    await ctrl.flushPendingWrites();
    expect(mirror.writes, hasLength(before));
    delayed.complete({
      'appearance': {'theme': 'obsidian'},
    });
    await stale;
    expect(container.read(uiSettingsProvider).visualPreferences, custom);
    ctrl.resetUnified();
    expect(container.read(uiSettingsProvider).visualPreferences, custom);
    activate(container, 'a');
    await ctrl.loadPersisted(localServer: false);
    expect(container.read(uiSettingsProvider).visualPreferences, custom);
    expect(api.patches, isEmpty);
    expect(mirror.writes, isNotEmpty);
    for (final content in mirror.writes) {
      expect(content, isNot(contains('catppuccin')));
      expect(content, isNot(contains('#473BB8')));
    }
  });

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
