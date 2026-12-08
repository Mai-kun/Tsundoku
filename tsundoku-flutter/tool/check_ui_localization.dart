import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';

const _sourceDirectory = 'tsundoku-flutter/lib';
const _generatedDirectory = '$_sourceDirectory/shared/i18n/generated/';
final _cyrillic = RegExp(r'\p{Script=Cyrillic}', unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);
final _localeName = RegExp(
  r'\b_?(?:(?:is|use)(?:Ru|En|Russian|English)(?:Locale)?|ru|en|locale|localeName|lang|languageCode|languageTag|language)\b',
  caseSensitive: false,
);
final _localeCode = RegExp(r'^[a-z]{2}(?:[-_][A-Za-z]{2,4})?$');
final _hunk = RegExp(r'^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@');

typedef LocalizationIssue = ({int line, int lastLine, String message});

Future<void> main(List<String> args) async {
  if (args.length != 1 || !const {'--all', '--staged'}.contains(args.single)) {
    stderr.writeln(
      'Usage: dart tool/check_ui_localization.dart --all|--staged',
    );
    exitCode = 2;
    return;
  }

  try {
    final root = (await _git(['rev-parse', '--show-toplevel'])).trim();
    final staged = args.single == '--staged';
    final paths = (await _git(
      staged
          ? [
              'diff',
              '--cached',
              '--name-only',
              '--diff-filter=ACMR',
              '-z',
              '--',
              _sourceDirectory,
            ]
          : [
              'ls-files',
              '--cached',
              '--others',
              '--exclude-standard',
              '-z',
              '--',
              _sourceDirectory,
            ],
      root: root,
    )).split('\x00').where(_isDartSource).toSet().toList()..sort();
    var failures = 0;
    for (final path in paths) {
      final file = File('$root/$path');
      if (!staged && !await file.exists()) continue;
      final changedLines = staged ? await _stagedLines(root, path) : null;
      if (changedLines?.isEmpty ?? false) continue;

      final source = staged
          ? await _git(['show', ':$path'], root: root)
          : await file.readAsString();
      for (final issue in inspectLocalization(source)) {
        if (changedLines != null &&
            !changedLines.any(
              (line) => line >= issue.line && line <= issue.lastLine,
            )) {
          continue;
        }
        stderr.writeln('$path:${issue.line}: ${issue.message}');
        failures++;
      }
    }
    if (failures != 0) {
      stderr.writeln(
        '$failures localization violations. Put UI copy in lib/i18n.',
      );
      exitCode = 1;
    }
  } on Exception catch (error) {
    stderr.writeln('Localization check failed: $error');
    exitCode = 2;
  }
}

bool _isDartSource(String path) =>
    path.endsWith('.dart') && !path.startsWith(_generatedDirectory);

Future<Set<int>> _stagedLines(String root, String path) async {
  final diff = await _git([
    'diff',
    '--cached',
    '--no-ext-diff',
    '--no-color',
    '--unified=0',
    '--',
    path,
  ], root: root);
  final lines = <int>{};
  for (final line in const LineSplitter().convert(diff)) {
    final match = _hunk.firstMatch(line);
    if (match == null) continue;
    final start = int.parse(match[1]!);
    final count = int.parse(match[2] ?? '1');
    for (var index = start; index < start + count; index++) {
      lines.add(index);
    }
  }
  return lines;
}

