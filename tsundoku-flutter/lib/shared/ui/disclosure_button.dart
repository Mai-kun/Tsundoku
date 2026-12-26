import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_tokens.dart';

/// One full-width target. The owner retains the expanded state and content.
class DisclosureButton extends StatelessWidget {
  const DisclosureButton({
    super.key,
    required this.label,
    required this.expanded,
    required this.onPressed,
  });

  final String label;
  final bool expanded;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return MergeSemantics(
      child: Semantics(
        expanded: expanded,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.roles.subdued,
            borderRadius: BorderRadius.circular(Workspace.radius),
          ),
          child: TextButton(
            onPressed: onPressed,
            child: Row(
              spacing: Workspace.related,
              children: [
                Expanded(child: Text(label, textAlign: TextAlign.start)),
                Icon(
                  expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: Workspace.icon,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
