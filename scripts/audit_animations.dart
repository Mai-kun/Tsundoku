#!/usr/bin/env dart
/// scripts/audit_animations.dart
///
/// Diagnostic (read-only) auditor of UI animations for the tsundoku-flutter
/// frontend. Two levels:
///   A) Static analysis of every .dart file under tsundoku-flutter/lib/:
///      - 🔴 High priority:
///          · overlay-style widgets (modals, popovers, selects, dropdowns,
///            tooltips, lightboxes, drawers, sheets, toasts, menus, confirm
///            dialogs) and collapsible sections whose conditional widget
///            branches render without any Flutter animation (implicit
///            Animated* widgets, explicit *Transition widgets,
///            AnimationController-driven motion, route transitions);
///          · AnimationController lifecycle bugs: controller created but never
///            disposed in dispose(), missing vsync, controller created inside
///            build().
///      - 🟡 Medium priority: interactive surfaces (GestureDetector /
///        MouseRegion with visual state changes) without any animated
///        feedback; animation/scroll listeners that rebuild the whole widget
///        per frame; implicit animations without an explicit curve;
///        out-of-band transition durations; expensive BackdropFilter /
///        ShaderMask blurs; Hero widgets with dynamic or duplicate tags;
///        AnimatedBuilder-style chains without a child (full-subtree rebuild
///        per frame).
///      - 🟢 Exceptions: virtual-scroll internals (media-grid / media-card),
///        plain text fields, Material widgets with built-in motion, taps that
///        navigate (route transitions animate for free), purely technical
///        wrappers — counted but never reported.
///   B) With --runtime: additionally runs `flutter analyze` on
///      tsundoku-flutter and folds its diagnostics into the report (the
///      dependency-free analog of the old live-browser audit pass).
///
/// Output:
///   - Console summary (grouped by priority).
///   - tsundoku-flutter/ANIMATION_AUDIT.md — human-readable report.
///   - reports/animation-audit.json — machine-readable artifact.
///
/// The script never modifies application code. Usage:
///   dart run scripts/audit_animations.dart            # static audit only
///   dart run scripts/audit_animations.dart --runtime  # static + flutter analyze
library;

import 'dart:convert';
import 'dart:io';

/* ------------------------------------------------------------------ */
/* Paths                                                                */
/* ------------------------------------------------------------------ */

const String logPrefix = '[audit:animations]';

final String repoRoot = _detectRepoRoot();
final String flutterDir = _join(repoRoot, 'tsundoku-flutter');
final String libDir = _join(flutterDir, 'lib');
final String reportsDir = _join(repoRoot, 'reports');
final String jsonReportPath = _join(reportsDir, 'animation-audit.json');
final String mdReportPath = _join(flutterDir, 'ANIMATION_AUDIT.md');

/// Repo root: parent of the parent of this script file (scripts/audit_animations.dart),
/// validated against the expected layout; falls back to Directory.current.
String _detectRepoRoot() {
  String scriptRoot = '';
  try {
    final String scriptPath = File(Platform.script.toFilePath()).absolute.path;
    scriptRoot = File(scriptPath).parent.parent.path;
  } catch (_) {
    scriptRoot = '';
  }
  if (scriptRoot.isNotEmpty &&
      Directory(_join(scriptRoot, 'tsundoku-flutter', 'lib')).existsSync()) {
    return scriptRoot;
  }
  final String cwd = Directory.current.path;
  if (Directory(_join(cwd, 'tsundoku-flutter', 'lib')).existsSync()) {
    return cwd;
  }
  return scriptRoot.isNotEmpty ? scriptRoot : cwd;
}

String _join(String a, [String? b, String? c]) {
  String result = a;
  for (final String? part in [b, c]) {
    if (part == null || part.isEmpty) continue;
    if (result.isEmpty) {
      result = part;
    } else if (result.endsWith(Platform.pathSeparator) ||
        result.endsWith('/') ||
        result.endsWith('\\')) {
      result = '$result$part';
    } else {
      result = '$result${Platform.pathSeparator}$part';
    }
  }
  return result;
}

String _toSlash(String p) => p.replaceAll('\\', '/');

/// Relative path of [file] under [root] with forward slashes (report identity).
String _relFile(String root, String file) {
  final String r = _toSlash(root).toLowerCase();
  final String f = _toSlash(file);
  final String fr = _toSlash(file.toLowerCase());
  if (fr.startsWith('$r/')) return f.substring(r.length + 1);
  if (fr.startsWith(r)) return f.substring(r.length).replaceFirst('/', '');
  return _toSlash(file);
}

int _lineOf(String content, int index) {
  int line = 1;
  final int stop = index < content.length ? index : content.length;
  for (int i = 0; i < stop; i++) {
    if (content.codeUnitAt(i) == 0x0A) line++;
  }
  return line;
}

String _firstLine(String s) {
  final int idx = s.indexOf('\n');
  return idx == -1 ? s : s.substring(0, idx);
}

/* ------------------------------------------------------------------ */
/* CLI: supports --flag value and --flag=value, -h/--help               */
/* ------------------------------------------------------------------ */

class CliFlags {
  bool runtime = false;
  bool help = false;
}

bool _truthy(String v) =>
    v == 'true' || v == '1' || v == 'yes' || v == 'on' || v == 'y';

bool _falsy(String v) =>
    v == 'false' || v == '0' || v == 'no' || v == 'off' || v == 'n';

CliFlags parseArgs(List<String> args) {
  final CliFlags flags = CliFlags();
  for (int i = 0; i < args.length; i++) {
    final String a = args[i];
    if (a == '-h' || a == '--help') {
      flags.help = true;
      continue;
    }
    if (a.startsWith('--')) {
      final int eq = a.indexOf('=');
      final String name = eq == -1 ? a.substring(2) : a.substring(2, eq);
      String? value = eq == -1 ? null : a.substring(eq + 1);
      if (name == 'runtime') {
        if (value == null &&
            i + 1 < args.length &&
            (_truthy(args[i + 1]) || _falsy(args[i + 1]))) {
          value = args[i + 1];
          i++;
        }
        if (value == null) {
          flags.runtime = true;
        } else if (_truthy(value)) {
          flags.runtime = true;
        } else if (_falsy(value)) {
          flags.runtime = false;
        } else {
          stderr.writeln(
              '$logPrefix Неизвестное значение для --runtime: $value — трактуется как включено.');
          flags.runtime = true;
        }
        continue;
      }
      stderr.writeln(
          '$logPrefix Неизвестный флаг: --$name — проигнорирован.');
      continue;
    }
    if (a.startsWith('-') && a.length > 1) {
      stderr.writeln('$logPrefix Неизвестный флаг: $a — проигнорирован.');
      continue;
    }
    // Позиционные аргументы не используются — молча пропускаем (как в оригинале).
  }
  return flags;
}

void printUsage() {
  stdout.writeln(
      'scripts/audit_animations.dart — диагностический (read-only) аудит анимаций tsundoku-flutter.');
  stdout.writeln('');
  stdout.writeln('Использование:');
  stdout.writeln(
      '  dart run scripts/audit_animations.dart             # только статический аудит');
  stdout.writeln(
      '  dart run scripts/audit_animations.dart --runtime   # статический + flutter analyze');
  stdout.writeln(
      '  dart run scripts/audit_animations.dart -h|--help   # эта справка');
  stdout.writeln('');
  stdout.writeln('Флаги (поддерживаются формы --flag value и --flag=value):');
  stdout.writeln(
      '  --runtime    дополнительно выполнить `flutter analyze` по tsundoku-flutter');
  stdout.writeln('               и включить его диагностику в отчёт');
  stdout.writeln('  -h, --help   показать справку и выйти');
  stdout.writeln('');
  stdout.writeln('Выход: консольная сводка, tsundoku-flutter/ANIMATION_AUDIT.md,');
  stdout.writeln(
      '       reports/animation-audit.json (каталог reports/ создаётся при необходимости).');
  stdout.writeln('Код возврата: 0 — аудит выполнен (сами находки код возврата не меняют).');
}

/* ------------------------------------------------------------------ */
/* Source masking: comments & string bodies -> spaces, offsets kept     */
/* ------------------------------------------------------------------ */

