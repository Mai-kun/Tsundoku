/// Cover fallback with localized missing-cover label.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/index.dart';
import '../theme/tsundoku_tokens.dart';

class MediaCoverPlaceholder extends ConsumerWidget {
  /// Overrides the default missing-cover label.
  final String? label;

  const MediaCoverPlaceholder({super.key, this.label});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final text = label ?? t.activity.coverMissing;
    final th = TsundokuTheme.of(context);
    return ColoredBox(
      color: th.bgHover,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/placeholder-404.jpg',
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: th.bgCard,
              padding: const EdgeInsets.symmetric(
                horizontal: Workspace.related,
                vertical: Workspace.tight,
              ),
              child: Text(
                text,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: th.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
