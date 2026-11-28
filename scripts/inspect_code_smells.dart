/// scripts/inspect_code_smells.dart
///
/// Bi-directional micro-optimization inspector for C# (.NET 10 / EF Core) and
/// Dart / Flutter (tsundoku-flutter/lib).
/// Finds suboptimal performance patterns, generates actionable diff
/// suggestions, and supports --fix.
///
/// Dart-порт scripts/inspect-code-smells.mjs: все C#-правила и режим --fix
/// сохранены 1:1, фронтенд-часть перенацелена со Svelte 5 / TypeScript на
/// Dart / Flutter (smell -> ближайший Flutter-эквивалент).
///
/// Запуск:
///   dart run scripts/inspect_code_smells.dart [--fix]
///   dart run scripts/inspect_code_smells.dart --help
///
/// Отчет: reports/code-smells.json
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Порог «слишком длинной» функции (строк в теле), Dart-фронтенд.
const int _longFunctionLines = 100;

/// Минимальное число одинаковых inline-литералов стиля в файле,
/// после которого они считаются дублями (Dart-фронтенд).
const int _duplicateStyleMinOccurrences = 3;

/// Каталоги, пропускаемые при обходе исходников.
const Set<String> _skippedDirNames = {'bin', 'obj', '.git'};

// ==========================================================
// 0. КОНТЕКСТ ПРОХОЖДЕНИЯ И ТОЧКА ВХОДА
// ==========================================================

class _InspectionContext {
  final List<Map<String, Object?>> findings = <Map<String, Object?>>[];
  final Set<String> _seenKeys = <String>{};
  int totalFixed = 0;

  void addFinding(Map<String, Object?> f) {
    final key = '${f['file']}:${f['line']}:${f['ruleId']}';
    if (_seenKeys.contains(key)) return;
    _seenKeys.add(key);
    findings.add(f);
  }
}

Future<void> main(List<String> args) async {
  if (args.contains('-h') || args.contains('--help')) {
    _printUsage();
    return;
  }
  final isFix = _parseIsFix(args);

  final rootDir = _resolveRootDir();
  final reportsDir = _path(rootDir, ['reports']);
  if (!Directory(reportsDir).existsSync()) {
    await Directory(reportsDir).create(recursive: true);
  }

  final ctx = _InspectionContext();

  // ==========================================
  // 1. C# BACKEND INSPECTOR (.NET 10 / EF Core)
  // ==========================================
  final csDirs = <String>[
    _path(rootDir, ['MediaTracker.Server', 'Features']),
    _path(rootDir, ['MediaTracker.Server', 'Domain']),
    _path(rootDir, ['MediaTracker.Server', 'Infrastructure']),
  ];
  final csFiles = <String>[
    for (final d in csDirs) ..._walkDir(d, ['.cs']),
  ];
  await _inspectCsFiles(csFiles, isFix, ctx, rootDir);

  // ==========================================
  // 2. FRONTEND INSPECTOR (Dart / Flutter, tsundoku-flutter/lib)
  // ==========================================
  final uiSrcDir = _path(rootDir, ['tsundoku-flutter', 'lib']);
  final uiFiles = _walkDir(uiSrcDir, ['.dart'])
      .where((f) => !_baseName(f).endsWith('.g.dart'))
      .toList();
  await _inspectDartFiles(uiFiles, ctx, rootDir);

  // ==========================================
  // 3. WRITE REPORTS AND DISPLAY CONSOLE SUMMARY
  // ==========================================
  final outputPath = _path(rootDir, ['reports', 'code-smells.json']);
  await File(outputPath).writeAsString(
    JsonEncoder.withIndent('  ').convert(ctx.findings),
    encoding: utf8,
  );

  _printSummary(isFix, ctx, csFiles.length, uiFiles.length);
}

// ==========================================================
// CLI / ОКРУЖЕНИЕ
// ==========================================================

void _printUsage() {
  stdout.writeln(
      'scripts/inspect_code_smells.dart\n'
      'Bi-directional micro-optimization inspector for C# (.NET 10 / EF Core)\n'
      'and Dart / Flutter (tsundoku-flutter/lib).\n'
      'Finds suboptimal performance patterns, generates actionable diff\n'
      'suggestions, and supports --fix.\n'
      '\n'
      'Использование:\n'
      '  dart run scripts/inspect_code_smells.dart [--fix]\n'
      '  dart run scripts/inspect_code_smells.dart -h | --help\n'
      '\n'
      'Флаги:\n'
      '  --fix          автоматически исправить C#-запахи (EF-NoTracking,\n'
      '                 LINQ-Optimizations) прямо в исходниках и записать отчет\n'
      '  -h, --help     показать эту справку\n'
      '\n'
      'Отчет: reports/code-smells.json');
}

bool _parseIsFix(List<String> args) {
  for (final a in args) {
    if (a == '--fix') return true;
    if (a.startsWith('--fix=')) {
      final v = a.substring('--fix='.length).toLowerCase();
      return v == 'true' || v == '1' || v == 'yes';
    }
  }
  return false;
}

/// Корень репозитория: каталог скрипта + уровень вверх, с фолбэком на cwd.
String _resolveRootDir() {
  try {
    final scriptPath = Platform.script.toFilePath();
    if (scriptPath.isNotEmpty) {
      final root = File(scriptPath).parent.parent.path;
      if (Directory(root).existsSync()) return _normalizeSeparators(root);
    }
  } catch (_) {
    // Фолбэк ниже: текущий рабочий каталог.
  }
  return _normalizeSeparators(Directory.current.path);
}

