import 'dart:convert';

/// The completion year belongs to the goal. These bounds filter release dates.
/// Keep the original JSON verbatim for target-only edits, including legacy data.
class GoalConditions {
  final String? original;
  final Map<String, dynamic>? _query;

  GoalConditions(this.original) : _query = _decode(original);

  static Map<String, dynamic>? _decode(String? json) {
    if (json == null) return {};
    try {
      final value = jsonDecode(json);
      if (value is Map<String, dynamic>) return value;
    } on FormatException {
      // Preserve definitions that this client cannot edit.
    }
    return null;
  }

  String _key(String name) =>
      _query?.keys
          .where((key) => key.toLowerCase() == name.toLowerCase())
          .lastOrNull ??
      name;

  String get from => _query?[_key('releaseYearFrom')]?.toString() ?? '';
  String get to => _query?[_key('releaseYearTo')]?.toString() ?? '';

  bool get editable =>
      _query != null &&
      [
        _key('releaseYearFrom'),
        _key('releaseYearTo'),
      ].every((key) => _query[key] == null || _query[key] is int);

  bool get hasOtherConditions =>
      _query?.keys.any(
        (key) => !const {
          'releaseyearfrom',
          'releaseyearto',
          'sortorder',
          'sortby',
        }.contains(key.toLowerCase()),
      ) ??
      true;

  String? encode(String start, String end) {
    if (!editable) return original;
    final query = Map.of(_query!);
    int? bound(String input, String name) {
      final key = _key(name);
      if (input.isEmpty) {
        query.remove(key);
        return null;
      }
      final year = int.tryParse(input, radix: 10);
      if (year == null || year < 1 || year > 9999) {
        throw const FormatException();
      }
      query[key] = year;
      return year;
    }

    final lower = bound(start, 'releaseYearFrom');
    final upper = bound(end, 'releaseYearTo');
    if (lower != null && upper != null && lower > upper) {
      throw const FormatException();
    }
    if (start == from && end == to) return original;
    return query.isEmpty ? null : jsonEncode(query);
  }
}
