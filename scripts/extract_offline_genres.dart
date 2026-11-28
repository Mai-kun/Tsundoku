// scripts/extract_offline_genres.dart
//
// Extracts the unique genre/tag vocabulary from an offline SQLite database
// (data/offline/anime_offline.db) and checks it against the server's genre
// dictionary (MediaTracker.Server/Resources/genres-dictionary.json).
//
// Usage:
//   dart run scripts/extract_offline_genres.dart [dbPath] [dictionaryPath]
//
// Defaults: data/offline/anime_offline.db and the bundled dictionary.
// Prints the recognized genres with their Russian names and the top
// unrecognized tags so the dictionary can be extended by hand.
//
// The offline DB is opened strictly read-only via scripts/sqlite_ffi.dart
// (native e_sqlite3.dll shipped with the .NET backend).

import 'dart:convert';
import 'dart:io';
import 'sqlite_ffi.dart';

/** Same normalization as GenreNormalizer.BuildLookupKey on the server. */
String lookupKey(String value) =>
    value.replaceAll(RegExp(r'[\s\-\t\r\n]+'), ' ').trim().toLowerCase();

Future<void> main(List<String> args) async {
  final root = File(Platform.script.toFilePath()).parent.parent.path;
  final dbPath =
      args.isNotEmpty ? args[0] : '$root/data/offline/anime_offline.db';
  final dictPath = args.length > 1
      ? args[1]
      : '$root/MediaTracker.Server/Resources/genres-dictionary.json';

  if (!File(dbPath).existsSync()) {
    stderr.writeln('Database not found: $dbPath');
    exit(1);
  }
  if (!File(dictPath).existsSync()) {
    stderr.writeln('Dictionary not found: $dictPath');
    exit(1);
  }

  final dictionary =
      jsonDecode(File(dictPath).readAsStringSync(encoding: utf8)) as Map<String, dynamic>;
  final aliasToCanonical = <String, String>{};
  dictionary.forEach((key, rawEntry) {
    final entry = rawEntry as Map<String, dynamic>;
    final aliases = <String>[
      entry['en'] as String? ?? key,
      key,
      ...((entry['aliases'] as List<dynamic>?)?.cast<String>() ?? const <String>[]),
    ];
    for (final alias in aliases) {
      aliasToCanonical[lookupKey(alias)] = key;
    }
  });

  final db = SqliteDb.open(dbPath, readOnly: true);
  final rows = db
      .query("SELECT Genres FROM OfflineMedia WHERE Genres IS NOT NULL AND Genres != ''");
  db.close();

  final frequency = <String, int>{};
  for (final row in rows) {
    final genres = row['Genres'] as String? ?? '';
    for (final raw in genres.split(',')) {
      final tag = raw.trim();
      if (tag.isNotEmpty) {
        frequency[tag] = (frequency[tag] ?? 0) + 1;
      }
    }
  }

  final recognized = <String, Map<String, Object?>>{};
  final unrecognized = <MapEntry<String, int>>[];
  frequency.forEach((tag, count) {
    final key = lookupKey(tag);
    final canonical = aliasToCanonical[key];
    final canonicalEntry =
        canonical != null ? dictionary[canonical] as Map<String, dynamic>? : null;
    if (canonical != null && canonicalEntry != null && canonicalEntry['isGenre'] != false) {
      final entry = recognized.putIfAbsent(
        canonical,
        () => {
          'count': 0,
          'ru': canonicalEntry['ru'],
          'tags': <String>[],
        },
      );
      entry['count'] = (entry['count'] as int) + count;
      if (key != canonical) (entry['tags'] as List<String>).add(tag);
      recognized[canonical] = entry;
    } else {
      unrecognized.add(MapEntry(tag, count));
    }
  });

  stdout.writeln('Rows scanned: ${rows.length}, unique tags: ${frequency.length}\n');
  stdout.writeln('== Recognized genres (${recognized.length}) ==');
  final recognizedSorted = recognized.entries.toList()
    ..sort((a, b) => (b.value['count'] as int).compareTo(a.value['count'] as int));
  for (final entry in recognizedSorted) {
    final tags = entry.value['tags'] as List<String>;
    final extra = tags.isNotEmpty ? ' (aliases: ${tags.take(4).join(', ')})' : '';
    stdout.writeln('  ${entry.key} -> ${entry.value['ru']} [${entry.value['count']}]$extra');
  }

  unrecognized.sort((a, b) => b.value.compareTo(a.value));
  stdout.writeln('\n== Top unrecognized tags (${unrecognized.length}) ==');
  for (final e in unrecognized.take(60)) {
    stdout.writeln('  ${e.key} [${e.value}]');
  }
  final recognizedTotal = recognized.values
      .fold<int>(0, (sum, e) => sum + (e['count'] as int));
  final occurrencesTotal =
      frequency.values.fold<int>(0, (sum, c) => sum + c);
  stdout.writeln(
    '\nRecognition: $recognizedTotal of $occurrencesTotal tag occurrences.',
  );
}
