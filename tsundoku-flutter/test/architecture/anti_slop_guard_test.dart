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

  String relativePath(File file) =>
      file.path.replaceAll('\\', '/');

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
            violations.add('${relativePath(file)}:${i + 1} [$label] -> ${line.trim()}');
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
          ('decorative emoji "$emoji" (use LucideIcons instead)', RegExp(RegExp.escape(emoji))),
      ];
      final violations = scanForPatterns(libFiles, checks);
      expect(
        violations,
        isEmpty,
        reason: 'Decorative emojis are forbidden in lib/ (use vector LucideIcons):\n${violations.join('\n')}',
      );
    });

    test('forbids uppercase kickers, alarm banners, and double-plus buttons', () {
      final globalViolations = scanForPatterns(libFiles, [
        ('alarm banner "ОПАСНАЯ ЗОНА"', RegExp(r'ОПАСНАЯ ЗОНА')),
        ('alarm banner "DANGER ZONE"', RegExp(r'DANGER ZONE')),
        ('double plus "+ + " in button text', RegExp(r'\+ \+ ')),
      ]);

      final searchModalFile = libFiles.where(
        (f) => relativePath(f).endsWith('/search_modal.dart'),
      ).toList();
      expect(searchModalFile, isNotEmpty, reason: 'search_modal.dart must exist');
      final searchViolations = scanForPatterns(searchModalFile, [
        ('eyebrow kicker "Внешние базы" in search_modal.dart', RegExp(r'Внешние базы|searchModal\.eyebrow')),
      ]);

      final libraryKickerFiles = libFiles.where((f) {
        final p = relativePath(f);
        return p.endsWith('/history_view.dart') || p.endsWith('/lists_view.dart');
      }).toList();
      expect(libraryKickerFiles.length, 2, reason: 'history_view.dart and lists_view.dart must exist');
      final kickerViolations = scanForPatterns(libraryKickerFiles, [
        ('eyebrow kicker "МЕДИАТЕКА"', RegExp(r'МЕДИАТЕКА')),
      ]);

      final all = [...globalViolations, ...searchViolations, ...kickerViolations];
      expect(
        all,
        isEmpty,
        reason: 'Forbidden kickers/alarm banners/double-plus found:\n${all.join('\n')}',
      );
    });

    test('forbids raw Material labelText and tautological hintText in lib/', () {
      final violations = scanForPatterns(libFiles, [
        ('raw Material "labelText:"', RegExp(r'\blabelText\s*:')),
        ('tautological "hintText: \'Название\'"', RegExp(r'''hintText\s*:\s*['"]Название['"]''')),
        ('tautological "hintText: \'Описание\'"', RegExp(r'''hintText\s*:\s*['"]Описание['"]''')),
      ]);
      expect(
        violations,
        isEmpty,
        reason: 'Raw labelText or tautological hintText is forbidden in lib/:\n${violations.join('\n')}',
      );
    });

    test('strips media type names from genres and translates Board & Card to Russian', () {
      const t = I18nDictionary(Locale.ru);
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
      expect(genreLabel('Board & Card', t, Locale.ru), equals('Настольные и карточные'));
      // Deduplicates identical localized genres
      expect(cleaned.where((g) => g == 'Экшен' || g == 'Боевик').length, 1);
    });
  });
}