bool _isIdentChar(String ch) {
  final int c = ch.codeUnitAt(0);
  return (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      (c >= 0x30 && c <= 0x39) ||
      c == 0x5F ||
      c == 0x24; // $ allowed in Dart identifiers
}

/// Returns a copy of [src] of exactly the same length where comments and
/// string-literal bodies are replaced with spaces (newlines preserved), so
/// regex scans see pure code while line numbers stay valid.
String maskSource(String src) {
  final StringBuffer sb = StringBuffer();
  // Frame kinds: 0 code, 1 line comment, 2 block comment, 3 string, 4 interpolation
  final List<int> kinds = <int>[0];
  final List<String> quotes = <String>[''];
  final List<bool> triples = <bool>[false];
  final List<bool> raws = <bool>[false];
  final List<int> interpDepth = <int>[0];

  void pushFrame(int kind, String quote, bool triple, bool raw, int depth) {
    kinds.add(kind);
    quotes.add(quote);
    triples.add(triple);
    raws.add(raw);
    interpDepth.add(depth);
  }

  void popFrame() {
    if (kinds.length > 1) {
      kinds.removeLast();
      quotes.removeLast();
      triples.removeLast();
      raws.removeLast();
      interpDepth.removeLast();
    }
  }

  final int n = src.length;
  int i = 0;
  while (i < n) {
    final int kind = kinds.last;
    final String ch = src[i];
    switch (kind) {
      case 0: // code
        if (ch == '/' && i + 1 < n && src[i + 1] == '/') {
          sb.write('  ');
          i += 2;
          pushFrame(1, '', false, false, 0);
        } else if (ch == '/' && i + 1 < n && src[i + 1] == '*') {
          sb.write('  ');
          i += 2;
          pushFrame(2, '', false, false, 0);
        } else if (ch == "'" || ch == '"') {
          final bool triple =
              i + 2 < n && src[i + 1] == ch && src[i + 2] == ch;
          final bool raw = i > 0 &&
              src[i - 1] == 'r' &&
              (i - 2 < 0 || !_isIdentChar(src[i - 2]));
          final int qlen = triple ? 3 : 1;
          sb.write(' ' * qlen);
          i += qlen;
          pushFrame(3, ch, triple, raw, 0);
        } else {
          sb.write(ch);
          i += 1;
        }
        break;
      case 1: // line comment
        if (ch == '\n') {
          sb.write('\n');
          i += 1;
          popFrame();
        } else {
          sb.write(' ');
          i += 1;
        }
        break;
      case 2: // block comment
        if (ch == '*' && i + 1 < n && src[i + 1] == '/') {
          sb.write('  ');
          i += 2;
          popFrame();
        } else if (ch == '\n') {
          sb.write('\n');
          i += 1;
        } else {
          sb.write(' ');
          i += 1;
        }
        break;
      case 3: // string literal
        final String q = quotes.last;
        final bool triple = triples.last;
        final bool raw = raws.last;
        if (!raw && ch == '\\' && i + 1 < n) {
          if (src[i + 1] == '\n') {
            sb.write(' \n');
          } else {
            sb.write('  ');
          }
          i += 2;
        } else if (ch == '\n') {
          sb.write('\n');
          i += 1;
        } else if (!raw && ch == r'$' && i + 1 < n && src[i + 1] == '{') {
          sb.write('  ');
          i += 2;
          pushFrame(4, '', false, false, 0);
        } else if (triple && i + 2 < n && src[i + 1] == q && src[i + 2] == q) {
          sb.write('   ');
          i += 3;
          popFrame();
        } else if (!triple && ch == q) {
          sb.write(' ');
          i += 1;
          popFrame();
        } else {
          sb.write(' ');
          i += 1;
        }
        break;
      case 4: // interpolation code inside a string
      default:
        if (ch == '{') {
          interpDepth[interpDepth.length - 1] =
              interpDepth[interpDepth.length - 1] + 1;
          sb.write(ch);
          i += 1;
        } else if (ch == '}') {
          sb.write(' ');
          i += 1;
          if (interpDepth.last == 0) {
            popFrame();
          } else {
            interpDepth[interpDepth.length - 1] =
                interpDepth[interpDepth.length - 1] - 1;
          }
        } else if (ch == '/' && i + 1 < n && src[i + 1] == '/') {
          sb.write('  ');
          i += 2;
          pushFrame(1, '', false, false, 0);
        } else if (ch == '/' && i + 1 < n && src[i + 1] == '*') {
          sb.write('  ');
          i += 2;
          pushFrame(2, '', false, false, 0);
        } else if (ch == "'" || ch == '"') {
          final bool triple =
              i + 2 < n && src[i + 1] == ch && src[i + 2] == ch;
          final int qlen = triple ? 3 : 1;
          sb.write(' ' * qlen);
          i += qlen;
          pushFrame(3, ch, triple, false, 0);
        } else {
          sb.write(ch);
          i += 1;
        }
        break;
    }
  }
  return sb.toString();
}

/* ------------------------------------------------------------------ */
/* Bracket scanning on masked source                                    */
/* ------------------------------------------------------------------ */

/// Index of the bracket matching the opener at [openIdx] ('(' / '{' / '['),
/// or -1.
int matchBracket(String s, int openIdx) {
  final String open = s[openIdx];
  final String close =
      open == '(' ? ')' : (open == '{' ? '}' : (open == '[' ? ']' : ''));
  if (close.isEmpty) return -1;
  int depth = 0;
  for (int i = openIdx; i < s.length; i++) {
    final String ch = s[i];
    if (ch == '(' || ch == '{' || ch == '[') {
      depth++;
    } else if (ch == ')' || ch == '}' || ch == ']') {
      depth--;
      if (depth == 0 && ch == close) return i;
    }
  }
  return -1;
}

/// End (exclusive) of a braced-less statement/collection body starting at
/// [start]: first `,` `;` `]` `)` `}` at bracket depth 0.
int _unbracedBodyEnd(String s, int start) {
  int depth = 0;
  final int limit = start + 8000 < s.length ? start + 8000 : s.length;
  for (int i = start; i < limit; i++) {
    final String ch = s[i];
    if (ch == '(' || ch == '{' || ch == '[') {
      depth++;
    } else if (ch == ')' || ch == '}' || ch == ']') {
      if (depth == 0) return i;
      depth--;
    } else if (ch == ',' || ch == ';') {
      if (depth == 0) return i;
    }
  }
  return limit;
}

/// Index of the `:` that closes a ternary whose `?` is at [qIdx], or -1.
int _ternaryColon(String s, int qIdx) {
  int depth = 0;
  final int limit = qIdx + 25000 < s.length ? qIdx + 25000 : s.length;
  for (int j = qIdx + 1; j < limit; j++) {
    final String ch = s[j];
    if (ch == '(' || ch == '[' || ch == '{') {
      depth++;
    } else if (ch == ')' || ch == ']' || ch == '}') {
      if (depth > 0) depth--;
    } else if (ch == '?') {
      if (j + 1 < limit && s[j + 1] == '?') {
        j++; // `??` operator, not a ternary nest
      } else if (depth == 0) {
        depth++;
      }
    } else if (ch == ':' && depth == 0) {
      if (j + 1 < limit && (s[j + 1] == ':' || s[j + 1] == '.')) continue;
      if (j > 0 && s[j - 1] == ':') continue;
      return j;
    }
  }
  return -1;
}

/// Display text of the condition preceding a ternary `?` at [qIdx].
String _ternaryCondition(String s, int qIdx) {
  final int from = qIdx - 160 < 0 ? 0 : qIdx - 160;
  final String chunk = s.substring(from, qIdx);
  int cut = -1;
  for (int j = chunk.length - 1; j >= 0; j--) {
    final String ch = chunk[j];
    if (ch == ',' || ch == ';' || ch == '{' || ch == '}' || ch == '(' ||
        ch == ')' || ch == '[' || ch == ']' || ch == ':') {
      cut = j;
      break;
    }
  }
  String cond = (cut == -1 ? chunk : chunk.substring(cut + 1)).trim();
  if (cond.isEmpty) {
    // Fallback: last chunk of the raw text before `?` (e.g. `(a == b) ? …`).
    final String raw = _collapse(chunk);
    cond = raw.length <= 40 ? raw : raw.substring(raw.length - 40);
  }
  return cond;
}

class WidgetBranch {
  final int start; // index of `if` keyword or `?`
  final int end; // exclusive end of the branch extent
  final String cond; // condition text (masked source — for RE matching)
  final String body; // branch body (masked source — for RE matching)
  final String displayCond; // condition text (original source — for report)
  final String displayBody; // branch body (original source — for report)
  final bool isTernary;
  const WidgetBranch(this.start, this.end, this.cond, this.body,
      this.displayCond, this.displayBody, this.isTernary);
}

/// Finds conditional widget branches: collection-ifs, statement ifs with
/// widget returns and widget ternaries. Nested extents are deduplicated to
/// the outermost one (same semantics as the original web UI {#if} scanner).
/// RE matching runs on [masked]; report strings are taken from [content]
/// (offsets are identical between the two).
List<WidgetBranch> findConditionalBranches(String masked, String content) {
  final List<WidgetBranch> raw = <WidgetBranch>[];

  final RegExp ifRe = RegExp(r'\bif\s*\(');
  for (final RegExpMatch m in ifRe.allMatches(masked)) {
    final int open = m.end - 1;
    final int close = matchBracket(masked, open);
    if (close == -1) continue;
    final String cond = masked.substring(open + 1, close).trim();
    int j = close + 1;
    while (j < masked.length && (masked[j] == ' ' || masked[j] == '\t' || masked[j] == '\n' || masked[j] == '\r')) {
      j++;
    }
    if (j >= masked.length) continue;
    int bodyStart;
    int bodyEnd;
    if (masked[j] == '{') {
      bodyStart = j + 1;
      final int closeBrace = matchBracket(masked, j);
      if (closeBrace == -1) continue;
      bodyEnd = closeBrace;
    } else {
      bodyStart = j;
      bodyEnd = _unbracedBodyEnd(masked, j);
    }
    if (bodyEnd <= bodyStart) continue;
    raw.add(WidgetBranch(
        m.start,
        bodyEnd,
        cond,
        masked.substring(bodyStart, bodyEnd),
        content.substring(open + 1, close).trim(),
        content.substring(bodyStart, bodyEnd),
        false));
  }

  // Widget ternaries: `?` followed by a widget constructor, closed by a
  // top-level `:`.
  final RegExp qRe = RegExp(r'\?');
  for (final RegExpMatch m in qRe.allMatches(masked)) {
    final int i = m.start;
    if (i == 0) continue;
    final String prev = masked[i - 1];
    if (prev == '?' || prev == '.' || prev == r'$') continue;
    if (i + 1 < masked.length && (masked[i + 1] == '?' || masked[i + 1] == '.')) {
      continue;
    }
    int j = i + 1;
    while (j < masked.length &&
        (masked[j] == ' ' || masked[j] == '\t' || masked[j] == '\n' || masked[j] == '\r')) {
      j++;
    }
    if (j >= masked.length) continue;
    int tokenStart = j;
    int k = j;
    while (k < masked.length && _isIdentChar(masked[k])) {
      k++;
    }
    if (k == tokenStart) continue;
    final String token = masked.substring(tokenStart, k);
    if (token == 'const' || token == 'final') {
      while (k < masked.length &&
          (masked[k] == ' ' || masked[k] == '\t' || masked[k] == '\n' || masked[k] == '\r')) {
        k++;
      }
      tokenStart = k;
      final int k2 = k;
      while (k < masked.length && _isIdentChar(masked[k])) {
        k++;
      }
      if (k == tokenStart || k2 >= masked.length || !_isUpper(masked[k2])) {
        continue;
      }
    } else if (!_isUpper(masked[tokenStart])) {
      continue;
    }
    final int colon = _ternaryColon(masked, i);
    if (colon == -1) continue;
    final String thenBranch = masked.substring(i + 1, colon);
    if (!widgetCtorRe.hasMatch(thenBranch)) continue;
    raw.add(WidgetBranch(
        i,
        colon,
        _ternaryCondition(masked, i),
        thenBranch,
        _ternaryCondition(content, i),
        content.substring(i + 1, colon),
        true));
  }

  // Dedupe nested extents: keep the outermost branch that contains the rest.
  raw.sort((a, b) => a.start.compareTo(b.start));
  final List<WidgetBranch> kept = <WidgetBranch>[];
  for (final WidgetBranch b in raw) {
    final bool nested = kept.any((k) => b.start > k.start && b.end < k.end);
    if (!nested) kept.add(b);
  }
  return kept;
}

bool _isUpper(String ch) {
  final int c = ch.codeUnitAt(0);
  return c >= 0x41 && c <= 0x5A;
}

/* ------------------------------------------------------------------ */
/* Token tables                                                         */
/* ------------------------------------------------------------------ */

/// Anything in this RE counts as "this code animates": implicit animated
/// widgets, explicit transitions, controllers, route builders, Hero flights,
/// progress-driven fills (widthFactor/heightFactor binding).
final RegExp animTokenRe = RegExp(
    r'Animated[A-Z]\w*|(Fade|Slide|Scale|Size|Rotation|Positioned|DecoratedBox|DefaultTextStyle|PhysicalModel)Transition|TweenAnimationBuilder|CurvedAnimation|CurveTween|AnimationController|addStatusListener|transitionBuilder|transitionsBuilder|showGeneralDialog|showModalBottomSheet|showDialog\b|showMenu\b|PageRouteBuilder|\bHero\b|\bAnimation<|\bwidthFactor\b|\bheightFactor\b');

/// Implicitly animated widgets (have a `duration:` and optionally `curve:`).
final RegExp implicitAnimWidgetRe = RegExp(
    r'\b(AnimatedContainer|AnimatedOpacity|AnimatedScale|AnimatedSize|AnimatedSlide|AnimatedPositioned|AnimatedFractionallySizedBox|AnimatedDefaultTextStyle|AnimatedPadding|AnimatedAlign|AnimatedPhysicalModel|AnimatedTheme)\s*\(');

/// Explicit per-frame transition widgets.
final RegExp transitionWidgetRe =
    RegExp(r'\b(Fade|Slide|Scale|Size|Rotation|Positioned|DecoratedBox|DefaultTextStyle|PhysicalModel)Transition\s*\(');

/// Widgets with framework-built-in motion (ripple, splash, selection…).
final RegExp builtInMotionRe = RegExp(
    r'\b(TextButton|IconButton|ElevatedButton|OutlinedButton|FilledButton|ListTile|PopupMenuButton|DropdownButton|DropdownMenuItem|MenuItemButton|SegmentedButton|Chip|ActionChip|InputChip|ChoiceChip|FilterChip|FloatingActionButton|InkWell|InkResponse|ToggleButtons|Switch|SwitchListTile|Checkbox|CheckboxListTile|Radio|RadioListTile|Slider|RangeSlider|ChipTheme|NavigationBar|BottomNavigationBar|TabBar)\b');

/// Text input surfaces — no tap animation expected.
final RegExp textFieldRe =
    RegExp(r'\b(TextField|TextFormField|EditableText|SearchBar|CupertinoTextField|Autocomplete|RawAutocomplete)\s*\(');

/// Tap handlers that trigger navigation — routes animate themselves.
final RegExp routeNavRe = RegExp(
    r'\b(showDialog|showModalBottomSheet|showGeneralDialog|showMenu|showCupertinoModalPopup|Navigator|GoRouter|GoRouterHelper|context\.go|context\.push|context\.pop|\.push\b|\.pop\b|\.pushReplacement\b)\(');

/// Overlay-ish file names — the same rule as the web UI overlay scan.
final RegExp overlayFileRe = RegExp(
    r'(Modal|Popover|Select|ContextMenu|Tooltip|Lightbox|Dropdown|Drawer|Sheet|Toast|Menu|Message|Prompt|Confirm|Dialog)',
    caseSensitive: false);

/// Conditions that drive collapsible sections (accordions).
final RegExp collapseStateRe = RegExp(r'(expand|collaps)', caseSensitive: false);

/// Virtual-scroll internals — green-zone exception (same names as the web UI).
final RegExp virtualZoneRe =
    RegExp(r'(media-grid|media-card|MediaCard|VirtualGrid|virtual_grid|virtualGrid)');

/// Constructors that carry no visible content of their own.
const Set<String> _technicalCtors = <String>{
  'SizedBox', 'Spacer', 'Container', 'Offstage', 'IgnorePointer',
  'AbsorbPointer', 'Placeholder', 'Visibility', 'Opacity', 'TickingOpacity',
  // Технические обёртки (аналог svg-хендлов/слотов из аудита веб-UI):
  'GestureDetector', 'MouseRegion', 'Listener', 'RawGestureDetector',
  'CustomPaint', 'Positioned', 'Expanded', 'Flexible', 'IntrinsicHeight',
  'IntrinsicWidth',
};

/// Value/config types that are not widgets (never make a branch "visible").
const Set<String> _valueTypeCtors = <String>{
  'Duration', 'EdgeInsets', 'TextStyle', 'BoxDecoration', 'Color', 'Curve',
  'Curves', 'Offset', 'Size', 'Rect', 'Border', 'BorderRadius', 'Gradient',
  'InputDecoration', 'ButtonStyle', 'TextTheme', 'BoxShadow', 'IconData',
  'TextAlign', 'MainAxisAlignment', 'CrossAxisAlignment', 'BoxShape',
  'EdgeInsetsGeometry', 'ShapeBorder', 'OutlinedBorder', 'Radius',
  // Не-виджетные классы, которые часто встречаются в ветках:
  'RegExp', 'TextEditingController', 'FocusNode', 'ScrollController',
  'PageController', 'TabController', 'AnimationController', 'MediaQuery',
  'BoxConstraints', 'Future', 'DateTime',
};

/// Branch renders the overlay in a hidden state (isOpen:false и т.п.) —
/// аналогично role="presentation"-обёрткам в аудите веб-UI.
final RegExp hiddenBranchRe = RegExp(
    r'\b(isOpen|visible|shown|displayed)\s*:\s*false\b|\boffstage\s*:\s*true\b');

/// Листовые атомы: ветка из одних спиннеров/текста/иконок — смена статуса,
/// а не появление поверхности (не репортим).
const Set<String> _leafAtomCtors = <String>{
  'Text', 'RichText', 'SelectableText', 'Icon', 'CircularProgressIndicator',
  'LinearProgressIndicator', 'TextSpan', 'WidgetSpan', 'Divider',
  'ImageIcon', 'Placeholder',
};

/// Чистые layout-контейнеры: перестройка компоновки без стилизации — не
/// «появление поверхности».
const Set<String> _layoutOnlyCtors = <String>{
  'Column', 'Row', 'Stack', 'Flexible', 'Expanded', 'Center', 'Align',
  'Wrap', 'FittedBox', 'ConstrainedBox', 'SingleChildScrollView', 'ListView',
  'GridView', 'CustomScrollView',
};

/// Признаки визуальной стилизации ветки (спасают её от layout-only пропуска).
final RegExp _styledBranchRe = RegExp(
    r'decoration\s*:|BoxShadow|borderRadius|withAlpha|withValues|opacity|Opacity');

final RegExp widgetCtorRe = RegExp(r'\b([A-Z][A-Za-z0-9_]*)\s*\(');
final RegExp classNameRe = RegExp(r'\bclass\s+([A-Za-z_]\w*)');
final RegExp durationRe = RegExp(r'Duration\s*\(([^)]{0,120})\)');
final RegExp durationZeroRe =
    RegExp(r'\bduration\s*:\s*Duration\.zero\b');
final RegExp setStateRe = RegExp(r'\bsetState\s*\(');
final RegExp curveParamRe = RegExp(r'\bcurve\s*:');
final RegExp curvesUsageRe = RegExp(r'\bCurves\.\w+');
final RegExp childParamRe = RegExp(r'\bchild\s*:');
final RegExp hoverCallbackRe = RegExp(
    r'\b(onEnter|onExit|onHover|onTapDown|onTapUp|onTapCancel|onLongPress\w*|onDoubleTap\w*|onSecondaryTap\w*|onPanStart|onPanDown|onScaleStart|onForcePress\w*)\s*:');

/// Classes whose file contains at least one animation token are assumed to
/// render animated content (analog of the old knownAnimatedClasses set).
final Set<String> knownAnimatedClasses = <String>{};

/* ------------------------------------------------------------------ */
/* Helpers over findings                                                */
/* ------------------------------------------------------------------ */

String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

Set<String> widgetCtorNames(String body) {
  return widgetCtorRe
      .allMatches(body)
      .map((m) => m.group(1)!)
      .toSet();
}

/// Visible widget constructors in a branch body (value types filtered out).
Set<String> visibleCtorNames(String body) {
  final Set<String> names = widgetCtorNames(body);
  return names
      .where((n) => !_valueTypeCtors.contains(n) && !_technicalCtors.contains(n))
      .toSet();
}

/// Extracts a human label from the ORIGINAL (unmasked) window: semantic
/// labels first, then Text literals, then any short quoted string.
String extractLabel(String originalWindow) {
  final RegExp labelRe = RegExp(
      "(?:tooltip|label|semanticLabel|title|message|hintText|helperText|labelText|headline|description)\\s*:\\s*(['\\\"])([^'\\\"]{1,60})");
  final RegExpMatch? lm = labelRe.firstMatch(originalWindow);
  if (lm != null) return lm.group(2)!.trim();
  final RegExp textRe = RegExp("\\bText\\(\\s*(['\\\"])([^'\\\"]{1,60})");
  final RegExpMatch? tm = textRe.firstMatch(originalWindow);
  if (tm != null) return tm.group(2)!.trim();
  final RegExp anyStrRe = RegExp("['\\\"]([^'\\\"\\n]{2,60})['\\\"]");
  final RegExpMatch? am = anyStrRe.firstMatch(originalWindow);
  if (am != null) return am.group(1)!.trim();
  return '(без текста)';
}

int parseDurationMs(String durArgs) {
  int ms = 0;
  // \b обязателен: 'seconds' входит в подстроку 'milliseconds'.
  final RegExp msRe = RegExp(r'\bmilliseconds\s*:\s*(\d+)');
  final RegExp secRe = RegExp(r'\bseconds\s*:\s*(\d+)');
  final RegExp minRe = RegExp(r'\bminutes\s*:\s*(\d+)');
  final RegExpMatch? m1 = msRe.firstMatch(durArgs);
  if (m1 != null) ms += int.parse(m1.group(1)!);
  final RegExpMatch? m2 = secRe.firstMatch(durArgs);
  if (m2 != null) ms += int.parse(m2.group(1)!) * 1000;
  final RegExpMatch? m3 = minRe.firstMatch(durArgs);
  if (m3 != null) ms += int.parse(m3.group(1)!) * 60000;
  return ms;
}

/* ------------------------------------------------------------------ */
/* Part A — static analysis                                             */
/* ------------------------------------------------------------------ */

/// Lightweight extent of a `class … { … }` declaration.
class ClassExtent {
  final String name;
  final int start;
  final int end;
  const ClassExtent(this.name, this.start, this.end);
}

List<ClassExtent> findClassExtents(String masked) {
  final List<ClassExtent> out = <ClassExtent>[];
  for (final RegExpMatch m in classNameRe.allMatches(masked)) {
    final int open = masked.indexOf('{', m.end);
    if (open == -1) continue;
    if (masked.substring(m.end, open).contains(';')) continue;
    final int close = matchBracket(masked, open);
    if (close == -1) continue;
    out.add(ClassExtent(m.group(1)!, m.start, close + 1));
  }
  return out;
}

/// Extent of a `build(BuildContext …) { … }` method body.
class BuildExtent {
  final int start;
  final int end;
  const BuildExtent(this.start, this.end);
}

List<BuildExtent> findBuildExtents(String masked) {
  final List<BuildExtent> out = <BuildExtent>[];
  final RegExp buildRe = RegExp(r'\bbuild\s*\(\s*BuildContext');
  for (final RegExpMatch m in buildRe.allMatches(masked)) {
    final int open = masked.indexOf('(', m.start);
    if (open == -1) continue;
    final int close = matchBracket(masked, open);
    if (close == -1) continue;
    int j = close + 1;
    while (j < masked.length &&
        (masked[j] == ' ' || masked[j] == '\t' || masked[j] == '\n' || masked[j] == '\r')) {
      j++;
    }
    if (j >= masked.length || masked[j] != '{') continue;
    final int bodyEnd = matchBracket(masked, j);
    if (bodyEnd == -1) continue;
    out.add(BuildExtent(m.start, bodyEnd + 1));
  }
  return out;
}

Map<String, dynamic> auditStatic() {
  final List<String> files = walkDartFiles(libDir);
  final List<Map<String, dynamic>> high = <Map<String, dynamic>>[];
  final List<Map<String, dynamic>> medium = <Map<String, dynamic>>[];
  final Map<String, int> excluded = <String, int>{
    'virtualScrollInternals': 0,
    'textFields': 0,
    'technical': 0,
    'leafContent': 0,
    'layoutOnly': 0,
    'builtInMotion': 0,
    'routeNavigation': 0,
    'noStateChange': 0,
  };
  final Map<String, int> stats = <String, int>{
    'files': files.length,
    'generatedFiles': countGeneratedFiles(libDir),
    'overlayFiles': 0,
    'conditionalBranches': 0,
    'interactiveWidgets': 0,
    'animatedInteractiveWidgets': 0,
    'animationControllers': 0,
    'implicitAnimatedWidgets': 0,
    'explicitTransitions': 0,
    'curveUsages': 0,
    'heroWidgets': 0,
    'blurFilters': 0,
  };

  // Pass 1: mask every file, collect known-animated class names.
  final Map<String, List<String>> perFile = <String, List<String>>{};
  for (final String file in files) {
    final String content;
    try {
      content = File(file).readAsStringSync();
    } catch (_) {
      continue;
    }
    final String masked = maskSource(content);
    if (animTokenRe.hasMatch(masked)) {
      for (final RegExpMatch m in classNameRe.allMatches(masked)) {
        knownAnimatedClasses.add(m.group(1)!);
      }
    }
    perFile[file] = <String>[content, masked];
  }

  // Pass 2: checks.
  for (final String file in files) {
    final List<String>? pair = perFile[file];
    if (pair == null) continue;
    final String content = pair[0];
    final String masked = pair[1];
    final String rel = _relFile(libDir, file);
    final String base = _toSlash(file).split('/').last;
    final bool isOverlayFile =
        overlayFileRe.hasMatch(base) || _toSlash(rel).startsWith('shared/ui/');
    if (isOverlayFile) stats['overlayFiles'] = stats['overlayFiles']! + 1;
    final bool isVirtualZone = virtualZoneRe.hasMatch(rel);

    stats['implicitAnimatedWidgets'] = stats['implicitAnimatedWidgets']! +
        implicitAnimWidgetRe.allMatches(masked).length;
    stats['explicitTransitions'] =
        stats['explicitTransitions']! + transitionWidgetRe.allMatches(masked).length;
    stats['curveUsages'] = stats['curveUsages']! + curvesUsageRe.allMatches(masked).length;
    stats['heroWidgets'] =
        stats['heroWidgets']! + RegExp(r'\bHero\s*\(').allMatches(masked).length;
    stats['blurFilters'] = stats['blurFilters']! +
        RegExp(r'\b(BackdropFilter|ShaderMask|ImageFiltered)\s*\(|ImageFilter\.blur')
            .allMatches(masked)
            .length;
    stats['animationControllers'] = stats['animationControllers']! +
        RegExp(r'\bAnimationController\s*\(').allMatches(masked).length;

    /* --- 🔴 conditional branches without animation (overlays/accordions) --- */
    final List<WidgetBranch> branches = findConditionalBranches(masked, content);
    stats['conditionalBranches'] = stats['conditionalBranches']! + branches.length;
    for (final WidgetBranch b in branches) {
      final bool isCollapsible = collapseStateRe.hasMatch(b.cond);
      if (!isOverlayFile && !isCollapsible) continue;
      final String body = b.body;
      if (hiddenBranchRe.hasMatch(body)) continue; // ветка рендерит скрытое
      if (_collapse(body).length < 60) continue; // technical wrappers
      final Set<String> allCtors = widgetCtorNames(body);
      final Set<String> visibles = visibleCtorNames(body);
      if (visibles.isEmpty) {
        if (allCtors.isNotEmpty && allCtors.every(_technicalCtors.contains)) {
          excluded['technical'] = excluded['technical']! + 1;
        }
        continue;
      }
      if (visibles.every(_technicalCtors.contains)) {
        excluded['technical'] = excluded['technical']! + 1;
        continue;
      }
      // Листовой контент: спиннеры/текст/иконки — смена статуса, не поверхность.
      if (visibles.every(_leafAtomCtors.contains)) {
        excluded['leafContent'] = excluded['leafContent']! + 1;
        continue;
      }
      // Чистая перестройка компоновки (layout-тернарники) без стилизации.
      if (visibles.every((c) =>
              _layoutOnlyCtors.contains(c) || _leafAtomCtors.contains(c)) &&
          !_styledBranchRe.hasMatch(body)) {
        excluded['layoutOnly'] = excluded['layoutOnly']! + 1;
        continue;
      }
      // Только «панельные» ветки: поддерево с child:/children: (аналог
      // mounted-компонента в веб-версии); листья Text/Icon — не поверхности.
      if (!RegExp(r'\b(child|children)\s*:').hasMatch(body)) continue;
      final bool animated = animTokenRe.hasMatch(body) ||
          visibles.any(knownAnimatedClasses.contains) ||
          routeNavRe.hasMatch(body);
      if (animated) continue;
      final String cond = _collapse(b.displayCond).substringSafe(90);
      final String snippet = _collapse(b.displayBody)
          .replaceAll(RegExp(r'[{}]'), '')
          .replaceAll('const', '')
          .trim()
          .substringSafe(70);
      final String message = isOverlayFile
          ? 'Условная ветка «$cond» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder.'
          : 'Секция «$cond» раскрывается без анимации — добавьте AnimatedSize/AnimatedCrossFade/SizeTransition.';
      high.add(<String, dynamic>{
        'file': rel,
        'line': _lineOf(masked, b.start),
        'severity': 'high',
        'kind': isOverlayFile ? 'overlay' : 'collapse',
        'message': message,
        'cond': cond,
        'snippet': snippet,
      });
    }

    /* --- 🔴 AnimationController lifecycle (dispose / vsync / build) --- */
    for (final ClassExtent cls in findClassExtents(masked)) {
      final String body = masked.substring(cls.start, cls.end);
      final Set<String> controllerNames = <String>{};
      final Map<String, int> nameLines = <String, int>{};
      final Map<String, int> namePositions = <String, int>{};
      for (final RegExpMatch m in RegExp(r'\bAnimationController\s*\??\s+([A-Za-z_]\w*)')
          .allMatches(body)) {
        final String name = m.group(1)!;
        if (name == 'AnimationController') continue;
        controllerNames.add(name);
        nameLines[name] = _lineOf(masked, cls.start + m.start);
        namePositions.putIfAbsent(name, () => m.end);
      }
      for (final RegExpMatch m
          in RegExp(r'\b([A-Za-z_]\w*)\s*=\s*AnimationController\b').allMatches(body)) {
        final String name = m.group(1)!;
        controllerNames.add(name);
        nameLines.putIfAbsent(
            name, () => _lineOf(masked, cls.start + m.start));
        namePositions.putIfAbsent(name, () => m.end);
      }
      if (controllerNames.isEmpty) continue;

      int? disposeStart;
      int? disposeEnd;
      final RegExp disposeRe = RegExp(r'\bvoid\s+dispose\s*\(\s*\)\s*\{');
      final RegExpMatch? dm = disposeRe.firstMatch(body);
      if (dm != null) {
        final int open = body.indexOf('{', dm.start);
        final int close = matchBracket(body, open);
        if (close != -1) {
          disposeStart = dm.start;
          disposeEnd = close;
        }
      }

      final RegExp ctrlCallRe = RegExp(r'\bAnimationController\s*\(');
      for (final String name in controllerNames) {
        // Missing vsync: this controller's AnimationController( call window
        // without `vsync`.
        final int? declIdx = namePositions[name];
        RegExpMatch? call;
        if (declIdx != null) {
          for (final RegExpMatch c in ctrlCallRe.allMatches(body)) {
            if (c.start >= declIdx) {
              call = c;
              break;
            }
          }
        }
        if (call != null) {
          final int open = body.indexOf('(', call.start);
          final int close = matchBracket(body, open);
          if (close != -1) {
            final String window = body.substring(open, close + 1);
            if (!window.contains('vsync')) {
              high.add(<String, dynamic>{
                'file': rel,
                'line': _lineOf(masked, cls.start + call.start),
                'severity': 'high',
                'kind': 'controller-no-vsync',
                'message':
                    'AnimationController «$name» без vsync — тики планируются без TickerProvider; добавьте SingleTickerProviderStateMixin и vsync: this.',
              });
            }
          }
        }
        // Missing dispose.
        final bool disposed = disposeStart != null &&
            RegExp('\\b${RegExp.escape(name)}\\b')
                .hasMatch(body.substring(disposeStart, disposeEnd));
        if (!disposed) {
          high.add(<String, dynamic>{
            'file': rel,
            'line': nameLines[name] ?? _lineOf(masked, cls.start),
            'severity': 'high',
            'kind': 'controller-no-dispose',
            'message':
                'AnimationController «$name» создаётся, но не освобождается в dispose() — утечка Ticker/ресурсов.',
          });
        }
      }
    }

    // Controller created inside build() — recreated every rebuild.
    for (final BuildExtent bld in findBuildExtents(masked)) {
      final RegExpMatch? cm =
          RegExp(r'\bAnimationController\s*\(').firstMatch(masked.substring(bld.start, bld.end));
      if (cm != null) {
        high.add(<String, dynamic>{
          'file': rel,
          'line': _lineOf(masked, bld.start + cm.start),
          'severity': 'high',
          'kind': 'controller-in-build',
          'message':
              'AnimationController создаётся внутри build() — контроллер пересоздаётся при каждой перестройке, старые экземпляры теряются; перенесите в initState/поле состояния.',
        });
      }
    }

    /* --- 🟡 interactive surfaces without animated feedback --- */
    final RegExp pressRe = RegExp(r'\b(GestureDetector|MouseRegion)\s*\(');
    final List<_Pressable> pressables = <_Pressable>[];
    for (final RegExpMatch m in pressRe.allMatches(masked)) {
      final int open = m.end - 1;
      final int close = matchBracket(masked, open);
      if (close == -1) continue;
      pressables.add(_Pressable(m.group(1)!, m.start, close + 1));
    }
    // GestureDetector nested inside a MouseRegion window is the same surface.
    final List<_Pressable> deduped = <_Pressable>[];
    for (final _Pressable p in pressables) {
      final bool insideMouseRegion = p.name == 'GestureDetector' &&
          pressables.any((o) =>
              o.name == 'MouseRegion' &&
              o != p &&
              p.start > o.start &&
              p.end < o.end);
      if (!insideMouseRegion) deduped.add(p);
    }
    for (final _Pressable p in deduped) {
      final String window = masked.substring(p.start, p.end);
      final bool interactive = RegExp(
              r'\b(onTap|onTapDown|onTapUp|onTapCancel|onEnter|onExit|onHover|onLongPress|onDoubleTap|onSecondaryTap|onPanDown|onForcePress|onPressed)\w*\s*:')
          .hasMatch(window);
      if (!interactive) continue;
      if (textFieldRe.hasMatch(window)) {
        excluded['textFields'] = excluded['textFields']! + 1;
        continue;
      }
      if (animTokenRe.hasMatch(window)) {
        stats['interactiveWidgets'] = stats['interactiveWidgets']! + 1;
        stats['animatedInteractiveWidgets'] =
            stats['animatedInteractiveWidgets']! + 1;
        continue;
      }
      if (builtInMotionRe.hasMatch(window)) {
        excluded['builtInMotion'] = excluded['builtInMotion']! + 1;
        continue;
      }
      stats['interactiveWidgets'] = stats['interactiveWidgets']! + 1;
      if (isVirtualZone) {
        excluded['virtualScrollInternals'] = excluded['virtualScrollInternals']! + 1;
        continue; // 🟢 exception: virtual-scroll internals
      }
      if (routeNavRe.hasMatch(window)) {
        excluded['routeNavigation'] = excluded['routeNavigation']! + 1;
        continue; // 🟢 exception: route transitions animate for free
      }
      // 🟢 exception: no setState in handlers — visual state never changes.
      if (!setStateRe.hasMatch(window)) {
        excluded['noStateChange'] = excluded['noStateChange']! + 1;
        continue;
      }
      final String label = extractLabel(content.substring(p.start, p.end));
      if (label == '(без текста)') {
        excluded['technical'] = excluded['technical']! + 1;
        continue; // purely technical wrapper without label
      }
      final RegExpMatch? trigger = hoverCallbackRe.firstMatch(window);
      final String triggerName = trigger?.group(1) ?? 'onTap';
      medium.add(<String, dynamic>{
        'file': rel,
        'line': _lineOf(masked, p.start),
        'severity': 'medium',
        'kind': 'pressable-no-motion',
        'widget': p.name,
        'label': label,
        'trigger': triggerName,
        'message':
            '$triggerName меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).',
      });
    }

    /* --- 🟡 implicit animations without an explicit curve --- */
    for (final RegExpMatch m in implicitAnimWidgetRe.allMatches(masked)) {
      final String widget = m.group(1)!;
      final int open = m.end - 1;
      final int close = matchBracket(masked, open);
      if (close == -1) continue;
      final String window = masked.substring(m.start, close + 1);
      if (curveParamRe.hasMatch(window)) continue;
      medium.add(<String, dynamic>{
        'file': rel,
        'line': _lineOf(masked, m.start),
        'severity': 'medium',
        'kind': 'implicit-no-curve',
        'widget': widget,
        'message':
            '$widget без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.',
      });
    }

    /* --- 🟡 out-of-band transition durations --- */
    for (final RegExpMatch m in implicitAnimWidgetRe.allMatches(masked)) {
      final int close = matchBracket(masked, m.end - 1);
      if (close == -1) continue;
      final String window = masked.substring(m.start, close + 1);
      _checkDurations(window, m.group(1)!, rel, _lineOf(masked, m.start), false, medium);
      if (durationZeroRe.hasMatch(window)) {
        medium.add(<String, dynamic>{
          'file': rel,
          'line': _lineOf(masked, m.start),
          'severity': 'medium',
          'kind': 'zero-duration-animation',
          'widget': m.group(1)!,
          'message':
              '${m.group(1)} с duration: Duration.zero — анимация отключена; уберите виджет или задайте длительность.',
        });
      }
    }
    for (final RegExpMatch m in RegExp(r'\bAnimationController\s*\(').allMatches(masked)) {
      final int close = matchBracket(masked, m.end - 1);
      if (close == -1) continue;
      final String window = masked.substring(m.start, close + 1);
      final int afterEnd =
          (close + 1 + 200) < masked.length ? close + 1 + 200 : masked.length;
      final bool repeating = RegExp(r'\brepeat\s*\(').hasMatch(window) ||
          RegExp(r'\brepeat\s*\(')
              .hasMatch(masked.substring(close + 1, afterEnd));
      _checkDurations(window, 'AnimationController', rel, _lineOf(masked, m.start),
          repeating, medium);
      if (durationZeroRe.hasMatch(window)) {
        medium.add(<String, dynamic>{
          'file': rel,
          'line': _lineOf(masked, m.start),
          'severity': 'medium',
          'kind': 'zero-duration-animation',
          'widget': 'AnimationController',
          'message':
              'AnimationController с duration: Duration.zero — анимация отключена; уберите контроллер или задайте длительность.',
        });
      }
    }

    /* --- 🟡 expensive blur filters --- */
    final RegExp blurRe =
        RegExp(r'\b(BackdropFilter|ShaderMask|ImageFiltered)\s*\(|ImageFilter\.blur');
    for (final RegExpMatch m in blurRe.allMatches(masked)) {
      final String what = (m.group(1) ?? 'ImageFilter.blur');
      medium.add(<String, dynamic>{
        'file': rel,
        'line': _lineOf(masked, m.start),
        'severity': 'medium',
        'kind': 'blur-cost',
        'widget': what,
        'message':
            '$what: GPU-размытие пересчитывается каждый кадр — кэшируйте слой (RepaintBoundary) или замените лёгким затемнением.',
      });
    }

    /* --- 🟡 Hero tags --- */
    final RegExp heroRe = RegExp(r'\bHero\s*\(');
    final Map<String, int> literalTagCounts = <String, int>{};
    for (final RegExpMatch m in heroRe.allMatches(masked)) {
      final int open = m.end - 1;
      final int close = matchBracket(masked, open);
      if (close == -1) continue;
      final String window = masked.substring(m.start, close + 1);
      final RegExp tagRe = RegExp(r'tag\s*:\s*([^,\n]+)');
      final RegExpMatch? tm = tagRe.firstMatch(window);
      if (tm == null) continue;
      final String tagExpr = tm.group(1)!.trim();
      if (!tagExpr.startsWith("'") && !tagExpr.startsWith('"')) {
        medium.add(<String, dynamic>{
          'file': rel,
          'line': _lineOf(masked, m.start),
          'severity': 'medium',
          'kind': 'hero-dynamic-tag',
          'widget': 'Hero',
          'message':
              'Hero с вычисляемым tag: «${_collapse(tagExpr).substringSafe(50)}» — тег должен быть уникальной константой в маршруте, иначе полётHero ломается.',
        });
      } else {
        final String lit = tagExpr.replaceAll("'", '').replaceAll('"', '');
        literalTagCounts[lit] = (literalTagCounts[lit] ?? 0) + 1;
      }
    }
    for (final MapEntry<String, int> e in literalTagCounts.entries) {
      if (e.value > 1) {
        medium.add(<String, dynamic>{
          'file': rel,
          'line': 1,
          'severity': 'medium',
          'kind': 'hero-duplicate-tag',
          'widget': 'Hero',
          'message':
              'Hero tag «${e.key}» встречается в файле ${e.value} раз — конфликт при одновременном полёте двух Hero.',
        });
      }
    }

    /* --- 🟡 per-frame rebuilds: builders without child, listeners --- */
    final RegExp builderRe = RegExp(
        r'\b(AnimatedBuilder|TweenAnimationBuilder|ValueListenableBuilder|ListenableBuilder)\s*\(');
    for (final RegExpMatch m in builderRe.allMatches(masked)) {
      final int open = m.end - 1;
      final int close = matchBracket(masked, open);
      if (close == -1) continue;
      final String window = masked.substring(m.start, close + 1);
      if (childParamRe.hasMatch(window)) continue;
      medium.add(<String, dynamic>{
        'file': rel,
        'line': _lineOf(masked, m.start),
        'severity': 'medium',
        'kind': 'builder-no-child',
        'widget': m.group(1)!,
        'message':
            '${m.group(1)} без child: — каждый кадр пересобирает всё поддерево; вынесите статичную часть в child:.',
      });
    }

    for (final RegExpMatch m in RegExp(r'\.addStatusListener\s*\(').allMatches(masked)) {
      final int open = m.end - 1;
      final int close = matchBracket(masked, open);
      if (close == -1) continue;
      final String window = masked.substring(m.start, close + 1);
      if (!setStateRe.hasMatch(window)) continue;
      medium.add(<String, dynamic>{
        'file': rel,
        'line': _lineOf(masked, m.start),
        'severity': 'medium',
        'kind': 'listener-setstate',
        'widget': 'addStatusListener',
        'message':
            'setState внутри addStatusListener — полная перестройка виджета на каждый кадр анимации; используйте AnimatedBuilder/Transition-виджеты.',
      });
    }

    for (final RegExpMatch m in RegExp(r'\.addListener\s*\(').allMatches(masked)) {
      final int open = m.end - 1;
      final int close = matchBracket(masked, open);
      if (close == -1) continue;
      final String window = masked.substring(m.start, close + 1);
      if (!setStateRe.hasMatch(window)) continue;
      // Receiver name: identifier immediately before `.addListener`.
      int nameEnd = m.start;
      int nameStart = nameEnd;
      while (nameStart > 0 && _isIdentChar(masked[nameStart - 1])) {
        nameStart--;
      }
      final String receiver = masked.substring(nameStart, nameEnd);
      if (RegExp(r'scroll|position|offset|page', caseSensitive: false)
          .hasMatch(receiver)) {
        medium.add(<String, dynamic>{
          'file': rel,
          'line': _lineOf(masked, m.start),
          'severity': 'medium',
          'kind': 'rebuild-on-scroll',
          'widget': receiver,
          'message':
              'setState в $receiver.addListener — перестройка всего виджета на каждый кадр прокрутки; вынесите анимируемую часть в AnimatedBuilder/слот.',
        });
      } else if (animTokenRe.hasMatch(window)) {
        medium.add(<String, dynamic>{
          'file': rel,
          'line': _lineOf(masked, m.start),
          'severity': 'medium',
          'kind': 'listener-setstate',
          'widget': receiver,
          'message':
              'setState внутри $receiver.addListener (анимационный листенер) — полная перестройка виджета на каждый кадр; используйте AnimatedBuilder.',
        });
      }
    }
  }

  // Dedupe high findings by file:line:kind (overlapping branch scans etc.).
  final Set<String> seen = <String>{};
  final List<Map<String, dynamic>> highDeduped = high.where((f) {
    final String key = '${f['file']}:${f['line']}:${f['kind']}';
    if (seen.contains(key)) return false;
    seen.add(key);
    return true;
  }).toList();
  final Set<String> seenM = <String>{};
  final List<Map<String, dynamic>> mediumDeduped = medium.where((f) {
    final String key = '${f['file']}:${f['line']}:${f['kind']}:${f['widget'] ?? ''}';
    if (seenM.contains(key)) return false;
    seenM.add(key);
    return true;
  }).toList();

  highDeduped.sort((a, b) {
    final int byFile = (a['file'] as String).compareTo(b['file'] as String);
    if (byFile != 0) return byFile;
    return (a['line'] as int).compareTo(b['line'] as int);
  });
  mediumDeduped.sort((a, b) {
    final int byFile = (a['file'] as String).compareTo(b['file'] as String);
    if (byFile != 0) return byFile;
    return (a['line'] as int).compareTo(b['line'] as int);
  });

  final int score = _scoreOf(highDeduped.length, mediumDeduped.length);
  return <String, dynamic>{
    'high': highDeduped,
    'medium': mediumDeduped,
    'excluded': excluded,
    'stats': stats,
    'score': score,
  };
}

int _scoreOf(int highCount, int mediumCount) {
  // Штраф: 5 за 🔴, 1 за 🟡, насыщение на 95 — чтобы счёт не вырождался в 0.
  int penalty = highCount * 5 + mediumCount;
  if (penalty > 95) penalty = 95;
  return 100 - penalty;
}

void _checkDurations(String window, String widget, String rel, int line,
    bool repeating, List<Map<String, dynamic>> medium) {
  for (final RegExpMatch dm in durationRe.allMatches(window)) {
    final int ms = parseDurationMs(dm.group(1)!);
    if (ms > 600 && !repeating) {
      medium.add(<String, dynamic>{
        'file': rel,
        'line': line,
        'severity': 'medium',
        'kind': 'slow-transition',
        'widget': widget,
        'message':
            '$widget: длительность ${ms}ms превышает разумные ~600ms — переход ощущается затянутым.',
      });
      return;
    }
  }
}

class _Pressable {
  final String name;
  final int start;
  final int end;
  const _Pressable(this.name, this.start, this.end);
}

/// Recursive .dart file walk under [dir]; skips generated files (counted
/// separately by [countGeneratedFiles]) and hidden/build directories.
List<String> walkDartFiles(String dir) {
  final List<String> results = <String>[];
  final Directory root = Directory(dir);
  if (!root.existsSync()) return results;
  final List<FileSystemEntity> entries =
      root.listSync(recursive: true, followLinks: false);
  for (final FileSystemEntity e in entries) {
    if (e is! File) continue;
    final String p = _toSlash(e.path);
    final String name = p.split('/').last;
    if (name.endsWith('.dart') &&
        !name.endsWith('.g.dart') &&
        !name.endsWith('.freezed.dart') &&
        !name.endsWith('.gr.dart') &&
        !name.endsWith('.drift.dart') &&
        !name.endsWith('.mocks.dart')) {
      results.add(e.path);
    }
  }
  results.sort();
  return results;
}

/// Number of generated Dart files (*.g.dart, *.freezed.dart, …) under [dir].
int countGeneratedFiles(String dir) {
  int count = 0;
  final Directory root = Directory(dir);
  if (!root.existsSync()) return 0;
  for (final FileSystemEntity e
      in root.listSync(recursive: true, followLinks: false)) {
    if (e is! File) continue;
    final String name = _toSlash(e.path).split('/').last;
    if (name.endsWith('.g.dart') ||
        name.endsWith('.freezed.dart') ||
        name.endsWith('.gr.dart') ||
        name.endsWith('.drift.dart') ||
        name.endsWith('.mocks.dart')) {
      count++;
    }
  }
  return count;
}

extension _SafeSlice on String {
  String substringSafe(int max) => length <= max ? this : substring(0, max);
}

/* ------------------------------------------------------------------ */
/* Part B — runtime audit (flutter analyze)                             */
/* ------------------------------------------------------------------ */

Future<Map<String, dynamic>?> auditRuntime() async {
  final Map<String, dynamic> runtime = <String, dynamic>{
    'mode': 'flutter-analyze',
    'command': 'flutter analyze --no-pub (cwd: tsundoku-flutter)',
    'issueCount': 0,
    'bySeverity': <String, int>{'error': 0, 'warning': 0, 'info': 0},
    'issues': <Map<String, dynamic>>[],
    'notes': <String>[],
  };
  final List<String> notes = runtime['notes'] as List<String>;
  final List<Map<String, dynamic>> issues =
      runtime['issues'] as List<Map<String, dynamic>>;
  final Map<String, int> bySeverity = runtime['bySeverity'] as Map<String, int>;

  final ProcessResult res = await Process.run(
    'flutter',
    <String>['analyze', '--no-pub'],
    workingDirectory: flutterDir,
    runInShell: true,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  final String out = (res.stdout as String?) ?? '';
  final String err = (res.stderr as String?) ?? '';

  // flutter analyze text format: `  severity • message • file:line:col • code`
  final RegExp issueRe = RegExp(
      r'^\s*(error|warning|info)\s*•\s*(.+?)\s*•\s*(.+?):(\d+):\d+\s*•\s*(\S+)\s*$',
      multiLine: true);
  for (final RegExpMatch m in issueRe.allMatches(out)) {
    final String severity = m.group(1)!;
    final String message = m.group(2)!;
    final String file = m.group(3)!;
    final int line = int.tryParse(m.group(4)!) ?? 0;
    final String code = m.group(5)!;
    bySeverity[severity] = (bySeverity[severity] ?? 0) + 1;
    issues.add(<String, dynamic>{
      'file': _relFile(flutterDir, file),
      'line': line,
      'severity': severity,
      'code': code,
      'message': message,
    });
  }
  runtime['issueCount'] = issues.length;
  if (issues.isEmpty && RegExp(r'No issues found', multiLine: true).hasMatch(out)) {
    notes.add('flutter analyze: No issues found!');
  }
  if (issues.length > 200) {
    notes.add('Список issues сокращён до 200 из ${issues.length}.');
    runtime['issues'] = issues.sublist(0, 200);
    runtime['issueCount'] = issues.length;
  }
  if (res.exitCode != 0 && issues.isEmpty) {
    notes.add(
        'flutter analyze завершился с кодом ${res.exitCode}: ${_firstLine(err.isNotEmpty ? err : out)}');
  }
  return runtime;
}

/* ------------------------------------------------------------------ */
/* Report generation (Markdown)                                         */
/* ------------------------------------------------------------------ */

String renderReport(Map<String, dynamic> staticRes,
    Map<String, dynamic>? runtimeRes, bool runtimeFresh) {
  final List<Map<String, dynamic>> high =
      (staticRes['high'] as List).cast<Map<String, dynamic>>();
  final List<Map<String, dynamic>> medium =
      (staticRes['medium'] as List).cast<Map<String, dynamic>>();
  final Map<String, int> excluded =
      (staticRes['excluded'] as Map).cast<String, int>();
  final Map<String, int> stats =
      (staticRes['stats'] as Map).cast<String, int>();
  final int score = staticRes['score'] as int;

  final List<String> lines = <String>[];
  final DateTime now = DateTime.now();
  final String stamp =
      '${now.year}-${_two(now.month)}-${_two(now.day)} ${_two(now.hour)}:${_two(now.minute)}';

  lines.add('# ANIMATION_AUDIT — аудит анимаций интерфейса Tsundoku');
  lines.add('');
  lines.add(
      '> Сгенерировано `scripts/audit_animations.dart` $stamp. Диагностический отчёт — только чтение.');
  lines.add(runtimeFresh
      ? 'Runtime-аудит: **выполнен в этом прогоне** (flutter analyze).'
      : runtimeRes != null
          ? 'Runtime-аудит: результаты предыдущего `--runtime` прогона (для обновления запустите `--runtime`).'
          : 'Runtime-аудит: **не выполнялся** (запустите с `--runtime`).');
  lines.add('');

  lines.add('## Сводка');
  lines.add('');
  lines.add('| Метрика | Значение |');
  lines.add('| --- | --- |');
  lines.add('| Dart-файлов просканировано | ${stats['files']} |');
  lines.add('| Из них оверлеи/меню/модалки | ${stats['overlayFiles']} |');
  lines.add(
      '| Условных веток виджетов проанализировано | ${stats['conditionalBranches']} |');
  lines.add('| Интерактивных виджетов найдено | ${stats['interactiveWidgets']} |');
  lines.add(
      '| … с анимацией (Animated*/Transition/контроллер) | ${stats['animatedInteractiveWidgets']} |');
  lines.add(
      '| AnimationController / неявных анимаций / явных Transition | ${stats['animationControllers']} / ${stats['implicitAnimatedWidgets']} / ${stats['explicitTransitions']} |');
  lines.add('| 🟢 Исключено: внутри виртуального скролла | ${excluded['virtualScrollInternals']} |');
  lines.add('| 🟢 Исключено: текстовые поля | ${excluded['textFields']} |');
  lines.add('| 🟢 Исключено: технические обёртки | ${excluded['technical']} |');
  lines.add(
      '| 🟢 Исключено: листовой контент (Text/Icon/спиннеры) | ${excluded['leafContent']} |');
  lines.add(
      '| 🟢 Исключено: перестройка компоновки без стилизации | ${excluded['layoutOnly']} |');
  lines.add('| 🟢 Исключено: встроенная анимация Material | ${excluded['builtInMotion']} |');
  lines.add('| 🟢 Исключено: навигация с route-переходом | ${excluded['routeNavigation']} |');
  lines.add(
      '| 🟢 Исключено: без смены визуального состояния | ${excluded['noStateChange']} |');
  lines.add(
      '| 🔴 Оверлеи/аккордеоны/контроллеры без анимации или с утечкой | ${high.length} |');
  lines.add('| 🟡 Интерактивные поверхности/сборки без анимации | ${medium.length} |');
  lines.add('| 🎯 Оценка здоровья анимаций | $score/100 |');
  if (runtimeRes != null) {
    final Map<String, int> bySev =
        (runtimeRes['bySeverity'] as Map).cast<String, int>();
    lines.add(
        '| Рантайм: замечаний flutter analyze | ${runtimeRes['issueCount']} (ошибок ${bySev['error']}, предупреждений ${bySev['warning']}, info ${bySev['info']}) |');
  }
  lines.add('');

  lines.add('## 🔴 Панели и модалки/поповеры без анимации, утечки контроллеров');
  lines.add('');
  if (high.isEmpty) {
    lines.add(
        '_Не найдено — все оверлейные ветки анимируются, AnimationController-ы корректно освобождаются._');
  } else {
    lines.add('| Файл | Строка | Тип | Проблема | Детали |');
    lines.add('| --- | --- | --- | --- | --- |');
    for (final Map<String, dynamic> f in high) {
      final String details = (f['cond'] as String?)?.isNotEmpty == true
          ? (f['cond'] as String)
          : ((f['snippet'] as String?) ?? '');
      lines.add(
          '| `${f['file']}` | ${f['line']} | ${f['kind']} | ${f['message']} | `$details` |');
    }
  }
  lines.add('');

  lines.add('## 🟡 Интерактивные поверхности и сборки без анимации');
  lines.add('');
  if (medium.isEmpty) {
    lines.add('_Не найдено._');
  } else {
    final Map<String, List<Map<String, dynamic>>> byFile =
        <String, List<Map<String, dynamic>>>{};
    for (final Map<String, dynamic> f in medium) {
      byFile.putIfAbsent(f['file'] as String, () => <Map<String, dynamic>>[]).add(f);
    }
    for (final MapEntry<String, List<Map<String, dynamic>>> e in byFile.entries) {
      lines.add('### `${e.key}`');
      lines.add('');
      for (final Map<String, dynamic> it in e.value) {
        final String widget = (it['widget'] as String?) ?? '';
        final String label = (it['label'] as String?) ?? '';
        if (widget.isNotEmpty && label.isNotEmpty) {
          lines.add("- стр. ${it['line']} — `<$widget>` «$label» · ${it['message']}");
        } else {
          lines.add("- стр. ${it['line']} — [${it['kind']}] ${it['message']}");
        }
      }
      lines.add('');
    }
  }

  if (runtimeRes != null) {
    lines.add('## 🖥️ Runtime-аудит (flutter analyze)');
    lines.add('');
    final Map<String, int> bySev =
        (runtimeRes['bySeverity'] as Map).cast<String, int>();
    lines.add('| Уровень | Количество |');
    lines.add('| --- | --- |');
    lines.add('| error | ${bySev['error']} |');
    lines.add('| warning | ${bySev['warning']} |');
    lines.add('| info | ${bySev['info']} |');
    lines.add('');
    final List<Map<String, dynamic>> issues =
        (runtimeRes['issues'] as List).cast<Map<String, dynamic>>();
    if (issues.isEmpty) {
      lines.add('_Замечаний нет._');
    } else {
      lines.add('### Замечания (первые 40)');
      lines.add('');
      for (final Map<String, dynamic> it in issues.take(40)) {
        lines.add(
            "- `${it['file']}:${it['line']}` · ${it['severity']} · ${it['code']} — ${it['message']}");
      }
      if (issues.length > 40) lines.add('- … и ещё ${issues.length - 40}');
      lines.add('');
    }
    final List<String> notes = (runtimeRes['notes'] as List).cast<String>();
    if (notes.isNotEmpty) {
      lines.add('### Замечания рантайма');
      lines.add('');
      for (final String n in notes) {
        lines.add('- $n');
      }
      lines.add('');
    }
  }

  lines.add('---');
  lines.add(
      '_Скрипт ничего не исправляет: см. находки выше. Пересобрать отчёт: `dart run scripts/audit_animations.dart [-- --runtime]`._');
  return lines.join('\n');
}

String _two(int v) => v < 10 ? '0$v' : '$v';

/* ------------------------------------------------------------------ */
/* Main                                                                 */
/* ------------------------------------------------------------------ */

Future<void> main(List<String> args) async {
  final CliFlags flags = parseArgs(args);
  if (flags.help) {
    printUsage();
    return;
  }

  if (!Directory(reportsDir).existsSync()) {
    await Directory(reportsDir).create(recursive: true);
  }

  stdout.writeln(
      '$logPrefix Часть A: статический анализ tsundoku-flutter/lib/**/*.dart …');
  if (!Directory(libDir).existsSync()) {
    stderr.writeln(
        '$logPrefix Каталог не найден: $libDir — статический аудит вернёт пустой результат.');
  }
  final Map<String, dynamic> staticRes = auditStatic();

  Map<String, dynamic>? runtimeRes;
  if (flags.runtime) {
    // Полный прогон перезаписывает сохранённую runtime-секцию.
    stdout.writeln('$logPrefix Часть B: runtime-аудит через flutter analyze …');
    try {
      runtimeRes = await auditRuntime();
    } catch (err) {
      stderr.writeln(
          '$logPrefix Runtime-аудит не удался: ${_firstLine(err.toString())}');
      stderr.writeln(
          '$logPrefix Отчёт будет содержать только статические находки.');
      runtimeRes = null;
    }
  } else if (File(jsonReportPath).existsSync()) {
    // Статический прогон сохраняет runtime-секцию прошлого --runtime прогона,
    // чтобы перегенерация отчёта не теряла живые результаты.
    try {
      final dynamic prev = jsonDecode(File(jsonReportPath).readAsStringSync());
      if (prev is Map && prev['runtime'] != null) {
        runtimeRes = (prev['runtime'] as Map).cast<String, dynamic>();
      }
    } catch (_) {
      // Повреждённый артефакт — отчёт без runtime-секции.
    }
  }

  final String md =
      renderReport(staticRes, runtimeRes, flags.runtime && runtimeRes != null);
  await File(mdReportPath).writeAsString(md, encoding: utf8);
  final Map<String, dynamic> output = <String, dynamic>{
    'static': staticRes,
    'runtime': runtimeRes,
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
  };
  const JsonEncoder encoder = JsonEncoder.withIndent('  ');
  await File(jsonReportPath).writeAsString(encoder.convert(output), encoding: utf8);

  final List<Map<String, dynamic>> high =
      (staticRes['high'] as List).cast<Map<String, dynamic>>();
  final List<Map<String, dynamic>> medium =
      (staticRes['medium'] as List).cast<Map<String, dynamic>>();
  final Map<String, int> stats =
      (staticRes['stats'] as Map).cast<String, int>();

  stdout.writeln('');
  stdout.writeln(
      '$logPrefix Статика: файлов ${stats['files']}, оверлейных ${stats['overlayFiles']}, условных веток ${stats['conditionalBranches']}, интерактивных виджетов ${stats['interactiveWidgets']}.');
  stdout.writeln('🔴 Оверлеи/аккордеоны без анимации и утечки контроллеров: ${high.length}');
  for (final Map<String, dynamic> f in high.take(15)) {
    final String cond = (f['cond'] as String?) ?? '';
    final String tail = cond.isNotEmpty ? cond : (f['message'] as String);
    stdout.writeln('   -> ${f['file']}:${f['line']} [${f['kind']}] $tail');
  }
  if (high.length > 15) stdout.writeln('   … и ещё ${high.length - 15}');
  stdout.writeln(
      '🟡 Интерактивные поверхности/сборки без hover/press-анимации: ${medium.length}');
  for (final Map<String, dynamic> f in medium.take(15)) {
    final String widget = (f['widget'] as String?) ?? '';
    final String label = (f['label'] as String?) ?? '';
    if (widget.isNotEmpty && label.isNotEmpty) {
      stdout.writeln('   -> ${f['file']}:${f['line']} <$widget> «$label»');
    } else {
      stdout.writeln(
          '   -> ${f['file']}:${f['line']} [${f['kind']}] ${f['message']}');
    }
  }
  if (medium.length > 15) stdout.writeln('   … и ещё ${medium.length - 15}');
  stdout.writeln('🎯 Оценка здоровья анимаций: ${staticRes['score']}/100');
  if (runtimeRes != null) {
    final List<Map<String, dynamic>> issues =
        (runtimeRes['issues'] as List).cast<Map<String, dynamic>>();
    final Map<String, int> bySev =
        (runtimeRes['bySeverity'] as Map).cast<String, int>();
    stdout.writeln(
        '🖥️ Рантайм: flutter analyze — замечаний ${runtimeRes['issueCount']} (ошибок ${bySev['error']}, предупреждений ${bySev['warning']}, info ${bySev['info']}).');
    for (final Map<String, dynamic> it in issues.take(10)) {
      stdout.writeln(
          '   -> ${it['file']}:${it['line']} [${it['severity']}] ${it['message']}');
    }
    if (issues.length > 10) stdout.writeln('   … и ещё ${issues.length - 10}');
  }
  stdout.writeln('📄 Отчёт: $mdReportPath');
  stdout.writeln('🧾 JSON:  $jsonReportPath');
}