String _normalizeSeparators(String p) {
  final sep = Platform.pathSeparator;
  return p.replaceAll('/', sep).replaceAll('\\', sep);
}

String _join(String dir, String segment) {
  final sep = Platform.pathSeparator;
  if (dir.endsWith(sep)) return '$dir$segment';
  return '$dir$sep$segment';
}

String _path(String root, List<String> segments) {
  var p = root;
  for (final s in segments) {
    p = _join(p, s);
  }
  return p;
}

String _baseName(String p) {
  final norm = p.replaceAll('\\', '/');
  final i = norm.lastIndexOf('/');
  return i >= 0 ? norm.substring(i + 1) : norm;
}

String _relativeTo(String root, String filePath) {
  if (root.isEmpty || !filePath.startsWith(root)) return filePath;
  var p = filePath.substring(root.length);
  while (p.startsWith('/') || p.startsWith(Platform.pathSeparator)) {
    p = p.substring(1);
  }
  return _normalizeSeparators(p);
}

Future<String> _readText(File file) async =>
    utf8.decode(await file.readAsBytes(), allowMalformed: true);

List<String> _walkDir(String dir, List<String> extensions) {
  final results = <String>[];
  final directory = Directory(dir);
  if (!directory.existsSync()) return results;
  final entries = directory.listSync(followLinks: false)
    ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
  for (final entry in entries) {
    final name = _baseName(entry.path);
    if (_skippedDirNames.contains(name)) continue;
    if (entry is Directory) {
      results.addAll(_walkDir(entry.path, extensions));
    } else if (extensions.any(name.endsWith)) {
      results.add(entry.path);
    }
  }
  return results;
}

/// Эмуляция JS `regex.exec` с глобальным lastIndex: первый матч,
/// начинающийся на позиции >= [from].
RegExpMatch? _execFrom(RegExp re, String input, int from) {
  if (from < 0) from = 0;
  for (final m in re.allMatches(input)) {
    if (m.start >= from) return m;
  }
  return null;
}

Map<String, Object?> _finding(
  String file,
  int line,
  String ruleId,
  String severity,
  String title,
  String description,
  String currentCode,
  String suggestedCode,
) =>
    <String, Object?>{
      'file': file,
      'line': line,
      'ruleId': ruleId,
      'severity': severity,
      'title': title,
      'description': description,
      'currentCode': currentCode,
      'suggestedCode': suggestedCode,
      'diff': _makeUnifiedDiff(currentCode, suggestedCode),
      'fixed': false,
    };

String _makeUnifiedDiff(String oldCode, String newCode) {
  final diffLines = <String>[
    for (final line in oldCode.trim().split('\n')) '- $line',
    for (final line in newCode.trim().split('\n')) '+ $line',
  ];
  return diffLines.join('\n');
}

/// Класс, в теле которого находится позиция [index] (грубый скан скобок),
/// порт JS getClassBodyAt.
({String className, String body})? _getClassBodyAt(
    String content, int index) {
  final before = content.substring(0, index);
  final classRe = RegExp(
    r'(?:public|internal|private)?\s*(?:sealed\s+)?class\s+(\w+)[^{]*\{',
    dotAll: true,
  );
  final matches = classRe.allMatches(before).toList();
  if (matches.isEmpty) return null;
  final last = matches.last;
  final afterHeader = content.substring(last.start + last.group(0)!.length);
  var depth = 1;
  var end = afterHeader.length;
  for (var i = 0; i < afterHeader.length; i++) {
    final ch = afterHeader[i];
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth == 0) {
        end = i;
        break;
      }
    }
  }
  return (
    className: last.group(1)!,
    body: afterHeader.substring(0, end),
  );
}

// ==========================================================
// 1. C# BACKEND INSPECTOR (.NET 10 / EF Core)
// ==========================================================

