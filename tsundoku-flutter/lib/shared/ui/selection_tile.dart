import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_tokens.dart';

/// Responsive grid for small option sets. Import sources align across the
/// entire grid, while other groups only align neighboring cells in each row.
class SelectionTileGroup extends StatelessWidget {
  const SelectionTileGroup({
    super.key,
    required this.children,
    this.equalHeights = false,
  });

  final List<Widget> children;
  final bool equalHeights;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (children.isEmpty) return const SizedBox.shrink();
      // Budget roughly fifteen em for text, indicator and insets.
      const gap = Workspace.related;
      final minimum = MediaQuery.textScalerOf(context).scale(14) * 15;
      final fit = ((constraints.maxWidth + gap) / (minimum + gap)).floor();
      final columns = fit.clamp(1, children.length).clamp(1, 3).toInt();

      Widget row(int start) => Row(
        spacing: gap,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = start; i < start + columns; i++)
            Expanded(
              child: i < children.length
                  ? children[i]
                  : const SizedBox.shrink(),
            ),
        ],
      );

      final grid = Column(
        spacing: gap,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int start = 0; start < children.length; start += columns)
            if (equalHeights)
              Expanded(child: row(start))
            else if (columns == 1)
              children[start]
            else
              IntrinsicHeight(child: row(start)),
        ],
      );
      // Equal flex children give the column the intrinsic height of its
      // tallest row multiplied by the number of rows, including text scaling.
      return equalHeights ? IntrinsicHeight(child: grid) : grid;
    },
  );
}

/// One focus and activation target. The caller owns selection, confirmation
/// and pending state. Multi-select uses a leading checkbox for scanning.
class SelectionTile extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final roles = theme.roles;
    final text = Theme.of(context).textTheme;
    final enabled = onTap != null && !pending;
    final hint = enabled ? roles.muted : roles.disabled;
    final indicator = pending
        ? const SizedBox.square(
            dimension: Workspace.icon,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(
            multiple
                ? (selected ? LucideIcons.squareCheck : LucideIcons.square)
                : (selected ? LucideIcons.circleCheck : LucideIcons.circle),
            size: Workspace.icon,
            color: selected && enabled ? roles.icon : hint,
          );
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: !multiple,
      enabled: enabled,
      child: SelectionSurface(
        selected: selected,
        onTap: enabled ? onTap : null,
        child: Container(
          constraints: BoxConstraints(minHeight: theme.target(context)),
          padding: const EdgeInsets.symmetric(
            horizontal: Workspace.field,
            vertical: Workspace.related,
          ),
          child: Row(
            spacing: Workspace.related,
            crossAxisAlignment: multiple
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (multiple) indicator,
              if (icon case final glyph?)
                Icon(glyph, size: Workspace.iconSmall, color: hint),
              if (leading case final prefix?) ExcludeSemantics(child: prefix),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Workspace.tight,
                  children: [
                    Text(
                      title,
                      style: text.titleSmall?.copyWith(
                        color: enabled ? roles.text : roles.disabled,
                      ),
                    ),
                    if (description case final detail?)
                      Text(
                        detail,
                        style: text.bodySmall?.copyWith(color: hint),
                      ),
                  ],
                ),
              ),
              if (!multiple) indicator,
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared hover, selection and keyboard focus for choices with custom content.
/// The caller supplies the indicator and semantics for its selection model.
class SelectionSurface extends StatefulWidget {
  const SelectionSurface({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.background,
    this.outlined = true,
  });

  final bool selected;
  final VoidCallback? onTap;
  final Widget child;
  final Color? background;
  final bool outlined;

  @override
  State<SelectionSurface> createState() => _SelectionSurfaceState();
}

class _SelectionSurfaceState extends State<SelectionSurface> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final roles = TsundokuTheme.of(context).roles;
    final enabled = widget.onTap != null;
    final radius = BorderRadius.circular(Workspace.radius);
    return Material(
      color: widget.selected
          ? roles.selected
          : enabled && _hovered
          ? roles.subtle
          : widget.background ?? roles.card,
      shape: RoundedRectangleBorder(
        side: enabled && _focused
            ? BorderSide(color: roles.ring, width: Workspace.focusWidth)
            : widget.selected || !widget.outlined
            ? BorderSide.none
            : BorderSide(color: roles.line),
        borderRadius: radius,
      ),
      animationDuration: TsundokuTheme.of(context).motion(Workspace.quick),
      child: InkWell(
        onTap: widget.onTap,
        onFocusChange: (value) => setState(() => _focused = value),
        onHover: (value) => setState(() => _hovered = value),
        borderRadius: radius,
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        highlightColor: roles.focusOverlay,
        splashFactory: NoSplash.splashFactory,
        child: widget.child,
      ),
    );
  }
}
