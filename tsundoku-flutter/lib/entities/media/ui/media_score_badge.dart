/// Displays a positive score as a circular badge with a tooltip.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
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

    return Transform.translate(
      // Overlap the trailing edge of the status badge by 8 px.
      offset: const Offset(-8, 0),
      child: Container(
        width: 37.28, // h-[2.33rem] w-[2.33rem] @ 16px/rem
        height: 37.28,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Color(0xFF4A63C9), // bg-score-bg (--color-score-bg)
          shape: BoxShape.circle,
          boxShadow: [
            // shadow-lg: 0 10px 15px -3px rgb(0 0 0/0.1),
            //            0 4px 6px -4px rgb(0 0 0/0.1)
            BoxShadow(
              color: Color(0x1A000000),
              offset: Offset(0, 10),
              blurRadius: 15,
              spreadRadius: -3,
            ),
            BoxShadow(
              color: Color(0x1A000000),
              offset: Offset(0, 4),
              blurRadius: 6,
              spreadRadius: -4,
            ),
          ],
        ),
        child: Text(
          formatted,
          style: const TextStyle(
            fontSize: 17, // text-[17px]
            fontWeight: FontWeight.w900, // font-black
            // tracking-tight = -0.025em @ 17px
            letterSpacing: -0.425,
            color: Colors.white,
            fontFeatures: [FontFeature.tabularFigures()], // tabular-nums
          ),
        ),
      ),
    );
  }
}