Future<void> _inspectCsFiles(
  List<String> files,
  bool isFix,
  _InspectionContext ctx,
  String rootDir,
) async {
  final efQueryRegex = RegExp(
      r'db\.([A-Z]\w+)([\s\S]*?)\.(ToListAsync|FirstOrDefaultAsync|SingleOrDefaultAsync|ToArrayAsync)\s*\(');
  final joinQueryRegex = RegExp(r'\.Join\(\s*db\.([A-Z]\w+)\s*\.Where\(');
  final whereCountRegex = RegExp(
      r'\.Where\s*\(([^()]+(?:\([^()]*\)[^()]*)*)\)\s*\.Count\s*\(\s*\)');
  final whereFirstRegex = RegExp(
      r'\.Where\s*\(([^()]+(?:\([^()]*\)[^()]*)*)\)\s*\.FirstOrDefault\s*\(\s*\)');
  final whereFirstAsyncRegex = RegExp(
      r'\.Where\s*\(([^()]+(?:\([^()]*\)[^()]*)*)\)\s*\.FirstOrDefaultAsync\s*\(([^()]*)\)');
  final whereAnyRegex = RegExp(
      r'\.Where\s*\(([^()]+(?:\([^()]*\)[^()]*)*)\)\s*\.Any\s*\(\s*\)');
  final countZeroRegex = RegExp(r'(\b[\w.]+)\.Count\(\)\s*==\s*0');
  final countGtZeroRegex = RegExp(r'(\b[\w.]+)\.Count\(\)\s*>\s*0');
  final regexInstantiationPattern = RegExp(
      r'(?:private|public|protected|internal)?\s*(?:static\s+)?(?:readonly\s+)?Regex\s+(\w+)\s*=\s*new\s*\(([^;]+)\);');
  final loopHeadRegex = RegExp(r'\b(for|foreach|while)\s*\(');
  final parserLineRegex =
      RegExp(r'ParseYear|Tokens', caseSensitive: false);
  final splitCallRegex = RegExp(r'\.Split\s*\(');
  final splitDashTryParseRegex =
      RegExp(r"int\.TryParse\([^.]+\.Split\('-'\)\[0\][^)]*\)");

  for (final filePath in files) {
    var content = await _readText(File(filePath));
    final relPath = _relativeTo(rootDir, filePath);
    var fileModified = false;
    final lines = content.split('\n');

    // ----------------------------------------------------
    // RULE 1: EF-NoTracking
    // ----------------------------------------------------
    var lastIndex = 0;
    while (true) {
      final m = _execFrom(efQueryRegex, content, lastIndex);
      if (m == null) break;
      final matchIndex = m.start;
      lastIndex = matchIndex + m.group(0)!.length;
      final entitySet = m.group(1)!;
      final chain = m.group(2)!;
      final terminalMethod = m.group(3)!;

      // Skip if already has AsNoTracking or is an update operation
      if (chain.contains('.AsNoTracking()') ||
          chain.contains('.ExecuteUpdateAsync')) {
        continue;
      }

      // Determine the enclosing class scope
      final classInfo = _getClassBodyAt(content, matchIndex);
      if (classInfo == null) continue;

      // If the class contains SaveChangesAsync or AutoRefreshRunner,
      // tracking is required
      if (classInfo.body.contains('SaveChangesAsync') ||
          classInfo.body.contains('AutoRefreshRunner')) {
        continue;
      }

      final lineNum = content.substring(0, matchIndex).split('\n').length;
      final currentCodeLines = lines
          .sublist(
            max(0, lineNum - 1),
            min(lines.length, lineNum + 4),
          )
          .join('\n');

      String replacement;
      String suggestedCode;
      if (chain.startsWith('\n')) {
        final indentMatch = RegExp(r'^\n(\s*)').firstMatch(chain);
        final indent = indentMatch != null ? indentMatch.group(1)! : '            ';
        replacement = 'db.$entitySet\n$indent.AsNoTracking()';
        suggestedCode = currentCodeLines.replaceFirst(
          'db.$entitySet\n',
          'db.$entitySet\n$indent.AsNoTracking()\n',
        );
      } else {
        replacement = 'db.$entitySet.AsNoTracking()';
        suggestedCode = currentCodeLines.replaceFirst(
          'db.$entitySet',
          'db.$entitySet.AsNoTracking()',
        );
      }

      final finding = _finding(
        relPath,
        lineNum,
        'EF-NoTracking',
        'warning',
        'Отсутствует .AsNoTracking() в read-only запросе EF Core',
        "Запрос к 'db.$entitySet' завершается терминальным '$terminalMethod()' "
            "в классе '${classInfo.className}' без SaveChangesAsync. Включение "
            '.AsNoTracking() устраняет затраты на Change Tracker и аллокацию '
            'снимков сущностей.',
        currentCodeLines.trim(),
        suggestedCode.trim(),
      );

      if (isFix) {
        content = content.substring(0, matchIndex) +
            replacement +
            content.substring(matchIndex + 'db.$entitySet'.length);
        finding['fixed'] = true;
        fileModified = true;
        ctx.totalFixed++;
      }

      ctx.addFinding(finding);
    }

    // Check un-tracked tables inside .Join(db.<EntitySet>...
    lastIndex = 0;
    while (true) {
      final m = _execFrom(joinQueryRegex, content, lastIndex);
      if (m == null) break;
      final matchIndex = m.start;
      lastIndex = matchIndex + m.group(0)!.length;
      final entitySet = m.group(1)!;
      final lineNum = content.substring(0, matchIndex).split('\n').length;
      final oldCode = '.Join(db.$entitySet.Where(';
      final newCode = '.Join(db.$entitySet.AsNoTracking().Where(';

      final finding = _finding(
        relPath,
        lineNum,
        'EF-NoTracking',
        'warning',
        'Отсутствует .AsNoTracking() для joined таблицы db.$entitySet',
        'Присоединение таблицы db.$entitySet в read-only запросе без '
            '.AsNoTracking() приводит к отслеживанию строк в контексте.',
        oldCode,
        newCode,
      );

      if (isFix) {
        content = content.replaceFirst(oldCode, newCode);
        finding['fixed'] = true;
        fileModified = true;
        ctx.totalFixed++;
      }
      ctx.addFinding(finding);
    }

    // ----------------------------------------------------
    // RULE 2: LINQ-Optimizations
    // ----------------------------------------------------
    lastIndex = 0;
    while (true) {
      final m = _execFrom(whereCountRegex, content, lastIndex);
      if (m == null) break;
      final matchIndex = m.start;
      lastIndex = matchIndex + m.group(0)!.length;
      final lineNum = content.substring(0, matchIndex).split('\n').length;
      final pred = m.group(1)!.trim();
      final oldCode = m.group(0)!;
      final newCode = '.Count($pred)';
      final finding = _finding(
        relPath,
        lineNum,
        'LINQ-Optimizations',
        'warning',
        'Неоптимальная цепочка LINQ: .Where(...).Count()',
        'Фильтрация .Where(...) перед вызовом .Count() создает промежуточный '
            'итератор. Используйте перегрузку .Count(predicate).',
        oldCode,
        newCode,
      );
      if (isFix) {
        content = content.replaceFirst(oldCode, newCode);
        finding['fixed'] = true;
        fileModified = true;
        ctx.totalFixed++;
      }
      ctx.addFinding(finding);
    }

    lastIndex = 0;
    while (true) {
      final m = _execFrom(whereFirstRegex, content, lastIndex);
      if (m == null) break;
      final matchIndex = m.start;
      lastIndex = matchIndex + m.group(0)!.length;
      final lineNum = content.substring(0, matchIndex).split('\n').length;
      final pred = m.group(1)!.trim();
      final oldCode = m.group(0)!;
      final newCode = '.FirstOrDefault($pred)';
      final finding = _finding(
        relPath,
        lineNum,
        'LINQ-Optimizations',
        'warning',
        'Неоптимальная цепочка LINQ: .Where(...).FirstOrDefault()',
        'Вызов .Where(...) перед .FirstOrDefault() создает лишнюю обертку. '
            'Используйте перегрузку .FirstOrDefault(predicate).',
        oldCode,
        newCode,
      );
      if (isFix) {
        content = content.replaceFirst(oldCode, newCode);
        finding['fixed'] = true;
        fileModified = true;
        ctx.totalFixed++;
      }
      ctx.addFinding(finding);
    }

    lastIndex = 0;
    while (true) {
      final m = _execFrom(whereFirstAsyncRegex, content, lastIndex);
      if (m == null) break;
      final matchIndex = m.start;
      lastIndex = matchIndex + m.group(0)!.length;
      final lineNum = content.substring(0, matchIndex).split('\n').length;
      final pred = m.group(1)!.trim();
      final arg = m.group(2)!.trim();
      final oldCode = m.group(0)!;
      final newCode = arg.isEmpty
          ? '.FirstOrDefaultAsync($pred)'
          : '.FirstOrDefaultAsync($pred, $arg)';
      final finding = _finding(
        relPath,
        lineNum,
        'LINQ-Optimizations',
        'warning',
        'Неоптимальная цепочка LINQ: .Where(...).FirstOrDefaultAsync()',
        'Вызов .Where(...) перед .FirstOrDefaultAsync() создает лишний '
            'LINQ-узел. Используйте перегрузку .FirstOrDefaultAsync(predicate, ct).',
        oldCode,
        newCode,
      );
      if (isFix) {
        content = content.replaceFirst(oldCode, newCode);
        finding['fixed'] = true;
        fileModified = true;
        ctx.totalFixed++;
      }
      ctx.addFinding(finding);
    }

    lastIndex = 0;
    while (true) {
      final m = _execFrom(whereAnyRegex, content, lastIndex);
      if (m == null) break;
      final matchIndex = m.start;
      lastIndex = matchIndex + m.group(0)!.length;
      final lineNum = content.substring(0, matchIndex).split('\n').length;
      final pred = m.group(1)!.trim();
      final oldCode = m.group(0)!;
      final newCode = '.Any($pred)';
      final finding = _finding(
        relPath,
        lineNum,
        'LINQ-Optimizations',
        'warning',
        'Неоптимальная цепочка LINQ: .Where(...).Any()',
        'Вызов .Where(...) перед .Any() создает промежуточный энумератор. '
            'Используйте перегрузку .Any(predicate).',
        oldCode,
        newCode,
      );
      if (isFix) {
        content = content.replaceFirst(oldCode, newCode);
        finding['fixed'] = true;
        fileModified = true;
        ctx.totalFixed++;
      }
      ctx.addFinding(finding);
    }

    lastIndex = 0;
    while (true) {
      final m = _execFrom(countZeroRegex, content, lastIndex);
      if (m == null) break;
      final matchIndex = m.start;
      lastIndex = matchIndex + m.group(0)!.length;
      final lineNum = content.substring(0, matchIndex).split('\n').length;
      final target = m.group(1)!;
      final oldCode = m.group(0)!;
      final newCode = '!$target.Any()';
      final finding = _finding(
        relPath,
        lineNum,
        'LINQ-Optimizations',
        'warning',
        'Замена .Count() == 0 на !.Any()',
        'Вызов .Count() для проверки на пустоту производит полный обход '
            'последовательности O(N), тогда как .Any() завершается на первом '
            'элементе O(1).',
        oldCode,
        newCode,
      );
      if (isFix) {
        content = content.replaceFirst(oldCode, newCode);
        finding['fixed'] = true;
        fileModified = true;
        ctx.totalFixed++;
      }
      ctx.addFinding(finding);
    }

    lastIndex = 0;
    while (true) {
      final m = _execFrom(countGtZeroRegex, content, lastIndex);
      if (m == null) break;
      final matchIndex = m.start;
      lastIndex = matchIndex + m.group(0)!.length;
      final lineNum = content.substring(0, matchIndex).split('\n').length;
      final target = m.group(1)!;
      final oldCode = m.group(0)!;
      final newCode = '$target.Any()';
      final finding = _finding(
        relPath,
        lineNum,
        'LINQ-Optimizations',
        'warning',
        'Замена .Count() > 0 на .Any()',
        'Вызов .Count() для проверки наличия элементов требует полного обхода '
            'коллекции O(N), тогда как .Any() завершается на первом элементе O(1).',
        oldCode,
        newCode,
      );
      if (isFix) {
        content = content.replaceFirst(oldCode, newCode);
        finding['fixed'] = true;
        fileModified = true;
        ctx.totalFixed++;
      }
      ctx.addFinding(finding);
    }

    // ----------------------------------------------------
    // RULE 3: Generated-Regex
    // ----------------------------------------------------
    lastIndex = 0;
    while (true) {
      final m = _execFrom(regexInstantiationPattern, content, lastIndex);
      if (m == null) break;
      lastIndex = m.start + m.group(0)!.length;
      final lineNum = content.substring(0, m.start).split('\n').length;
      final name = m.group(1)!;
      final args = m.group(2)!.trim();
      final oldCode = m.group(0)!;
      final suggestedMethod =
          '[GeneratedRegex($args)]\n    private static partial Regex $name();';

      ctx.addFinding(_finding(
        relPath,
        lineNum,
        'Generated-Regex',
        'warning',
        "Использование new Regex вместо [GeneratedRegex] для '$name'",
        'Создание экземпляров Regex во время выполнения требует динамической '
            'компиляции и увеличивает время старта и аллокации. В .NET 10 '
            'используйте генератор исходного кода [GeneratedRegex].',
        oldCode,
        suggestedMethod,
      ));
    }

    // ----------------------------------------------------
    // RULE 4: Span-Allocations
    // ----------------------------------------------------
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (loopHeadRegex.hasMatch(line) || parserLineRegex.hasMatch(line)) {
        final loopEnd = min(lines.length, i + 15);
        for (var j = i; j < loopEnd; j++) {
          final loopLine = lines[j];
          if (splitCallRegex.hasMatch(loopLine) &&
              !loopLine.contains('MemoryExtensions')) {
            String suggestedCode;
            if (loopLine.contains("Split('-')")) {
              suggestedCode = loopLine.replaceFirst(
                splitDashTryParseRegex,
                'SpanParserExtensions.ParseYearFromDateString(value)',
              );
            } else {
              suggestedCode =
                  '// ReadOnlySpan<char> / MemoryExtensions.Split\n${loopLine.trim()}';
            }
            ctx.addFinding(_finding(
              relPath,
              j + 1,
              'Span-Allocations',
              'info',
              'Аллокация массива через string.Split внутри цикла / парсера',
              'Вызов string.Split приводит к созданию строковых массивов в куче. '
                  'Рассмотрите MemoryExtensions.Split, SpanParserExtensions или '
                  'ReadOnlySpan<char>.',
              loopLine.trim(),
              suggestedCode.trim(),
            ));
            break;
          }
        }
      }
    }

    if (fileModified) {
      await File(filePath).writeAsString(content, encoding: utf8);
    }
  }
}

