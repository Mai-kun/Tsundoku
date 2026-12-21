/// Cast and staff sizing preferences are stored separately.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/utils/ui_settings.dart';

enum PeopleBlock { cast, staff }

class PeopleSizeToggle extends ConsumerWidget {
  /// Storage key (media category): anime / manga / movie / tvshow / game / book.
  final String category;
  final PeopleBlock block;

  const PeopleSizeToggle({
    super.key,
    required this.category,
    required this.block,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final settings = ref.watch(uiSettingsProvider);

    PeopleCardSize sizeFor(PeopleSizeMap map) =>
        map[category] ?? PeopleCardSize.large;
    final isLarge = block == PeopleBlock.cast
        ? sizeFor(settings.castSizeByCategory) == PeopleCardSize.large
        : sizeFor(settings.staffSizeByCategory) == PeopleCardSize.large;

    Future<void> setSize(PeopleCardSize size) async {
      final notifier = ref.read(uiSettingsProvider.notifier);
      if (block == PeopleBlock.cast) {
        await notifier.setCastSize(category, size);
      } else {
        await notifier.setStaffSize(category, size);
      }
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final size in [PeopleCardSize.compact, PeopleCardSize.large]) ...[
          if (size == PeopleCardSize.large)
            const SizedBox(width: Workspace.related),
          IconButton.filledTonal(
            tooltip: size == PeopleCardSize.large
                ? t.detail.largeViewTooltip
                : t.detail.compactViewTooltip,
            isSelected: isLarge == (size == PeopleCardSize.large),
            onPressed: () => setSize(size),
            icon: Icon(
              size == PeopleCardSize.large
                  ? LucideIcons.layoutGrid
                  : LucideIcons.list,
              size: Workspace.iconSmall,
            ),
          ),
        ],
      ],
    );
  }
}
