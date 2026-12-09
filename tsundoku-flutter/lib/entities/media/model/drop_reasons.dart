/// 1:1 port of `mediatracker-ui/src/entities/media/model/dropReasons.ts`.
library;

import '../../../shared/i18n/index.dart';

class DropReasonOption {
  final String key;
  final String? icon;
  final List<String>? mediaTypes; // Restricted media types, if any.

  const DropReasonOption({
    required this.key,
    this.icon,
    this.mediaTypes,
  });

  String label(Translations t) => getDropReasonLabel(key, t);
}

const List<DropReasonOption> dropReasons = <DropReasonOption>[
  // Reasons shared by all media types.
  DropReasonOption(key: 'boring'),
  DropReasonOption(key: 'lost_interest'),
  DropReasonOption(key: 'bad_plot'),
  DropReasonOption(key: 'annoying_characters'),
  DropReasonOption(key: 'no_time'),
  // Game-specific reasons.
  DropReasonOption(key: 'too_hard', mediaTypes: ['game']),
  DropReasonOption(key: 'grind', mediaTypes: ['game']),
  DropReasonOption(key: 'bad_perf', mediaTypes: ['game']),
  // Book and manga reasons.
  DropReasonOption(key: 'bad_translation', mediaTypes: ['book', 'manga']),
  DropReasonOption(key: 'art_downgrade', mediaTypes: ['manga']),
  DropReasonOption(key: 'abandoned', mediaTypes: ['book', 'manga']),
  // Anime and TV show reasons.
  DropReasonOption(key: 'fillers', mediaTypes: ['tvshow', 'anime']),
  DropReasonOption(key: 'other'),
];

List<DropReasonOption> getDropReasonsForMediaType(String? mediaType,
    {bool? isAnime}) {
  if (mediaType == null) return [...dropReasons];
  final normalizedType = mediaType.toLowerCase();

  return dropReasons.where((option) {
    final types = option.mediaTypes;
    if (types == null || types.isEmpty) return true;
    if (types.contains(normalizedType)) return true;
    if (isAnime == true && types.contains('anime')) return true;
    return false;
  }).toList();
}

String getDropReasonLabel(String key, Translations t) {
  final reason = key.isEmpty ? 'unspecified' : key;
  return t['dropReason.reasons.$reason'] as String? ?? key;
}