// ==========================================================
// 2. FRONTEND INSPECTOR (Dart / Flutter, tsundoku-flutter/lib)
// ==========================================================

Future<void> _inspectDartFiles(
  List<String> files,
  _InspectionContext ctx,
  String rootDir,
) async {
  for (final filePath in files) {
    final content = await _readText(File(filePath));
    final relPath = _relativeTo(rootDir, filePath);
    final lines = content.split('\n');

    _ruleUncachedRegex(relPath, lines, ctx); // <- Svelte-Uncached-Regex
    _ruleDuplicateStyle(relPath, lines, ctx); // <- Svelte-Collection-StateRaw
    _ruleDebounce(relPath, lines, ctx); // <- Heavy-Event-Debounce
    _ruleNestedTernary(relPath, lines, ctx); // <- Layout-Thrashing-Pattern
    _ruleLongFunction(relPath, lines, ctx);
    _ruleMagicNumbers(relPath, lines, ctx);
    _rulePrintUsage(relPath, lines, ctx);
  }
}

final RegExp _commentOrImportRe =
    RegExp(r'^\s*(?:import|part|export|library|//|/\*|\*)');

/// RULE 5: Dart-Uncached-Regex (порт Svelte-Uncached-Regex).
///
/// Регулярное выражение, создаваемое внутри тела метода, пересоздается при
/// каждом вызове. Кешированные варианты (static final поля, top-level final,
/// инициализаторы полей класса) пропускаются через стек блоков.
void _ruleUncachedRegex(
    String relPath, List<String> lines, _InspectionContext ctx) {
  final regexLiteralStartRe = RegExp(r'''RegExp\(\s*(r?)(['"])''');

  String? flagLineFor(String line) {
    if (!line.contains('RegExp(')) return null;
    if (line.contains('static final') || line.contains('static const')) {
      return null;
    }
    final m = regexLiteralStartRe.firstMatch(line);
    if (m == null) return null;
    final scan = _scanRegExpLiteral(line, m.start);
    if (scan == null) return null;
    return line; // есть валидный литерал RegExp
  }

  final blockStack = <String>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];

    // Проверка строки выполняется по состоянию стека ДО обновления скобками
    // этой строки: литералы на уровне класса/модуля считаются кешированными.
    if (!_commentOrImportRe.hasMatch(line)) {
      final flagLine = flagLineFor(line);
      if (flagLine != null && blockStack.contains('fn')) {
        final m = regexLiteralStartRe.firstMatch(line)!;
        final scan = _scanRegExpLiteral(line, m.start)!;
        final fullLiteral =
            line.substring(m.start, min(line.length, scan.closeQuoteIndex + 2));
        final pattern = scan.pattern;
        final shortPattern =
            pattern.length > 48 ? '${pattern.substring(0, 48)}…' : pattern;
        final trimmed = line.trim();
        final suggestedBody = trimmed.contains(fullLiteral)
            ? trimmed.replaceFirst(fullLiteral, '_cachedRegex')
            : '${trimmed} // используйте _cachedRegex';
        ctx.addFinding(_finding(
          relPath,
          i + 1,
          'Dart-Uncached-Regex',
          'warning',
          'Некешированное регулярное выражение /$shortPattern/ в теле метода',
          'Литерал RegExp внутри тела метода пересоздается при каждом вызове: '
              'компиляция шаблона стоит времени и аллокаций. Вынесите его в '
              'static final поле класса или файл утилит — компиляция выполнится '
              'один раз.',
          trimmed,
          '// На уровне класса:\n'
              "static final _cachedRegex = RegExp(r'$pattern');\n"
              '// В теле метода:\n'
              '$suggestedBody',
        ));
      }
    }

    // Обновление стека блоков (грубый подсчет скобок, как в оригинале).
    final opens = '{'.allMatches(line).length;
    final closes = '}'.allMatches(line).length;
    if (opens != closes) {
      final kind = _lineBlockKind(line);
      if (opens > closes) {
        for (var k = 0; k < opens - closes; k++) {
          blockStack.add(kind);
        }
      } else {
        for (var k = 0; k < closes - opens && blockStack.isNotEmpty; k++) {
          blockStack.removeLast();
        }
      }
    }
  }
}

