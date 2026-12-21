/// Plain counter for toolbars: no pill, no border, no background.
/// i18n: library.resultCount(total) / resultCountWithShown(total, shown).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/index.dart';
import '../theme/tsundoku_tokens.dart';

class TsundokuTotalBadge extends ConsumerWidget {
  /// Filtered total the badge counts.
  final int total;

  /// Items that actually reached the client; smaller than total explains the
  /// window.
  final int? shown;

  const TsundokuTotalBadge({super.key, required this.total, this.shown});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final shownValue = shown ?? total;
    final text = shownValue < total
        ? t.library.resultCountWithShown(total: total, shown: shownValue)
        : t.library.resultCount(count: total);
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: TsundokuTheme.of(context).textMuted,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
