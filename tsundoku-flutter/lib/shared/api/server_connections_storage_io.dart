/// Stores connections.json next to the executable and reads
/// server-instance.json for discovery.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;

import '../utils/settings_publication_io.dart';

bool get _isDesktop =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

bool get _isFlutterTester {
  final exe = Platform.resolvedExecutable.toLowerCase();
  return exe.contains('flutter_tester');
}

String? _defaultConnectionsFilePath() {
  if (!_isDesktop || _isFlutterTester) return null;
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  return '$exeDir${Platform.pathSeparator}connections.json';
}

Future<String?> readConnectionsJsonFile({String? customPath}) async {
  final path = customPath ?? _defaultConnectionsFilePath();
  if (path == null) return null;
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    return await file.readAsString();
  } catch (_) {
    return null;
  }
}

Future<bool> writeConnectionsJsonFile(
  String content, {
  String? customPath,
}) async {
  final path = customPath ?? _defaultConnectionsFilePath();
  if (path == null) return false;
  try {
    if (jsonDecode(content) is! Map<String, dynamic>) return false;
    await publishSettingsFile(File(path), content);
    return true;
  } on FormatException {
    return false;
  } on FileSystemException {
    // An existing desktop file wins on every load. Writing just preferences
    // would mask a failed update and resurrect stale metadata on restart.
    if (await FileSystemEntity.type(path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      rethrow;
    }
    return false;
  }
}

Future<List<String>> readDiscoveredServerInstanceUrls() async {
  if (!_isDesktop || _isFlutterTester) return const <String>[];

  final sep = Platform.pathSeparator;
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final parentDir = Directory(exeDir).parent.path;

  final candidates = <String>['$exeDir${sep}server-instance.json'];

  if (kDebugMode) {
    // Dev Sandbox: only inspect project data-dev/ and dev-runner paths, never global %LOCALAPPDATA%.
    candidates.addAll(<String>[
      '$exeDir${sep}data-dev${sep}server-instance.json',
      '$parentDir${sep}data-dev${sep}server-instance.json',
    ]);
    for (final startDir in <Directory>[Directory.current, Directory(exeDir)]) {
      Directory? dir = startDir;
      for (var i = 0; i < 8 && dir != null; i++) {
        final sln = File('${dir.path}${sep}MediaTracker.slnx');
        final devInstance = File(
          '${dir.path}${sep}data-dev${sep}server-instance.json',
        );
        if (sln.existsSync() || devInstance.existsSync()) {
          candidates.add(devInstance.path);
          break;
        }
        final next = dir.parent;
        if (next.path == dir.path) break;
        dir = next;
      }
    }
  } else {
    candidates.addAll(<String>[
      '$exeDir${sep}data${sep}server-instance.json',
      '$parentDir${sep}data${sep}server-instance.json',
    ]);

    if (Platform.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'];
      if (localAppData != null && localAppData.isNotEmpty) {
        candidates.add('$localAppData${sep}Tsundoku${sep}server-instance.json');
      }
    } else {
      final xdgData = Platform.environment['XDG_DATA_HOME'];
      final home = Platform.environment['HOME'];
      final baseData = (xdgData != null && xdgData.isNotEmpty)
          ? xdgData
          : (home != null && home.isNotEmpty ? '$home/.local/share' : null);
      if (baseData != null) {
        candidates.add('$baseData/Tsundoku/server-instance.json');
      }
    }
  }

  final found = <String>[];
  for (final path in candidates) {
    try {
      final file = File(path);
      if (!await file.exists()) continue;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        final rawUrl = decoded['url'];
        if (rawUrl is String && rawUrl.trim().isNotEmpty) {
          final normalized = rawUrl.trim().replaceAll(RegExp(r'/+$'), '');
          if (!found.contains(normalized)) {
            found.add(normalized);
          }
        }
      }
    } catch (_) {
      // Ignore malformed/stale discovery file
    }
  }
  return found;
}
