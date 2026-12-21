///
/// Presentation-only module wrapper shared by the editor layouts.
///
/// Use flat mode when the host already supplies a frame, and hide the label if it repeats the host title.
library;

import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';

class ModuleCard extends StatelessWidget {
  final Widget icon;
  final String title;

  /// Optional item count shown next to the heading.
  final int? count;
  final bool flat;
  final bool showLabel;
  final Widget child;

  const ModuleCard({
    super.key,
    required this.icon,
    required this.title,
    required this.count,
    required this.child,
    this.flat = false,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);

    final type = Theme.of(context).textTheme;
    return Padding(
      padding: flat
          ? EdgeInsets.zero
          : EdgeInsets.symmetric(vertical: th.padding),
      child: LayoutBuilder(
        builder: (context, c) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: th.gap,
          children: [
            if (showLabel)
              Semantics(
                header: true,
                child: Row(
                  spacing: Workspace.related,
                  children: [
                    IconTheme.merge(
                      data: IconThemeData(
                        size: Workspace.iconSmall,
                        color: th.textMuted,
                      ),
                      child: icon,
                    ),
                    Flexible(child: Text(title, style: type.titleMedium)),
                    if ((count ?? 0) > 0)
                      Text(
                        '$count',
                        style: type.labelMedium?.copyWith(color: th.textMuted),
                      ),
                  ],
                ),
              ),
            if (flat && c.hasBoundedHeight) Expanded(child: child) else child,
          ],
        ),
      ),
    );
  }
}
