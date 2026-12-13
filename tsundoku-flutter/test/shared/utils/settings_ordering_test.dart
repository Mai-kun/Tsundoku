import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/shared/utils/settings_jsonc_file.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

typedef _Snapshot = Map<String, dynamic>;

class _Api extends TsundokuApi {
  _Api() : super(Dio(BaseOptions(baseUrl: 'https://one.test')));
  Future<_Snapshot?> Function() get = () async => {
    'appearance': {'quotesNotesRatio': 0.4},
  };
  Future<_Snapshot?> Function(_Snapshot patch) save = (patch) async => patch;
  Future<_Snapshot?> Function(String raw) apply = (raw) async =>
      parseJsonc(raw) as _Snapshot;
  Future<ReadingSettings> Function(ReadingSettings speed) speed = (
    value,
  ) async => value;
  final patches = <_Snapshot>[];

  @override
  Future<_Snapshot?> getUnifiedSettings() => get();

  @override
  Future<_Snapshot?> patchUnifiedSettings(_Snapshot patch) {
    patches.add(patch);
    return save(patch);
  }

  @override
  Future<_Snapshot?> importUnifiedSettings(String raw) => apply(raw);

  @override
  Future<ReadingSettings> getReadingSettings() async =>
      const ReadingSettings(bookPageMinutes: 1, mangaChapterMinutes: 2);

  @override
  Future<ReadingSettings> saveReadingSettings(ReadingSettings settings) =>
      speed(settings);
}

class _Mirror implements SettingsJsoncFileStore {
  @override
  String get path => 'test-only';
  String? content;
  bool canWrite = true;
  @override
  Future<String?> read() async => content;
  @override
  Future<bool> write(String value) async {
    if (!canWrite) return false;
    content = value;
    return true;
  }

  _Snapshot get saved => parseJsonc(content!) as _Snapshot;
}

