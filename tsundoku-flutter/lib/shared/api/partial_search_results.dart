import 'dart:collection';

import '../types/models.dart';

/// Keeps the list contract used by search callers and older servers. Only a
/// failure reported for the requested category can turn a list into a partial one.
class PartialSearchResults extends UnmodifiableListView<ExternalMedia> {
  final List<String> failedSources;

  PartialSearchResults._(super.source, this.failedSources);

  static List<ExternalMedia> withStatus(
    List<ExternalMedia> items,
    String category,
    List<String>? headers,
  ) {
    if (headers == null) return items;
    final failures = <String>{};
    for (final entry in headers.expand((value) => value.split(','))) {
      final parts = entry.trim().toLowerCase().split(':');
      if (parts.first != category.toLowerCase()) continue;
      if (parts.length == 1) {
        failures.add('');
      } else if (parts.length == 2 &&
          RegExp(r'^[a-z0-9_-]{1,64}$').hasMatch(parts.last)) {
        failures.add(parts.last);
      }
    }
    if (failures.isEmpty) return items;
    return PartialSearchResults._(items, failures.toList());
  }
}
