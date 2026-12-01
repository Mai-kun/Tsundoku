/// Чистый парсер JSONC (JSON with Comments) на базе `dart:convert`.
///
/// Убирает `//` и `/* … */` комментарии (только вне строковых литералов —
/// `"http://127.0.0.1:2080"` остаётся нетронутым) и висячие запятые перед
/// `]`/`}`, затем разбирает результат через `jsonDecode`. Без внешних пакетов.
library;

import 'dart:convert';

/// Разбирает JSONC-текст в Dart-структуру или кидает [FormatException]
/// (из jsonDecode) на некорректном JSON.
dynamic parseJsonc(String raw) => jsonDecode(stripJsoncSyntax(raw));

/// Убирает комментарии и висячие запятые, сохраняя содержимое строк.
String stripJsoncSyntax(String raw) {
  final out = StringBuffer();
  var inString = false;
  var inLineComment = false;
  var inBlockComment = false;
  // Запятая, чья судьба решится следующим токеном: перед закрывающей скобкой
  // она висячая (исчезает), перед обычным токеном — обязана остаться.
  var pendingComma = false;
  var pendingSpace = false;

  void flushBeforeToken() {
    if (pendingComma) {
      out.write(', ');
      pendingComma = false;
    } else if (pendingSpace) {
      out.write(' ');
    }
    pendingSpace = false;
  }

  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    final next = i + 1 < raw.length ? raw[i + 1] : '';

    if (inLineComment) {
      if (ch == '\n' || ch == '\r') {
        inLineComment = false;
        out.write(ch);
      }
      continue;
    }
    if (inBlockComment) {
      if (ch == '*' && next == '/') {
        inBlockComment = false;
        i++;
        pendingSpace = true; // /* a */1 → 1 (нужен разделитель)
      }
      continue;
    }
    if (inString) {
      out.write(ch);
      if (ch == r'\') {
        if (next.isNotEmpty) {
          out.write(next);
          i++;
        }
        continue;
      }
      if (ch == '"') inString = false;
      continue;
    }

    if (ch == '"') {
      flushBeforeToken();
      inString = true;
      out.write(ch);
      continue;
    }
    if (ch == '/' && next == '/') {
      inLineComment = true;
      i++;
      continue;
    }
    if (ch == '/' && next == '*') {
      inBlockComment = true;
      i++;
      pendingSpace = true;
      continue;
    }
    if (ch == ',') {
      pendingComma = true;
      pendingSpace = false;
      continue;
    }
    if (_isWhitespace(ch)) {
      pendingSpace = true;
      continue;
    }
    if (ch == '}' || ch == ']') {
      // Висячая запятая перед закрывающей скобкой просто исчезает.
      pendingComma = false;
      pendingSpace = false;
      out.write(ch);
      continue;
    }
    flushBeforeToken();
    out.write(ch);
  }
  return out.toString();
}

bool _isWhitespace(String ch) =>
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r';
