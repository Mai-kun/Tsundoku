import 'dart:convert';
import 'dart:io';

import 'sqlite_ffi.dart';

String lookupKey(String value) => value
    .replaceAll(RegExp(r'[ _/\t\r\n-]+'), ' ')
    .trim()
    .toLowerCase()
    .replaceAll('ё', 'е');

Map<String, dynamic> loadDictionary(File file) {
  // Match complete strings first so comment markers inside values survive.
  final tokens = RegExp(r'"(?:\\.|[^"\\])*"|//[^\r\n]*|/\*[\s\S]*?\*/');
  final withoutComments = file.readAsStringSync().replaceAllMapped(
    tokens,
    (match) => match[0]!.startsWith('"') ? match[0]! : ' ',
  );
  final json = withoutComments.replaceAllMapped(
    RegExp(r'"(?:\\.|[^"\\])*"|,(?=\s*[}\]])'),
    (match) => match[0] == ',' ? '' : match[0]!,
  );
  return jsonDecode(json) as Map<String, dynamic>;
}

void main(List<String> args) {
  if (args.contains('--help')) {
    stdout.writeln(
      'Usage: dart run scripts/extract_offline_genres.dart <fixture.db> [dictionary]',
    );
    return;
  }
  if (args.isEmpty || args.length > 2) {
    stderr.writeln(
      'Supply an offline SQLite fixture and an optional dictionary path.',
    );
    exitCode = 2;
    return;
  }
  final root = File(Platform.script.toFilePath()).parent.parent.path;
  final input = File(args.first).absolute;
  final resolved = input.resolveSymbolicLinksSync();
  if ([input.path, resolved].any(
    (path) => path
        .split(RegExp(r'[/\\]'))
        .any((part) => part.toLowerCase() == 'databases'),
  )) {
    throw ArgumentError('Use an isolated offline fixture.');
  }
  final dictionary = loadDictionary(
    File(
      args.length == 2
          ? args[1]
          : '$root/MediaTracker.Server/Resources/genres-dictionary.json',
    ),
  );
  final taxonomy = dictionary['taxonomy'] as Map<String, dynamic>;
  final global = <String, List<String>>{
    for (final slug in taxonomy.keys) lookupKey(slug): [slug],
    for (final entry
        in (dictionary['globalAliases'] as Map<String, dynamic>).entries)
      lookupKey(entry.key): (entry.value as List).cast<String>(),
  };
  final providers = <String, Map<String, List<String>>>{
    for (final provider
        in (dictionary['providers'] as Map<String, dynamic>).entries)
      provider.key.toLowerCase(): {
        for (final entry in (provider.value as Map<String, dynamic>).entries)
          lookupKey(entry.key): (entry.value as List).cast<String>(),
      },
  };
  final ignored = (dictionary['ignored'] as List)
      .cast<String>()
      .map(lookupKey)
      .toSet();
  final db = SqliteDb.open(resolved, readOnly: true);
  final recognized = <String, int>{};
  final unknown = <String, int>{};
  var recognizedTags = 0;
  var suppressedTags = 0;
  try {
    final rows = db.query(
      "SELECT ExternalSource, Genres FROM OfflineMedia WHERE Genres IS NOT NULL AND Genres != ''",
    );
    for (final row in rows) {
      final mapping =
          providers[(row['ExternalSource'] as String?)?.trim().toLowerCase()];
      for (final value in (row['Genres'] as String).split(',')) {
        final key = lookupKey(value);
        if (key.isEmpty) continue;
        final slugs =
            mapping?[key] ??
            (ignored.contains(key) ? const <String>[] : global[key]);
        if (slugs == null) {
          unknown.update(key, (n) => n + 1, ifAbsent: () => 1);
          continue;
        }
        final genres = slugs
            .where((slug) => (taxonomy[slug] as Map?)?['kind'] != 'format')
            .toSet();
        if (genres.isEmpty) {
          suppressedTags++;
          continue;
        }
        recognizedTags++;
        for (final genre in genres) {
          recognized.update(genre, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    stdout.writeln('Rows scanned: ${rows.length}');
  } finally {
    db.close();
  }
  final unknownTags = unknown.values.fold<int>(
    0,
    (total, count) => total + count,
  );
  stdout.writeln(
    'Tag occurrences: $recognizedTags recognized, $suppressedTags ignored or formats, $unknownTags unknown',
  );
  for (final (label, counts) in [
    ('Canonical slugs', recognized),
    ('Unknown tags', unknown),
  ]) {
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    stdout.writeln('$label (${counts.length}):');
    for (final count in sorted.take(60)) {
      stdout.writeln('  ${count.key} [${count.value}]');
    }
  }
}
