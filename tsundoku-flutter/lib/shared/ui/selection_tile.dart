import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_tokens.dart';

/// Small option sets only. Let each row adopt its tallest label without
/// reserving space for the longest description in the entire group.
class SelectionTileGroup extends StatelessWidget {
  const SelectionTileGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (children.isEmpty) return const SizedBox.shrink();
      // Budget roughly fifteen em for text, indicator and insets.
      const gap = Workspace.related;
      final minimum = MediaQuery.textScalerOf(context).scale(14) * 15;
      final fit = ((constraints.maxWidth + gap) / (minimum + gap)).floor();
      final columns = fit.clamp(1, children.length).clamp(1, 3).toInt();
      return Column(
        spacing: gap,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int start = 0; start < children.length; start += columns)
            if (columns == 1)
              children[start]
            else
              IntrinsicHeight(
                child: Row(
                  spacing: gap,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int index = start; index < start + columns; index++)
                      Expanded(
                        child: index < children.length
                            ? children[index]
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
        ],
      );
    },
  );
}

/// One focus and activation target. The caller owns selection, confirmation
/// and pending state. Multi-select uses a leading checkbox for scanning.
class SelectionTile extends StatefulWidget {
  const SelectionTile({
    super.key,
    required this.title,
    this.description,
    required this.selected,
    required this.onTap,
    this.icon,
    this.leading,
    this.pending = false,
    this.multiple = false,
  }) : assert(icon == null || leading == null);

  final String title;
  final String? description;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? leading;
  final bool pending;
  final bool multiple;

  @override
  State<SelectionTile> createState() => _SelectionTileState();
}

class _SelectionTileState extends State<SelectionTile> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final roles = theme.roles;
    final text = Theme.of(context).textTheme;
    final enabled = widget.onTap != null && !widget.pending;
    final focused = enabled && _focused;
    final hovered = enabled && _hovered;
    final selected = widget.selected;
    final hint = enabled ? roles.muted : roles.disabled;
    final radius = BorderRadius.circular(Workspace.radius);
    final indicator = widget.pending
        ? const SizedBox.square(
            dimension: Workspace.icon,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(
            widget.multiple
                ? (selected ? LucideIcons.squareCheck : LucideIcons.square)
                : (selected ? LucideIcons.circleCheck : LucideIcons.circle),
            size: Workspace.icon,
            color: selected && enabled ? roles.icon : hint,
          );
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: !widget.multiple,
      enabled: enabled,
      child: Material(
        color: selected
            ? roles.selected
            : hovered
            ? roles.subtle
            : roles.card,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: focused
                ? roles.ring
                : hovered
                ? roles.input
                : roles.line,
            width: focused ? Workspace.focusWidth : Workspace.hairline,
          ),
          borderRadius: radius,
        ),
        animationDuration: Duration.zero,
        child: InkWell(
          onTap: enabled ? widget.onTap : null,
          onFocusChange: (value) => setState(() => _focused = value),
          onHover: (value) => setState(() => _hovered = value),
          borderRadius: radius,
          hoverColor: Colors.transparent,
          focusColor: Colors.transparent,
          highlightColor: roles.focusOverlay,
          splashFactory: NoSplash.splashFactory,
          child: Container(
            constraints: BoxConstraints(minHeight: theme.target(context)),
            padding: const EdgeInsets.symmetric(
              horizontal: Workspace.field,
              vertical: Workspace.related,
            ),
            child: Row(
              spacing: Workspace.related,
              crossAxisAlignment: widget.multiple
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                if (widget.multiple) indicator,
                if (widget.icon case final glyph?)
                  Icon(glyph, size: Workspace.iconSmall, color: hint),
                if (widget.leading case final leading?)
                  ExcludeSemantics(child: leading),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Workspace.tight,
                    children: [
                      Text(
                        widget.title,
                        style: text.titleSmall?.copyWith(
                          color: enabled ? roles.text : roles.disabled,
                        ),
                      ),
                      if (widget.description case final detail?)
                        Text(
                          detail,
                          style: text.bodySmall?.copyWith(color: hint),
                        ),
                    ],
                  ),
                ),
                if (!widget.multiple) indicator,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
