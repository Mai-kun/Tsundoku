import 'dart:io';

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    stderr.writeln(
      'Usage: dart run scripts/export_openapi.dart <JIT DLL> <output>',
    );
    exitCode = 2;
    return;
  }

  // The host uses a fixed directory under its temp root. Give each invocation
  // an independent root, including concurrent exports from other worktrees.
  const tempKeys = {'TEMP', 'TMP', 'TMPDIR'};
  final scratch = Directory.systemTemp.createTempSync('tsundoku-openapi-');
  try {
    final process = await Process.start(
      'dotnet',
      [args[0], '--export-openapi', args[1]],
      environment: {
        for (final entry in Platform.environment.entries)
          if (!tempKeys.contains(entry.key.toUpperCase()))
            entry.key: entry.value,
        for (final key in tempKeys) key: scratch.path,
      },
      includeParentEnvironment: false,
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await process.exitCode;
  } finally {
    scratch.deleteSync(recursive: true);
  }
}