({String pattern, int closeQuoteIndex})? _scanRegExpLiteral(
    String line, int startIdx) {
  var i = startIdx + 'RegExp('.length;
  while (i < line.length && line[i] == ' ') {
    i++;
  }
  var isRaw = false;
  if (i < line.length && line[i] == 'r') {
    isRaw = true;
    i++;
  }
  if (i >= line.length || (line[i] != "'" && line[i] != '"')) return null;
  final quote = line[i];
  i++;
  final buf = StringBuffer();
  while (i < line.length) {
    final ch = line[i];
    if (!isRaw && ch == r'\') {
      if (i + 1 < line.length) {
        buf.write(ch);
        buf.write(line[i + 1]);
        i += 2;
        continue;
      }
      return null;
    }
    if (ch == quote) {
      return (pattern: buf.toString(), closeQuoteIndex: i);
    }
    buf.write(ch);
    i++;
  }
  return null;
}

String _lineBlockKind(String line) {
  if (RegExp(
          r'^\s*(?:abstract\s+|sealed\s+|base\s+|interface\s+|final\s+)*(?:class|enum|mixin|extension)[\s<{]')
      .hasMatch(line)) {
    return 'class';
  }
  if (_looksLikeFnHeader(line)) return 'fn';
  return 'other';
}

