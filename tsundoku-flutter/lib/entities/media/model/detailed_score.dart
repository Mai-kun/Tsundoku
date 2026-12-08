/// 1:1 port of `mediatracker-ui/src/entities/media/model/detailedScore.ts`.
library;

import 'dart:convert';

import '../../../shared/i18n/index.dart';

const List<String> criterionKeys = <String>[
  'story',
  'visuals',
  'characters',
  'sound',
  'pacing',
  'gameplay',
  'writing',
  'enjoyment',
];

bool isCriterionKey(String key) => criterionKeys.contains(key);

/// `DetailedScoreMap = Partial<Record<CriterionKey, number>>`.
typedef DetailedScoreMap = Map<String, int>;

class CriterionAxis {
  final String key;
  final String translationKey;

  const CriterionAxis({required this.key, required this.translationKey});

  String label(Translations t) => t['detailedScore.$translationKey'] as String;
}

const List<CriterionAxis> gameAxes = <CriterionAxis>[
  CriterionAxis(key: 'gameplay', translationKey: 'gameplay'),
  CriterionAxis(key: 'story', translationKey: 'storyAndLore'),
  CriterionAxis(key: 'visuals', translationKey: 'visualsAndArt'),
  CriterionAxis(key: 'sound', translationKey: 'musicAndSound'),
  CriterionAxis(key: 'enjoyment', translationKey: 'enjoyment'),
];

const List<CriterionAxis> bookAxes = <CriterionAxis>[
  CriterionAxis(key: 'story', translationKey: 'story'),
  CriterionAxis(key: 'characters', translationKey: 'characters'),
  CriterionAxis(key: 'writing', translationKey: 'writingStyle'),
  CriterionAxis(key: 'pacing', translationKey: 'pacing'),
  CriterionAxis(key: 'enjoyment', translationKey: 'impact'),
];

const List<CriterionAxis> mangaAxes = <CriterionAxis>[
  CriterionAxis(key: 'story', translationKey: 'story'),
  CriterionAxis(key: 'visuals', translationKey: 'art'),
  CriterionAxis(key: 'characters', translationKey: 'characters'),
  CriterionAxis(key: 'pacing', translationKey: 'pacing'),
  CriterionAxis(key: 'enjoyment', translationKey: 'atmosphere'),
];

const List<CriterionAxis> screenAxes = <CriterionAxis>[
  CriterionAxis(key: 'story', translationKey: 'story'),
  CriterionAxis(key: 'visuals', translationKey: 'visuals'),
  CriterionAxis(key: 'characters', translationKey: 'characters'),
  CriterionAxis(key: 'sound', translationKey: 'soundAndSoundtrack'),
  CriterionAxis(key: 'pacing', translationKey: 'pacing'),
];

List<CriterionAxis> getCriteriaAxes(String type) {
  final rawType = type.toLowerCase();
  if (rawType == 'game') return gameAxes;
  if (rawType == 'book') return bookAxes;
  if (rawType == 'manga') return mangaAxes;
  return screenAxes;
}

DetailedScoreMap parseDetailedScore(String? json) {
  if (json == null || json.isEmpty) return <String, int>{};
  dynamic parsed;
  try {
    parsed = jsonDecode(json);
  } catch (_) {
    return <String, int>{};
  }
  if (parsed is! Map<String, dynamic>) return <String, int>{};

  final result = <String, int>{};
  parsed.forEach((key, val) {
    if (isCriterionKey(key) && val is num && val.isFinite) {
      final rounded = val.round();
      if (rounded >= 1 && rounded <= 10) {
        result[key] = rounded;
      }
    }
  });
  return result;
}

String? serializeDetailedScore(DetailedScoreMap map) {
  if (map.isEmpty) return null;
  final clean = <String, int>{};
  map.forEach((key, val) {
    if (isCriterionKey(key) && val >= 1 && val <= 10) {
      clean[key] = val;
    }
  });
  if (clean.isEmpty) return null;
  return jsonEncode(clean);
}

/// Returns the exact score, rounded score and criterion count, or null when empty.
class DetailedAverage {
  final double exact;
  final int rounded;
  final int count;

  const DetailedAverage({
    required this.exact,
    required this.rounded,
    required this.count,
  });

  @override
  bool operator ==(Object other) =>
      other is DetailedAverage &&
      other.exact == exact &&
      other.rounded == rounded &&
      other.count == count;

  @override
  int get hashCode => Object.hash(exact, rounded, count);
}

DetailedAverage? computeDetailedAverage(DetailedScoreMap map) {
  var sum = 0;
  var count = 0;
  map.forEach((key, val) {
    if (isCriterionKey(key) && val >= 1 && val <= 10) {
      sum += val;
      count++;
    }
  });
  if (count == 0) return null;
  final avg = sum / count;
  final exact = (avg * 10).roundToDouble() / 10;
  final rounded = (avg.round()).clamp(1, 10);
  return DetailedAverage(exact: exact, rounded: rounded, count: count);
}
