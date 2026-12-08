/// 1:1 port of `mediatracker-ui/src/shared/utils/unknownCreator.ts`.
///
/// Placeholder names a source-driven import stores when it learns no
/// author or studio (for example, "unknown", "n/a", or "-"). Treating them
/// as a real creator would group every unlabeled book or manga into one fake
/// "author's works" collection, so the detail page skips the summary query
/// for them entirely.
library;

import '../i18n/generated/legacy_shared.g.dart' as legacy;

const Set<String> _unknownCreatorNames = <String>{
  '',
  '-',
  '--',
  '—',
  'n/a',
  'unknown',
  'unknown author',
  legacy.unknownCreatorName,
};

bool isUnknownCreatorName(String? name) {
  if (name == null || name.isEmpty) return true;
  return _unknownCreatorNames.contains(name.trim().toLowerCase());
}
