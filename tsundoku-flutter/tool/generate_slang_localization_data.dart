import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  if (args.isNotEmpty && (args.length != 1 || args.single != '--check')) {
    stderr.writeln(
      'Usage: dart tool/generate_slang_localization_data.dart [--check]',
    );
    exitCode = 2;
    return;
  }
  final package = File.fromUri(Platform.script).parent.parent;
  final config = File('${package.path}/.dart_tool/package_config.json');
  if (!config.existsSync()) {
    stderr.writeln('Run flutter pub get in ${package.path} first.');
    exitCode = 1;
    return;
  }
  final packages = jsonDecode(config.readAsStringSync())['packages'] as List;
  final slang = packages.singleWhere((entry) => entry['name'] == 'slang');
  final slangRoot = Directory.fromUri(config.uri.resolve(slang['rootUri']));
  final generator = File('${slangRoot.path}/bin/slang.dart');
  const generated = 'lib/shared/i18n/generated';
  final fixture = Directory.systemTemp.createTempSync('tsundoku-slang-');
  try {
    File('${package.path}/slang.yaml').copySync('${fixture.path}/slang.yaml');
    final inputs = Directory('${package.path}/lib/i18n');
    for (final file in inputs.listSync(recursive: true).whereType<File>()) {
      final relative = file.path.substring(inputs.path.length);
      final target = File('${fixture.path}/lib/i18n$relative');
      target.parent.createSync(recursive: true);
      file.copySync(target.path);
    }
    final output = Directory('${fixture.path}/$generated');
    output.createSync(recursive: true);
    final result = await Process.run(Platform.resolvedExecutable, [
      '--packages=${config.path}',
      generator.path,
    ], workingDirectory: fixture.path);
    stdout.write(result.stdout);
    stderr.write(result.stderr);
    if (result.exitCode != 0) {
      exitCode = result.exitCode;
      return;
    }

    final expected = _slangFiles(output);
    if (!expected.containsKey('strings.g.dart')) {
      stderr.writeln('Slang did not produce strings.g.dart.');
      exitCode = 1;
      return;
    }
    final target = Directory('${package.path}/$generated');
    final committed = _slangFiles(target);
    for (final name in {...expected.keys, ...committed.keys}) {
      if (expected[name] == committed[name]) continue;
      if (args.isNotEmpty) {
        stderr.writeln('Outdated generated translations: $generated/$name');
        exitCode = 1;
      } else if (expected[name] case final text?) {
        target.createSync(recursive: true);
        File('${target.path}/$name').writeAsStringSync(text);
      } else {
        File('${target.path}/$name').deleteSync();
      }
    }
  } finally {
    fixture.deleteSync(recursive: true);
  }
}

Map<String, String> _slangFiles(Directory directory) => {
  if (directory.existsSync())
    for (final file in directory.listSync().whereType<File>())
      if (RegExp(r'^strings(?:_.+)?\.g\.dart$')
          .hasMatch(file.uri.pathSegments.last))
        file.uri.pathSegments.last: file.readAsStringSync().replaceAll(
          '\r\n',
          '\n',
        ),
};
