/// Заглушка хранилища для сред без `dart:io` (Web и прочие).
library;

Future<String?> readConnectionsJsonFile({String? customPath}) async => null;

Future<bool> writeConnectionsJsonFile(String content, {String? customPath}) async =>
    false;

Future<List<String>> readDiscoveredServerInstanceUrls() async =>
    const <String>[];