bool _looksLikeFnHeader(String line) {
  final t = line.trim();
  if (!t.contains('(') || !t.contains(')')) return false;
  if (t.startsWith('}')) return false;
  if (RegExp(
          r'^(?:if|for|while|switch|catch|else|do|try|return|case|default|throw|await|on|assert)\b')
      .hasMatch(t)) {
    return false;
  }
  if (RegExp(r'^(?:abstract|sealed|base|interface|final)?\s*(?:class|enum|mixin|extension)\b')
      .hasMatch(t)) {
    return false;
  }
  return RegExp(r'''(?:^|\s)[_$]?[A-Za-z_$][\w$]*\s*(?:<[^()]*>)?\(''')
      .hasMatch(t);
}

/// RULE 6: Flutter-Duplicate-Style (порт Svelte-Collection-StateRaw,
/// ближайший Flutter-эквивалент «inline-style / duplicate-style» —
/// повторяющиеся литералы стилей виджетов вместо констант).
void _ruleDuplicateStyle(
    String relPath, List<String> lines, _InspectionContext ctx) {
  final styleLiteralRegexes = <RegExp>[
    RegExp(r'TextStyle\((?:[^()]|\([^()]*\))*\)'),
    RegExp(r'EdgeInsets\.(?:all|symmetric|only|fromLTRB)\((?:[^()]|\([^()]*\))*\)'),
    RegExp(r'Color\(0x[0-9a-fA-F]{6,8}\)'),
  ];
  final wsRe = RegExp(r'\s+');

  // normalized literal -> (count, firstLine, firstLiteral)
  final counts = <String, (int, int, String)>{};

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_commentOrImportRe.hasMatch(line)) continue;
    for (final re in styleLiteralRegexes) {
      for (final m in re.allMatches(line)) {
        final literal = m.group(0)!;
        final normalized = literal.replaceAll(wsRe, ' ').trim();
        final existing = counts[normalized];
        if (existing == null) {
          counts[normalized] = (1, i + 1, literal);
        } else {
          counts[normalized] =
              (existing.$1 + 1, existing.$2, existing.$3);
        }
      }
    }
  }

  for (final entry in counts.entries) {
    final (count, firstLine, literal) = entry.value;
    if (count < _duplicateStyleMinOccurrences) continue;
    final normalized = entry.key;
    final short = normalized.length > 60
        ? '${normalized.substring(0, 60)}…'
        : normalized;
    ctx.addFinding(_finding(
      relPath,
      firstLine,
      'Flutter-Duplicate-Style',
      'warning',
      'Повторяющийся inline-стиль (${count}×): $short',
      "Литерал стиля '$normalized' повторяется $count раз в файле. Вынесите "
          'его в static const/final токен на уровне класса или в тему — это '
          'сократит количество объектов, создаваемых при каждой пересборке '
          'виджетов.',
      literal,
      'static const _sharedStyle = $normalized;',
    ));
  }
}

/// RULE 7: Heavy-Event-Debounce (прямой порт): обработчики ввода/скролла
/// с «поисковыми» именами без debounce.
void _ruleDebounce(String relPath, List<String> lines, _InspectionContext ctx) {
  final onChangedRe = RegExp(r'onChanged\s*[:=]\s*([^,\n]+)');
  final listenerRe = RegExp(r'(?:onScroll|addListener)\s*\(\s*([^),\n]+)');
  final searchRe = RegExp(r'search|query|filter|scroll', caseSensitive: false);

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_commentOrImportRe.hasMatch(line)) continue;
    final m = onChangedRe.firstMatch(line) ?? listenerRe.firstMatch(line);
    if (m == null) continue;
    final handler = m.group(1)!.trim();
    if (handler.isEmpty) continue;
    if (!searchRe.hasMatch(handler)) continue;
    if (line.toLowerCase().contains('debounce')) continue;

    ctx.addFinding(_finding(
      relPath,
      i + 1,
      'Heavy-Event-Debounce',
      'info',
      'Событие ввода/скролла без debounce: $handler',
      "Обработчик '$handler' вызывается на каждый тик события. Убедитесь, что "
          'сетевые запросы или тяжелые фильтрации защищены debounce (например, '
          'Timer с Duration(milliseconds: 300) или готовый Debouncer).',
      line.trim(),
      line.trim().replaceFirst(handler, 'debounce($handler, 300)'),
    ));
  }
}

