import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';

/// Stable across time and cost charts. The sixth series uses high-contrast
/// neutral ink with a square marker, leaving semantic status colors free.
Color mediaSeries(TsundokuTheme theme, String kind) => switch (kind) {
  'book' => theme.roles.c0,
  'game' => theme.roles.c1,
  'movie' => theme.roles.c2,
  'series' => theme.roles.c3,
  'manga' => theme.roles.c4,
  _ => theme.textPrimary,
};