Future<String> _git(List<String> args, {String? root}) async {
  final result = await Process.run(
    'git',
    args,
    workingDirectory: root,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  if (result.exitCode != 0) {
    throw ProcessException(
      'git',
      args,
      result.stderr as String,
      result.exitCode,
    );
  }
  return result.stdout as String;
}

List<LocalizationIssue> inspectLocalization(String source) {
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  final issues = <LocalizationIssue>{};
  final lines = const LineSplitter().convert(source);
  for (var index = 0; index < lines.length; index++) {
    if (_cyrillic.hasMatch(lines[index])) {
      final line = index + 1;
      issues.add((
        line: line,
        lastLine: line,
        message: 'Cyrillic in Dart source',
      ));
    }
  }
  parsed.unit.accept(_LocalizationVisitor(parsed.lineInfo, issues));
  return issues.toList()..sort((a, b) => a.line.compareTo(b.line));
}

class _LocalizationVisitor extends RecursiveAstVisitor<void> {
  _LocalizationVisitor(this.lines, this.issues);

  final LineInfo lines;
  final Set<LocalizationIssue> issues;

  void _report(AstNode source, String message, [AstNode? context]) {
    issues.add((
      line: lines.getLocation(context?.offset ?? source.offset).lineNumber,
      lastLine: lines.getLocation(source.end - 1).lineNumber,
      message: message,
    ));
  }

  void _checkDisplayText(Expression expression, AstNode context) {
    if (expression is ConditionalExpression) {
      _checkDisplayText(expression.thenExpression, context);
      _checkDisplayText(expression.elseExpression, context);
    } else if (expression is ParenthesizedExpression) {
      _checkDisplayText(expression.expression, context);
    } else if (expression is BinaryExpression &&
        expression.operator.lexeme == '+') {
      _checkDisplayText(expression.leftOperand, context);
      _checkDisplayText(expression.rightOperand, context);
    } else if (expression is MethodInvocation &&
        const {
          'toUpperCase',
          'toLowerCase',
          'trim',
        }.contains(expression.methodName.name) &&
        expression.target != null) {
      _checkDisplayText(expression.target!, context);
    } else if (expression is StringLiteral &&
        _literalText(expression).any(_letter.hasMatch)) {
      _report(expression, 'Hardcoded UI text', context);
    }
  }

  void _checkLocaleBranch(Expression expression, AstNode context) {
    if (expression is ParenthesizedExpression) {
      _checkLocaleBranch(expression.expression, context);
    } else if (expression is StringLiteral &&
        _literalText(expression).any(
          (part) => _letter.hasMatch(part) && !_localeCode.hasMatch(part),
        )) {
      _report(
        expression,
        'Language-specific literal in a locale branch',
        context,
      );
    }
  }

  Iterable<String> _literalText(StringLiteral literal) sync* {
    if (literal is AdjacentStrings) {
      for (final child in literal.strings) {
        yield* _literalText(child);
      }
    } else if (literal is StringInterpolation) {
      yield* literal.elements.whereType<InterpolationString>().map(
        (part) => part.value,
      );
    } else if (literal.stringValue case final String value) {
      yield value;
    }
  }

  void _checkCall(String name, ArgumentList arguments) {
    final first = arguments.arguments.firstOrNull;
    if (const {'Text', 'SelectableText'}.contains(name) &&
        first is Expression) {
      _checkDisplayText(first, arguments);
    }
    for (final argument in arguments.arguments.whereType<NamedArgument>()) {
      final argumentName = argument.name.lexeme;
      if (const {
            'placeholder',
            'labelText',
            'hintText',
            'tooltip',
            'semanticsLabel',
          }.contains(argumentName) ||
          (const {
                'Tooltip',
                'Semantics',
                'TextSpan',
                'ToastOptions',
                'TsundokuButton',
                'PopoverOption',
              }.contains(name) &&
              const {
                'text',
                'message',
                'label',
                'title',
                'description',
              }.contains(argumentName))) {
        _checkDisplayText(argument.argumentExpression, argument);
      }
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _checkCall(
      node.constructorName.type.toSource().split('.').last,
      node.argumentList,
    );
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _checkCall(node.methodName.name, node.argumentList);
    super.visitMethodInvocation(node);
  }

  @override
  void visitConditionalExpression(ConditionalExpression node) {
    if (_localeName.hasMatch(node.condition.toSource())) {
      _checkLocaleBranch(node.thenExpression, node);
      _checkLocaleBranch(node.elseExpression, node);
    }
    super.visitConditionalExpression(node);
  }

  @override
  void visitIfStatement(IfStatement node) {
    if (_localeName.hasMatch(node.expression.toSource())) {
      for (final branch in [node.thenStatement, node.elseStatement]) {
        final statements = branch is Block ? branch.statements : [branch];
        for (final statement in statements) {
          if (statement case ReturnStatement(
            expression: final Expression value,
          )) {
            _checkLocaleBranch(value, node);
          }
        }
      }
    }
    super.visitIfStatement(node);
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    if (_localeName.hasMatch(node.expression.toSource())) {
      for (final branch in node.cases) {
        _checkLocaleBranch(branch.expression, node);
      }
    }
    super.visitSwitchExpression(node);
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    if (_cyrillic.hasMatch(node.value) &&
        !_cyrillic.hasMatch(node.toSource())) {
      _report(node, 'Escaped Cyrillic in Dart source');
    }
    super.visitSimpleStringLiteral(node);
  }

  @override
  void visitInterpolationString(InterpolationString node) {
    if (_cyrillic.hasMatch(node.value) &&
        !_cyrillic.hasMatch(node.toSource())) {
      _report(node, 'Escaped Cyrillic in Dart source');
    }
    super.visitInterpolationString(node);
  }
}