/// RULE 8: Dart-Nested-Ternary (замена Layout-Thrashing-Pattern; во Flutter
/// нет принудительного reflow, ближайший враг бюджета кадра — тяжелые и
/// нечитаемые выражения в build, в первую очередь вложенные тернарники).
void _ruleNestedTernary(
    String relPath, List<String> lines, _InspectionContext ctx) {
  final nestedTernaryRe = RegExp(r'\?[^?:\n]*:[^?\n]*\?[^?:\n]*:');

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_commentOrImportRe.hasMatch(line)) continue;
    if (!nestedTernaryRe.hasMatch(line)) continue;

    ctx.addFinding(_finding(
      relPath,
      i + 1,
      'Dart-Nested-Ternary',
      'warning',
      'Вложенный тернарный оператор в одну строку',
      'Несколько тернарных операторов в одном выражении усложняют чтение, '
          'мешают const-оптимизациям и увеличению бюджета кадра. Замените на '
          'if/else, switch-выражение или отдельный виджет.',
      line.trim(),
      '// Разбейте вложенный тернарник:\n'
          'final result;\n'
          'if (<условие1>) {\n'
          '  // ...\n'
          '} else if (<условие2>) {\n'
          '  // ...\n'
          '} else {\n'
          '  // ...\n'
          '}',
    ));
  }
}

/// RULE 8b: Dart-Long-Function — «overlong functions»: тела функций,
/// превышающие порог, мешают const-оптимизациям и плавности (бюджет кадра).
void _ruleLongFunction(
    String relPath, List<String> lines, _InspectionContext ctx) {
  var depth = 0;
  var inFn = false;
  var fnStart = -1;
  var baseDepth = 0;
  var sigStart = -1;
  var parenDebt = 0;
  final fnNameRe = RegExp(r'''[_$]?[A-Za-z_$][\w$]*\s*(?:<[^()]*>)?\(''');

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final openP = '('.allMatches(line).length;
    final closeP = ')'.allMatches(line).length;

    if (!inFn) {
      if (sigStart < 0) {
        if (_looksLikeFnHeader(line)) {
          sigStart = i;
          parenDebt = openP - closeP;
        }
      } else {
        parenDebt += openP - closeP;
        // Защита от «сигнатур», которые на самом деле — литералы списков.
        if (i - sigStart > 10) {
          sigStart = -1;
          parenDebt = 0;
        }
      }
      if (sigStart >= 0 && parenDebt <= 0) {
        if (line.trim().endsWith('{')) {
          inFn = true;
          fnStart = sigStart;
          baseDepth = depth;
        }
        sigStart = -1;
        parenDebt = 0;
      }
    }

    depth += '{'.allMatches(line).length - '}'.allMatches(line).length;

    if (inFn && depth <= baseDepth) {
      final bodyLen = i - fnStart + 1;
      if (bodyLen > _longFunctionLines) {
        final sigLine = lines[fnStart];
        final nameMatch = fnNameRe.firstMatch(sigLine);
        final fnName = nameMatch != null
            ? nameMatch.group(0)!.replaceAll(RegExp(r'\s*\($'), '')
            : sigLine.trim();
        ctx.addFinding(_finding(
          relPath,
          fnStart + 1,
          'Dart-Long-Function',
          'info',
          'Слишком длинная функция/метод ($bodyLen строк): $fnName',
          'Тело функции занимает $bodyLen строк (порог $_longFunctionLines). '
              'Длинные build-методы и обработчики мешают const-оптимизациям, '
              'ухудшают читаемость и затрудняют вынесение подвиджетов. '
              'Разбейте функцию на части.',
          sigLine.trim().length > 200
              ? sigLine.trim().substring(0, 200)
              : sigLine.trim(),
          '// Разбейте на private-виджеты/методы:\n'
              '// Widget _part(...) { ... }\n'
              '// Целевой размер функции: до $_longFunctionLines строк.',
        ));
      }
      inFn = false;
      fnStart = -1;
    }
  }
}

/// RULE 9: Dart-Magic-Numbers — «магические числа»: дробные литералы в
/// layout-коде, которые стоит заменить именованными константами.
void _ruleMagicNumbers(
    String relPath, List<String> lines, _InspectionContext ctx) {
  final layoutContextRe = RegExp(
      r'SizedBox\(|EdgeInsets|fontSize:|\bheight:|\bwidth:|Radius\.|borderRadius|padding|Opacity\(|\bopacity:');
  final fractionalRe = RegExp(r'\b\d+\.\d+\b');
  final declarationRe =
      RegExp(r'^\s*(?:static\s+(?:final|const)\b|final\b|const\s+[a-z_A-Z])');
  final excluded = <double>{0.0, 0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0};

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_commentOrImportRe.hasMatch(line)) continue;
    if (declarationRe.hasMatch(line)) continue;
    if (!layoutContextRe.hasMatch(line)) continue;
    for (final m in fractionalRe.allMatches(line)) {
      final value = double.tryParse(m.group(0)!);
      if (value == null) continue;
      if (value.truncateToDouble() == value) continue; // 12.0 — целевой токен
      if (excluded.contains(value)) continue; // line-height / opacity токены
      ctx.addFinding(_finding(
        relPath,
        i + 1,
        'Dart-Magic-Numbers',
        'info',
        'Магическое число ${m.group(0)} в layout-коде',
        'Дробный литерал ${m.group(0)} в layout-параметрах — «магическое '
            'число». Вынесите его в именованную константу (design-token) на '
            'уровне класса или темы, чтобы значение было легко менять и '
            'переиспользовать.',
        line.trim(),
        '// Вынесите в именованную константу:\n'
            'static const double _kToken = ${m.group(0)};',
      ));
      break; // одно замечание на строку
    }
  }
}

