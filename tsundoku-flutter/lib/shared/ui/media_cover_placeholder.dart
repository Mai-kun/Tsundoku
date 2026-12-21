/// Cover fallback with localized missing-cover label.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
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
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(Workspace.tight),
          child: LayoutBuilder(
            builder: (context, box) {
              final small = box.maxWidth < 68 || box.maxHeight < 72;
              final mark = Icon(
                LucideIcons.imageOff,
                size: small ? Workspace.iconSmall : Workspace.iconLarge,
                color: th.textSecondary,
              );
              if (small) return Semantics(label: text, child: mark);
              return Column(
                mainAxisSize: MainAxisSize.min,
                spacing: Workspace.related,
                children: [
                  mark,
                  Flexible(
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: th.textSecondary),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
