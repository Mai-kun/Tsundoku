import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/entities/media/model/genre_label.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';

/// Architectural anti-slop guard: runs on every `flutter test` invocation to
/// prevent regression of decorative emojis, uppercase kickers, material
/// `labelText` / tautological `hintText`, and media types leaking into genres.
void main() {
  final libDir = Directory('lib');

  List<File> dartFilesInLib() {
    if (!libDir.existsSync()) {
      fail('Directory lib/ not found from ${Directory.current.path}');
    }
    return libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }

  String relativePath(File file) => file.path.replaceAll('\\', '/');

  test('workspace controls share Material styles and semantic colors', () {
    // Narrow to migrated controls. Saved list swatches, provider identities,
    // media art, native surfaces and chart geometry have separate owners.
    final scopes = [
      'lib/shared/ui/',
      'lib/widgets/media-card/',
      'lib/widgets/media-grid/',
      'lib/widgets/layout/header.dart',
      'lib/widgets/layout/sidebar.dart',
      'lib/features/filter-and-sort/',
      'lib/features/settings/tabs/appearance',
    ];
    final errors = <String>[];
    final brand = RegExp(
      r'\b(?:Color\(0x[0-9a-f]{2}(?:473bb8|6b58eb|8b7cf6|4338ca|4f46e5)\)|Colors\.(?:indigo|deepPurple|purple)\b)',
      caseSensitive: false,
    );
    final styledAction = RegExp(
      r'\b(?:Filled|Outlined|Elevated|Text)Button\s*\.\s*styleFrom\s*\(',
    );
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = relativePath(entity);
      if (path.contains('/generated/')) continue;
      final code = entity.readAsStringSync().replaceAll(
        RegExp(r'//[^\n]*'),
        '',
      );
      if (path != 'lib/shared/theme/tsundoku_theme.dart' &&
          RegExp(r'\bThemeData\s*\(').hasMatch(code)) {
        errors.add('$path creates a second application theme');
      }
      if (!scopes.any(path.startsWith)) continue;
      if (brand.hasMatch(code)) errors.add('$path embeds a legacy accent');
      if (styledAction.hasMatch(code)) {
        errors.add('$path overrides a standard action');
      }
    }
    expect(errors, isEmpty);
  });

  List<String> scanForPatterns(
    List<File> files,
    List<(String label, RegExp pattern)> checks,
  ) {
    final violations = <String>[];
    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        for (final (label, pattern) in checks) {
          if (pattern.hasMatch(line)) {
            violations.add(
              '${relativePath(file)}:${i + 1} [$label] -> ${line.trim()}',
            );
          }
        }
      }
    }
    return violations;
  }

  group('Anti-slop architecture guard', () {
    late List<File> libFiles;

    setUpAll(() {
      libFiles = dartFilesInLib();
      expect(libFiles, isNotEmpty);
    });

    test('forbids decorative emojis in lib/ UI code and translations', () {
      const forbiddenEmojis = <String>[
        '🖥️',
        '🌐',
        '🏆',
        '🎬',
        '⚡',
        '💎',
        '📚',
        '🚀',
        '✨',
        '🎉',
        '💔',
      ];
      final checks = [
        for (final emoji in forbiddenEmojis)
          (
            'decorative emoji "$emoji" (use LucideIcons instead)',
            RegExp(RegExp.escape(emoji)),
          ),
      ];
      final violations = scanForPatterns(libFiles, checks);
      expect(
        violations,
        isEmpty,
        reason:
            'Decorative emojis are forbidden in lib/ (use vector LucideIcons):\n${violations.join('\n')}',
      );
    });

    test('forbids uppercase kickers, alarm banners, and double-plus buttons', () {
      final globalViolations = scanForPatterns(libFiles, [
        ('alarm banner "ОПАСНАЯ ЗОНА"', RegExp(r'ОПАСНАЯ ЗОНА')),
        ('alarm banner "DANGER ZONE"', RegExp(r'DANGER ZONE')),
        ('double plus "+ + " in button text', RegExp(r'\+ \+ ')),
      ]);

      final searchModalFile = libFiles
          .where((f) => relativePath(f).endsWith('/search_modal.dart'))
          .toList();
      expect(
        searchModalFile,
        isNotEmpty,
        reason: 'search_modal.dart must exist',
      );
      final searchViolations = scanForPatterns(searchModalFile, [
        (
          'eyebrow kicker "Внешние базы" in search_modal.dart',
          RegExp(r'Внешние базы|searchModal\.eyebrow'),
        ),
      ]);

      final libraryKickerFiles = libFiles.where((f) {
        final p = relativePath(f);
        return p.endsWith('/history_view.dart') ||
            p.endsWith('/lists_view.dart');
      }).toList();
      expect(
        libraryKickerFiles.length,
        2,
        reason: 'history_view.dart and lists_view.dart must exist',
      );
      final kickerViolations = scanForPatterns(libraryKickerFiles, [
        ('eyebrow kicker "МЕДИАТЕКА"', RegExp(r'МЕДИАТЕКА')),
      ]);

      final all = [
        ...globalViolations,
        ...searchViolations,
        ...kickerViolations,
      ];
      expect(
        all,
        isEmpty,
        reason:
            'Forbidden kickers/alarm banners/double-plus found:\n${all.join('\n')}',
      );
    });

    test('forbids raw Material labelText and tautological hintText in lib/', () {
      final violations = scanForPatterns(libFiles, [
        ('raw Material "labelText:"', RegExp(r'\blabelText\s*:')),
        (
          'tautological "hintText: \'Название\'"',
          RegExp(r'''hintText\s*:\s*['"]Название['"]'''),
        ),
        (
          'tautological "hintText: \'Описание\'"',
          RegExp(r'''hintText\s*:\s*['"]Описание['"]'''),
        ),
      ]);
      expect(
        violations,
        isEmpty,
        reason:
            'Raw labelText or tautological hintText is forbidden in lib/:\n${violations.join('\n')}',
      );
    });

    test('uses ordinary text outside input fields', () {
      final violations = scanForPatterns(libFiles, [
        (
          'selectable non-input UI text',
          RegExp(
            r'\b(?:SelectionArea|SelectableRegion|SelectableText)(?:\.rich)?\s*\(',
          ),
        ),
      ]);
      expect(violations, isEmpty, reason: violations.join('\n'));
    });

    test('strips media type names from genres and translates Board & Card to Russian', () {
      final t = translationsFor(Locale.ru);
      const mediaTypes = <String>[
        'Аниме',
        'Книга',
        'Манга',
        'Сериал',
        'Фильм',
        'Игра',
      ];
      for (final mediaType in mediaTypes) {
        expect(
          isMediaTypeGenre(mediaType),
          isTrue,
          reason: 'isMediaTypeGenre("$mediaType") must return true',
        );
      }

      final cleaned = formatGenresList(
        [...mediaTypes, 'Action', 'Board & Card', 'Action'],
        t,
        Locale.ru,
      );
      for (final mediaType in mediaTypes) {
        expect(cleaned, isNot(contains(mediaType)));
      }
      expect(cleaned, contains('Настольные и карточные'));
      expect(
        genreLabel('Board & Card', t, Locale.ru),
        equals('Настольные и карточные'),
      );
      // Deduplicates identical localized genres
      expect(cleaned.where((g) => g == 'Экшен' || g == 'Боевик').length, 1);
    });
  });

  group('Slang i18n architecture guard', () {
    test('forbids legacy monolithic lib/shared/i18n/translations.dart', () {
      expect(
        File('lib/shared/i18n/translations.dart').existsSync(),
        isFalse,
        reason: 'Legacy translations.dart is removed; all translations live in lib/i18n/**/*.i18n.json + strings.g.dart',
      );
    });

    test('forbids manual plural ternaries and legacy i18n lookups in lib/', () {
      final handWrittenLibFiles = dartFilesInLib()
          .where((f) => !relativePath(f).contains('/shared/i18n/generated/'))
          .toList();
      final violations = scanForPatterns(handWrittenLibFiles, [
        ('legacy I18nDictionary reference', RegExp(r'\bI18nDictionary\b')),
        (
          'legacy string-path i18n call (.tr/.tf/.tl/.tfl)',
          RegExp(r'\.(?:tr|tf|tl|tfl)\s*\('),
        ),
        (
          'manual plural modulo check (% 10 / % 100)',
          RegExp(r'%\s*(?:10|100)\b'),
        ),
        (
          'manual singular ternary (count/n == 1 ?)',
          RegExp(
            r'\b(?:count|n|days|hours|minutes|episodes|chapters|pages|titles|entries|items)\s*==\s*1\s*\?',
          ),
        ),
      ]);
      expect(
        violations,
        isEmpty,
        reason:
            'Manual pluralization ternaries and legacy .tr/.tf calls are forbidden in lib/:\n${violations.join('\n')}',
      );
    });

    test('validates locale namespaces and parity of translated keys', () {
      final enDir = Directory('lib/i18n/en');
      final ruDir = Directory('lib/i18n/ru');
      expect(enDir.existsSync(), isTrue);
      expect(ruDir.existsSync(), isTrue);

      Set<String> listJsonFiles(Directory dir) => dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.i18n.json'))
          .map((f) => f.uri.pathSegments.last)
          .toSet();

      final enFiles = listJsonFiles(enDir);
      final ruFiles = listJsonFiles(ruDir);
      expect(enFiles, isNotEmpty);
      expect(
        ruFiles,
        enFiles,
        reason:
            'en and ru must contain the exact same namespace .i18n.json files',
      );

      const pluralKeys = {'zero', 'one', 'two', 'few', 'many', 'other'};

      Set<String> extractKeyPaths(Map<String, dynamic> map, String prefix) {
        final paths = <String>{};
        for (final entry in map.entries) {
          if (entry.key.startsWith('@')) continue;
          final path = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
          final value = entry.value;
          if (value is Map<String, dynamic>) {
            final isPlural =
                value.isNotEmpty && value.keys.every(pluralKeys.contains);
            if (isPlural) {
              paths.add('$path<plural>');
            } else {
              paths.addAll(extractKeyPaths(value, path));
            }
          } else if (value is List) {
            paths.add('$path<list:${value.length}>');
          } else {
            paths.add(path);
          }
        }
        return paths;
      }

      for (final fileName in enFiles) {
        final enRaw = File('${enDir.path}/$fileName').readAsStringSync();
        final ruRaw = File('${ruDir.path}/$fileName').readAsStringSync();
        final enJson = jsonDecode(enRaw) as Map<String, dynamic>;
        final ruJson = jsonDecode(ruRaw) as Map<String, dynamic>;

        if (fileName == 'searchAliases.i18n.json') {
          // The parser reads this shared command table from the base locale.
          final defaults = enJson.remove('defaults(map)');
          expect(defaults, isA<Map<String, dynamic>>());
          expect((defaults as Map).values, everyElement(isA<String>()));
          expect(defaults, isNotEmpty);
        }
        if (fileName == 'detail.i18n.json') {
          // English inflects "day". Russian uses an invariant abbreviation and
          // must expose the same numeric argument through the generated API.
          final singular = ruJson['autoRefreshFixedInterval'];
          expect(singular, isA<String>());
          expect(singular, matches(RegExp(r'\{days:\s*num\}')));
          final plural = enJson.remove('autoRefreshFixedInterval(param=days)');
          expect(plural, isA<Map<String, dynamic>>());
          expect((plural as Map).keys, containsAll(['one', 'other']));
          expect(plural.keys, everyElement(isIn(pluralKeys)));
          expect(plural['other'], matches(RegExp(r'\{days:\s*num\}')));
          enJson['autoRefreshFixedInterval'] = (plural['other'] as String);
        }

        final enKeys = extractKeyPaths(enJson, '');
        final ruKeys = extractKeyPaths(ruJson, '');
        expect(
          ruKeys.difference(enKeys),
          isEmpty,
          reason: 'Extra ru keys in $fileName',
        );
        expect(
          enKeys.difference(ruKeys),
          isEmpty,
          reason: 'Missing ru keys in $fileName',
        );
      }
    });
  });
}