/// RULE 10: Dart-Print-Usage — «console.log → print/debugPrint» + lint
/// avoid_print: прямой print() в production-коде библиотеки.
void _rulePrintUsage(
    String relPath, List<String> lines, _InspectionContext ctx) {
  final barePrintRe = RegExp(r'(?:^|[^A-Za-z0-9_.])print\(');

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_commentOrImportRe.hasMatch(line)) continue;
    if (!barePrintRe.hasMatch(line)) continue;

    ctx.addFinding(_finding(
      relPath,
      i + 1,
      'Dart-Print-Usage',
      'warning',
      'print() в production-коде',
      'Прямой print() (lint avoid_print) синхронно пишет в stdout и теряется '
          'в release-сборках. Используйте debugPrint() или логгер с уровнями.',
      line.trim(),
      line.trim().replaceFirst('print(', 'debugPrint('),
    ));
  }
}

// ==========================================================
// 3. КОНСОЛЬНАЯ СВОДКА
// ==========================================================

void _printSummary(
    bool isFix, _InspectionContext ctx, int csCount, int uiCount) {
  stdout.writeln('\n========================================================');
  stdout.writeln('🔎 Умный инспектор микрооптимизаций Tsundoku (C# & Flutter)');
  stdout.writeln('Режим: ${isFix ? '🛠️ AUTO-FIX (--fix)' : '🔍 CHECK-ONLY'}');
  stdout.writeln('========================================================\n');

  final ruleStats = <String, Map<String, Object?>>{};
  for (final f in ctx.findings) {
    final ruleId = f['ruleId']! as String;
    final stat = ruleStats.putIfAbsent(ruleId, () {
      return {'total': 0, 'fixed': 0, 'severity': f['severity']};
    });
    stat['total'] = (stat['total']! as int) + 1;
    if (f['fixed'] == true) {
      stat['fixed'] = (stat['fixed']! as int) + 1;
    }
  }

  stdout.writeln('📊 Сводка по проверенным правилам:');
  final rows = <List<String>>[];
  var idx = 0;
  ruleStats.forEach((rule, stat) {
    final severity = stat['severity']! as String;
    final total = stat['total']! as int;
    final fixed = stat['fixed']! as int;
    rows.add(<String>[
      '$idx',
      "'$rule'",
      severity == 'warning' ? "'⚠️ Warning'" : "'💡 Info'",
      '$total',
      '$fixed',
      '${total - fixed}',
    ]);
    idx++;
  });
  _printTable(
    <String>[
      '(idx)',
      'Правило',
      'Уровень',
      'Найдено',
      'Исправлено (--fix)',
      'Требует внимания',
    ],
    rows,
  );

  final totalFilesScanned = csCount + uiCount;
  final totalFindings = ctx.findings.length;
  final totalRemaining = totalFindings - ctx.totalFixed;

  stdout.writeln(
      '\n📁 Всего проверено файлов: $totalFilesScanned (C#: $csCount, Dart: $uiCount)');
  stdout.writeln('✨ Автоматически исправлено (--fix): ${ctx.totalFixed}');
  stdout.writeln('💡 Рекомендаций в отчете: $totalRemaining');
  stdout.writeln('📄 Полный отчет сохранен в: reports/code-smells.json\n');
}

/// Аналог console.table (Node-стиль): таблица с рамкой, строковые ячейки в
/// кавычках, выравнивание по ширине колонок.
void _printTable(List<String> headers, List<List<String>> rows) {
  const left = '│';
  const mid = '│';
  const right = '│';
  const hLeft = '┌';
  const hMid = '┬';
  const hRight = '┐';
  const rLeft = '├';
  const rMid = '┼';
  const rRight = '┤';
  const bLeft = '└';
  const bMid = '┴';
  const bRight = '┘';
  const dash = '─';

  final widths = List<int>.generate(headers.length, (c) {
    var w = headers[c].length;
    for (final row in rows) {
      if (row[c].length > w) w = row[c].length;
    }
    return w;
  });

  String border(String l, String m, String r) {
    final sb = StringBuffer(l);
    for (var c = 0; c < widths.length; c++) {
      sb.write(dash * (widths[c] + 2));
      sb.write(c == widths.length - 1 ? r : m);
    }
    return sb.toString();
  }

  String rowLine(List<String> cells) {
    final sb = StringBuffer(left);
    for (var c = 0; c < widths.length; c++) {
      final cell = c < cells.length ? cells[c] : '';
      sb.write(' ${cell.padRight(widths[c])} ');
      sb.write(c == widths.length - 1 ? right : mid);
    }
    return sb.toString();
  }

  stdout.writeln(border(hLeft, hMid, hRight));
  stdout.writeln(rowLine(headers));
  stdout.writeln(border(rLeft, rMid, rRight));
  for (final row in rows) {
    stdout.writeln(rowLine(row));
  }
  stdout.writeln(border(bLeft, bMid, bRight));
}
