/// Decodes JSONC with dart:convert. Comments and trailing commas are removed
/// outside strings, leaving text such as URLs intact.
library;

import 'dart:convert';

/// Decodes JSONC or throws [FormatException] for invalid JSON.
dynamic parseJsonc(String raw) => jsonDecode(stripJsoncSyntax(raw));

/// Removes comments and trailing commas without changing strings.
String stripJsoncSyntax(String raw) {
  final out = StringBuffer();
  var inString = false;
  var inLineComment = false;
  var inBlockComment = false;
  // Hold a comma until the next token determines whether to keep it.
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
        pendingSpace = true; // Prevent a removed comment from joining tokens.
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
      // Discard commas immediately before a closing bracket or brace.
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
