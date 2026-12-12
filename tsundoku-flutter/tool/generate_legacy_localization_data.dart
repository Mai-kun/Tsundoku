import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  if (args.isNotEmpty && (args.length != 1 || args.single != '--check')) {
    stderr.writeln(
      'Usage: dart tool/generate_legacy_localization_data.dart [--check]',
    );
    exitCode = 2;
    return;
  }

  final package = File.fromUri(Platform.script).parent.parent;
  final input = Directory('${package.path}/lib/i18n/legacy');
  final output = Directory('${package.path}/lib/shared/i18n/generated');
  final identifier = RegExp(r'^[a-z][A-Za-z0-9]*$');
  final files = input.listSync().whereType<File>().where(
    (file) => file.path.endsWith('.json'),
  );
  final staged = Directory.systemTemp.createTempSync('tsundoku-legacy-i18n-');
  try {
    for (final file in files) {
      final name = file.uri.pathSegments.last.replaceFirst('.json', '');
      final data = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      final content = StringBuffer()
        ..writeln('// GENERATED CODE. Edit lib/i18n/legacy/$name.json and run')
        ..writeln('// dart tool/generate_legacy_localization_data.dart.')
        ..writeln();
      for (final entry in data.entries) {
        if (!identifier.hasMatch(entry.key)) {
          throw FormatException(
            'Invalid Dart identifier in $name.json: ${entry.key}',
          );
        }
        content.writeln(
          'const ${entry.key} = ${_dartLiteral(entry.value, 0)};',
        );
      }
      File('${staged.path}/legacy_$name.g.dart')
          .writeAsStringSync(content.toString());
    }

    // Use the same Dart formatter as the engineering gate before comparing bytes.
    final formatter = Process.runSync(Platform.resolvedExecutable, [
      'format',
      staged.path,
    ], workingDirectory: package.path);
    if (formatter.exitCode != 0) {
      stdout.write(formatter.stdout);
      stderr.write(formatter.stderr);
      exitCode = formatter.exitCode;
      return;
    }

    final expectedNames = <String>{};
    for (final file in staged.listSync().whereType<File>()) {
      final name = file.uri.pathSegments.last;
      expectedNames.add(name);
      final generated = File('${output.path}/$name');
      final text = file.readAsStringSync().replaceAll('\r\n', '\n');
      if (!generated.existsSync() ||
          generated.readAsStringSync().replaceAll('\r\n', '\n') != text) {
        if (args.isEmpty) {
          output.createSync(recursive: true);
          generated.writeAsStringSync(text);
        } else {
          stderr.writeln('Outdated generated data: ${generated.path}');
          exitCode = 1;
        }
      }
    }
    if (output.existsSync()) {
      for (final file in output.listSync().whereType<File>()) {
        final name = file.uri.pathSegments.last;
        if (name.startsWith('legacy_') &&
            name.endsWith('.g.dart') &&
            !expectedNames.contains(name)) {
          if (args.isEmpty) {
            file.deleteSync();
          } else {
            stderr.writeln('Obsolete generated data: ${file.path}');
            exitCode = 1;
          }
        }
      }
    }
  } finally {
    staged.deleteSync(recursive: true);
  }
}

String _dartLiteral(Object? value, int depth) {
  final indent = '  ' * depth;
  final inner = '  ' * (depth + 1);
  return switch (value) {
    String() => jsonEncode(value).replaceAll(r'$', r'\$'),
    List<Object?>() =>
      '[\n${value.map((item) => '$inner${_dartLiteral(item, depth + 1)},\n').join()}$indent]',
    Map<String, Object?>() =>
      '{\n${value.entries.map((entry) => '$inner${_dartLiteral(entry.key, depth + 1)}: ${_dartLiteral(entry.value, depth + 1)},\n').join()}$indent}',
    _ => throw FormatException('Expected a string, list, or map, got $value'),
  };
}
