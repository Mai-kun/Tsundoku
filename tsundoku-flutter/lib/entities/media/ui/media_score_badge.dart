/// Displays a positive score beside the status control.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../model/media_labels.dart';

class MediaScoreBadge extends ConsumerWidget {
  /// Library scores are integers; search providers can return fractional scores.
  final num? score;

  const MediaScoreBadge({super.key, required this.score});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = score;
    if (s == null || s <= 0) return const SizedBox.shrink();

    final locale = ref.watch(i18nProvider);
    final formatted = formatNumber(s, locale);

    final theme = TsundokuTheme.of(context);
    return Container(
      margin: const EdgeInsets.only(left: Workspace.tight),
      padding: const EdgeInsets.symmetric(
        horizontal: Workspace.related,
        vertical: Workspace.tight,
      ),
      decoration: BoxDecoration(
        color: theme.bgCard,
        borderRadius: BorderRadius.circular(Workspace.radius),
      ),
      child: Text(
        formatted,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: theme.textPrimary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