void main() {
  late _Api api;
  late _Mirror mirror;
  late ProviderContainer container;
  late UiSettingsController ctrl;
  UiSettingsState current() => container.read(uiSettingsProvider);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = _Api();
    mirror = _Mirror();
    container = ProviderContainer.test(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        uiSettingsProvider.overrideWith(
          () => UiSettingsController(null, mirror, const Duration(days: 1)),
        ),
      ],
    );
    ctrl = container.read(uiSettingsProvider.notifier);
  });

  test(
    'rapid edits survive navigation and only confirmed changes reach disk',
    () async {
      await ctrl.loadUnified();
      final pending = Completer<_Snapshot?>();
      final started = Completer<void>();
      api.save = (patch) {
        started.complete();
        return pending.future;
      };
      final page = container.listen(uiSettingsProvider, (_, _) {});
      ctrl.setQuotesNotesRatio(0.6);
      final first = ctrl.flushUnifiedSync();
      await started.future;
      ctrl.setQuotesNotesRatio(0.7);
      ctrl.setQuotesNotesRatio(0.8);
      ctrl.setAutoExternalSearch(false);
      page.close();
      pending.complete(api.patches.single);
      await first;
      expect(current().quotesNotesRatio, 0.8);
      expect(mirror.saved['appearance']['quotesNotesRatio'], 0.6);
      expect(mirror.saved.containsKey('sourcesAndSearch'), isFalse);
      api.save = (patch) async => patch;
      await ctrl.flushUnifiedSync();
      expect(api.patches.last, {
        'appearance': {'quotesNotesRatio': 0.8},
        'sourcesAndSearch': {'autoExternalSearch': false},
      });
    },
  );

  test(
    'rejected patches roll back, report and retry without poisoning the queue',
    () async {
      await ctrl.loadUnified();
      final before = mirror.content;
      api.save = (_) async => null;
      ctrl.setQuotesNotesRatio(0.7);
      await ctrl.flushUnifiedSync();
      expect(current().quotesNotesRatio, 0.4);
      expect(mirror.content, before);
      expect(container.read(toastStoreProvider).single.type, ToastType.error);
      api.save = (_) async => throw StateError('injected');
      await ctrl.flushUnifiedSync();
      expect(current().quotesNotesRatio, 0.4);
      api.save = (patch) async => patch;
      await ctrl.flushUnifiedSync();
      expect(api.patches, hasLength(3));
      expect(current().quotesNotesRatio, 0.7);
    },
  );

  test(
    'failed mirror can be retried without resubmitting to the server',
    () async {
      await ctrl.loadUnified();
      final before = mirror.content;
      mirror.canWrite = false;
      ctrl.setQuotesNotesRatio(0.9);
      await ctrl.flushUnifiedSync();
      expect(current().quotesNotesRatio, 0.9);
      expect(mirror.content, before);
      expect(container.read(toastStoreProvider).single.type, ToastType.error);
      mirror.canWrite = true;
      await ctrl.flushUnifiedSync();
      expect(api.patches, hasLength(1));
      expect(mirror.saved['appearance']['quotesNotesRatio'], 0.9);
    },
  );

  test(
    'import waits for earlier changes and cannot consume later edits',
    () async {
      await ctrl.loadUnified();
      final pending = Completer<_Snapshot?>();
      final started = Completer<void>();
      api.save = (patch) {
        started.complete();
        return pending.future;
      };
      var imported = false;
      api.apply = (raw) async {
        imported = true;
        return {
          'appearance': {'quotesNotesRatio': 0.6},
        };
      };
      ctrl.setQuotesNotesRatio(0.5);
      final importing = ctrl.applyImportedJsonc('{}');
      await started.future;
      expect(imported, isFalse);
      ctrl.setQuotesNotesRatio(0.7);
      api.save = (patch) async => patch;
      final sync = ctrl.flushUnifiedSync();
      pending.complete(api.patches.single);
      expect(await importing, isNull);
      await sync;
      expect(imported, isTrue);
      expect(current().quotesNotesRatio, 0.7);
      expect(mirror.saved['appearance']['quotesNotesRatio'], 0.7);
    },
  );

  test('failed import never replaces a committed snapshot', () async {
    await ctrl.loadUnified();
    final before = mirror.content;
    api.apply = (_) async => null;
    final error = await ctrl.applyImportedJsonc(
      '{"appearance":{"quotesNotesRatio":0.3}}',
    );
    expect(error, isNotNull);
    expect(current().quotesNotesRatio, 0.4);
    expect(mirror.content, before);
  });

  test(
    'priority response cannot install a snapshot into another session',
    () async {
      await ctrl.loadUnified();
      final pending = Completer<_Snapshot?>();
      api.save = (patch) => pending.future;
      final save = ctrl.saveSourcePriority('anime', ['offline', 'anilist']);
      ctrl.resetUnified();
      api.dio.options.baseUrl = 'https://two.test';
      await ctrl.loadUnified();
      pending.complete(api.patches.single);
      expect(await save, isNull);
      expect(mirror.saved['_serverUrl'], 'https://two.test');
      expect(ctrl.unifiedSnapshot(), isNot(contains('sourcesAndSearch')));
    },
  );

  test('a new session can complete before the old response arrives', () async {
    await ctrl.loadUnified();
    final pending = Completer<_Snapshot?>();
    final started = Completer<void>();
    api.save = (patch) {
      started.complete();
      return pending.future;
    };
    ctrl.setQuotesNotesRatio(0.6);
    final old = ctrl.flushUnifiedSync();
    await started.future;
    ctrl.resetUnified();
    api.dio.options.baseUrl = 'https://two.test';
    await ctrl.loadUnified();
    ctrl.setQuotesNotesRatio(0.9);
    api.save = (patch) async => patch;
    await ctrl.flushUnifiedSync();
    pending.complete(api.patches.first);
    await old;
    expect(current().quotesNotesRatio, 0.9);
    expect(mirror.saved['_serverUrl'], 'https://two.test');
    expect(mirror.saved['appearance']['quotesNotesRatio'], 0.9);
  });

  test(
    'late initial GET cannot replace a confirmed write and loads coalesce',
    () async {
      final pending = Completer<_Snapshot?>();
      final started = Completer<void>();
      api.get = () {
        started.complete();
        return pending.future;
      };
      final initial = ctrl.loadPersisted();
      final repeated = ctrl.loadPersisted();
      await started.future;
      ctrl.setQuotesNotesRatio(0.9);
      await ctrl.flushUnifiedSync();
      pending.complete({
        'appearance': {'quotesNotesRatio': 0.3},
      });
      await Future.wait([initial, repeated]);
      expect(current().quotesNotesRatio, 0.9);
      expect(mirror.saved['appearance']['quotesNotesRatio'], 0.9);
    },
  );

  test(
    'reading PUT is the only speed writer and shares the PATCH queue',
    () async {
      await ctrl.loadUnified();
      final pending = Completer<ReadingSettings>();
      final started = Completer<void>();
      api.speed = (speed) {
        started.complete();
        return pending.future;
      };
      final saving = ctrl.setReadingSpeed(3, 7);
      await started.future;
      ctrl.setQuotesNotesRatio(0.8);
      final sync = ctrl.flushUnifiedSync();
      expect(api.patches, isEmpty);
      api.save = (patch) async => {...ctrl.unifiedSnapshot(), ...patch};
      pending.complete(
        const ReadingSettings(bookPageMinutes: 3, mangaChapterMinutes: 7),
      );
      await saving;
      await sync;
      await ctrl.flushUnifiedSync();
      expect(api.patches.single.keys, ['appearance']);
      expect(mirror.saved['readingAndPace']['bookMinutesPerPage'], 3);
    },
  );
}
