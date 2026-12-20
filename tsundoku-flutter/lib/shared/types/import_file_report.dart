/// File-level counts stay independent of the selected items and duplicate policy.
class ImportFileReport {
  final String format;
  final int sourceCount;
  final int acceptedCount;
  final int rejectedCount;
  final List<({int position, String reason})> rejectedRows;

  const ImportFileReport({
    required this.format,
    required this.sourceCount,
    required this.acceptedCount,
    required this.rejectedCount,
    required this.rejectedRows,
  });

  static ImportFileReport? tryParse(Object? data) {
    if (data is! Map<String, dynamic>) return null;
    return ImportFileReport(
      format: data['format'] as String? ?? '',
      sourceCount: data['sourceCount'] as int? ?? 0,
      acceptedCount: data['acceptedCount'] as int? ?? 0,
      rejectedCount: data['rejectedCount'] as int? ?? 0,
      rejectedRows: [
        for (final row in data['rejectedRows'] as List? ?? const [])
          if (row case {'position': int position, 'reason': String reason})
            (position: position, reason: reason),
      ],
    );
  }
}
