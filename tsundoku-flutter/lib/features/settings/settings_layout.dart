import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/tsundoku_scroll.dart';

class SettingsTabLayout extends StatelessWidget {
  const SettingsTabLayout({
    super.key,
    required this.embedded,
    required this.child,
  });

  final bool embedded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (embedded) return child;
    return TsundokuSmoothScrollView(
      padding: EdgeInsets.all(
        Workspace.margin(MediaQuery.sizeOf(context).width),
      ),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: child,
        ),
      ),
    );
  }
}

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.child, this.danger = false});

  final Widget child;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: danger ? theme.dangerSoft : theme.bgSurface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: danger ? theme.danger : theme.borderSubtle),
          borderRadius: BorderRadius.circular(Workspace.panelRadius),
        ),
        child: Padding(padding: EdgeInsets.all(theme.padding), child: child),
      ),
    );
  }
}

class SettingsListRow extends StatelessWidget {
  const SettingsListRow({super.key, required this.child});

  static const spacing = Workspace.related;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: theme.gap / 2),
      child: child,
    );
  }
}

/// A single, selectable settings row with explanatory text. The caller owns
/// confirmation and pending state. No selection is inferred from a tap.
class SettingsChoice extends StatelessWidget {
  const SettingsChoice({
    super.key,
    required this.title,
    this.description,
    required this.selected,
    required this.onTap,
    this.icon,
    this.pending = false,
  });

  final String title;
  final String? description;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: onTap != null,
      child: Material(
        color: selected ? theme.bgActive : Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: selected ? theme.roles.edge : theme.borderSubtle,
          ),
          borderRadius: BorderRadius.circular(Workspace.radius),
        ),
        child: TextButton(
          onPressed: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Workspace.tight),
            child: Row(
              spacing: Workspace.related,
              children: [
                if (icon case final glyph?)
                  Icon(
                    glyph,
                    size: Workspace.iconSmall,
                    color: theme.textMuted,
                  ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Workspace.tight,
                    children: [
                      Text(
                        title,
                        style: text.titleSmall?.copyWith(
                          color: theme.textPrimary,
                        ),
                      ),
                      if (description case final detail?)
                        Text(
                          detail,
                          style: text.bodySmall?.copyWith(
                            color: theme.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (pending)
                  const SizedBox.square(
                    dimension: Workspace.iconSmall,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    selected ? LucideIcons.circleCheck : LucideIcons.circle,
                    size: Workspace.icon,
                    color: selected ? theme.accentSoft : theme.textMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
