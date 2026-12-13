import 'dart:io';

final _root = File(Platform.script.toFilePath()).parent.parent.path;

/// Standalone commands keep their repository-level defaults. Audit invocations
/// supply their private output root independently of positional input paths.
({List<String> args, String reportsDir}) auditArguments(
  List<String> arguments,
) {
  const option = '--reports-dir=';
  final args = <String>[];
  String? directory;
  for (final argument in arguments) {
    if (!argument.startsWith(option)) {
      args.add(argument);
      continue;
    }
    if (directory != null || argument.length == option.length) {
      throw ArgumentError('Expected one nonempty --reports-dir=<directory>');
    }
    directory = argument.substring(option.length);
  }
  return (args: args, reportsDir: directory ?? '$_root/reports');
}

/// A caller-supplied artifact is authoritative. Never fall back to another
/// run's successful build when the requested server is unavailable.
String releaseServer(String? server, {bool jitOnly = false}) {
  final candidates = [
    if (server != null)
      File(server).absolute.path
    else ...[
      if (!jitOnly)
        '$_root/dist/Tsundoku-Portable/Tsundoku${Platform.isWindows ? '.exe' : ''}',
      if (Platform.isWindows)
        '$_root/MediaTracker.Server/bin/Release/net10.0/win-x64/Tsundoku.dll',
      '$_root/MediaTracker.Server/bin/Release/net10.0/Tsundoku.dll',
    ],
  ];
  for (final path in candidates) {
    if (path.toLowerCase().split(RegExp(r'[/\\]')).contains('databases')) {
      throw ArgumentError('Use an isolated Release artifact');
    }
    if (File(path).existsSync()) return path;
  }
  throw StateError('Release server not found: ${candidates.join(" or ")}');
}
