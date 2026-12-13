import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/api/server_connections_storage_io.dart';
import 'package:tsundoku_flutter/shared/utils/settings_jsonc_file_io.dart';

void main() {
  late Directory directory;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    directory = await Directory.systemTemp.createTemp('tsundoku-publish-');
  });
  tearDown(() => directory.delete(recursive: true));

  test('validate snapshots before replacing either desktop file', () async {
    final path = '${directory.path}/settings.jsonc';
    final store = IoSettingsJsoncFileStore(customPath: path);
    const previous = '{"window": {}, // old\n}';
    expect(await store.write(previous), isTrue);
    expect(await store.write('{"window":'), isFalse);
    expect(await store.read(), previous);
    expect(await store.write('{"window": {"x": 12}}'), isTrue);
    expect(await store.read(), '{"window": {"x": 12}}');
    final connections = '${directory.path}/connections.json';
    const metadata = '{"profiles":[]}';
    expect(
      await writeConnectionsJsonFile(metadata, customPath: connections),
      isTrue,
    );
    expect(
      await writeConnectionsJsonFile('[]', customPath: connections),
      isFalse,
    );
    expect(await File(connections).readAsString(), metadata);
    expect(await directory.list().length, 2);
  });

  test('a server data directory never becomes the UI mirror', () async {
    await File('${directory.path}/.data.lock').create();
    final file = await File('${directory.path}/settings.jsonc')
        .writeAsString('{"network": {}}');
    final store = IoSettingsJsoncFileStore(customPath: file.path);
    expect(await store.read(), isNull);
    expect(await store.write('{}'), isFalse);
    expect(await file.readAsString(), '{"network": {}}');
  });

  test('failed publication cleans only its own staging files', () async {
    final blocked = await Directory('${directory.path}/settings.jsonc')
        .create();
    final store = IoSettingsJsoncFileStore(customPath: blocked.path);
    expect(await store.write('{}'), isFalse);
    expect(await blocked.exists(), isTrue);
    expect(await directory.list().length, 1);
  });

  test(
    'failed metadata save leaves the prior credential and fallback intact',
    () async {
      final file = File('${directory.path}/connections.json');
      final storage = DefaultServerConnectionsStorage(
        customFilePath: file.path,
      );
      const initial = ServerConnectionsData(
        activeProfileId: 'nas',
        profiles: [
          ServerProfile(
            id: 'nas',
            name: 'NAS',
            url: 'https://nas.test',
            apiToken: 'before',
          ),
        ],
      );
      await storage.save(initial);
      final prefs = await SharedPreferences.getInstance();
      final prior = prefs.getString(kConnectionsPrefsKey);
      await file.delete();
      await Directory(file.path).create();
      await expectLater(
        storage.save(const ServerConnectionsData()),
        throwsA(isA<FileSystemException>()),
      );
      expect(prefs.getString(kConnectionsPrefsKey), prior);
      expect(jsonDecode(prior!)['activeProfileId'], 'nas');
      expect((await storage.load())!.profiles.single.apiToken, 'before');
    },
  );
}
