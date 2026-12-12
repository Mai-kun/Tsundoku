import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  if (args.length < 2 || args.length > 3) {
    stderr.writeln(
      'Usage: dart run scripts/check_openapi.dart <checked-in schema> '
      '<fresh schema> [package version]',
    );
    exitCode = 2;
    return;
  }

  final checkedIn = _read(args[0]);
  final fresh = _read(args[1]);
  if (args.length == 3) {
    // AppVersion removes build metadata and normalizes stable numeric versions.
    final buildVersion = args[2].split('+').first;
    final version = buildVersion.contains('-')
        ? buildVersion
        : buildVersion.split('.').map(int.parse).join('.');
    if (fresh['info']['version'] != version) {
      stderr.writeln('The packaged OpenAPI version must match $version.');
      exitCode = 1;
      return;
    }
    fresh['info']['version'] = checkedIn['info']['version'];
  }
  if (jsonEncode(_sorted(checkedIn)) != jsonEncode(_sorted(fresh))) {
    stderr.writeln('${args[1]} differs from ${args[0]}. Run task openapi.');
    exitCode = 1;
    return;
  }
  stdout.writeln('OpenAPI schemas match (${args[0]}, ${args[1]}).');
}

Map<String, dynamic> _read(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Object? _sorted(Object? value) => switch (value) {
  Map<String, dynamic>() => {
    for (final key in value.keys.toList()..sort()) key: _sorted(value[key]),
  },
  List<dynamic>() => value.map(_sorted).toList(),
  _ => value,
};
